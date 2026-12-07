import AVFoundation
import Combine
import CommonCrypto
import CryptoKit
import CoreLocation
import Foundation
import SwiftUI
import UIKit
import UserNotifications

private struct SavedState: Codable {
    var nickname: String
    var conversations: [Conversation]
    var verified: [String]
    var leftGroups: [String]?
    var keys: [String: String]?     // contacts' public keys (base64), to message them while they are away
    var skeys: [String: String]?    // contacts' signing keys (base64), to check their SOS and public messages
    var blocked: [String]?          // phones whose messages are ignored
    var pinned: [String]?           // contacts whose signing key came from a code scanned in person
}

/// UI-facing state. On a real iPhone it is driven by `BLETransport` + `MeshRouter`; the iOS Simulator has no
/// Bluetooth, so there it shows demo data instead. Conversations are saved on the device.
@MainActor
final class ChatStore: ObservableObject {
    /// One store per process. The app delegate starts it on a background relaunch, before any screen exists.
    static let shared = ChatStore()

    @Published var peers: [Peer] = []
    @Published var conversations: [Conversation] = []
    @Published var nickname: String {
        didSet { UserDefaults.standard.set(nickname, forKey: "nickname"); save() }
    }
    @Published var meshActive = true {
        didSet {
            guard !simulated, oldValue != meshActive else { return }
            // Paused: stop the radio and forget everyone, also people known only through relays (they would come back on
            // the next announcement round otherwise).
            if meshActive { transport?.start() } else { transport?.stop(); router?.forgetEveryone(); peers = [] }
        }
    }
    @Published var bluetoothState = "starting"   // starting | ready | off | unauthorized | unsupported
    /// For the connection check: is this phone advertising (visible) and scanning (looking)? The demo data says yes.
    var radioVisible: Bool { simulated || transport?.advertising == true }
    var radioLooking: Bool { simulated || transport?.scanning == true }
    /// "Check again" in the connection check: stop and start Bluetooth, which also starts a fresh scan.
    func restartRadio() {
        guard !simulated, meshActive else { return }
        transport?.stop(); transport?.start()
    }
    @Published private(set) var myFingerprint = "A3F1 9C02 7BD4 E58A\n11C0 4F6E 92AB 3D77"
    @Published private(set) var verified: Set<String> = []
    /// Contacts whose signing key came from their code scanned in person: only their signed SOS and messages get a check.
    private var pinnedSigners: Set<String> = []
    @Published private(set) var blocked: Set<String> = []      // peer ids: everything new from them is dropped

    /// Demo data instead of Bluetooth, in the simulator only (it has no Bluetooth). Real iPhones always use Bluetooth.
    @Published private(set) var simulated: Bool
    var activeConversation: String?
    private var deviceID: String
    private var transport: BLETransport?
    private var router: MeshRouter?
    private var started = false
    private var timer: Timer?
    private var saverWatch: AnyCancellable?
    private var inflight = Set<String>()
    private var leftGroups = Set<String>()                  // group ids we left: their messages are dropped
    private var groupPending: [String: Set<String>] = [:]   // group message id -> members not sent to yet
    private var groupAcks: [String: Set<String>] = [:]      // group message id -> members who confirmed
    private let keyBook = KeyBook()                         // contacts' keys, also read by the router
    private let signBook = KeyBook()                        // contacts' signing keys (section 12), also read by the router
    private var handed = Set<String>()                      // message ids the router carries for us this session
    private var receiptTries: [String: (at: Date, count: Int)] = [:]   // our sent messages with no delivery receipt yet
    private var photoSentAt: [String: Date] = [:]           // photo message id -> when all chunks last went out
    private var photoTries: [String: Int] = [:]
    private var photoFolderMarked = false
    private let photoCache = NSCache<NSString, UIImage>()     // decoded pictures, so a redraw does not decode them again
    private var tickCount = 0
    private var savePending = false

    // Announcements, pictures, photos and privacy settings
    @Published private(set) var posts: [Post] = []          // newest first (not saved)
    @Published private(set) var photoProgress: [String: Double] = [:]
    @Published var photoError = false
    @Published private(set) var myAvatar: String? = Avatars.valid(UserDefaults.standard.string(forKey: "avatar"))
    @Published var relayOthers: Bool = UserDefaults.standard.object(forKey: "relay") as? Bool ?? true {
        didSet { UserDefaults.standard.set(relayOthers, forKey: "relay"); router?.relay = relayOthers }
    }
    @Published var receipts: Bool = UserDefaults.standard.object(forKey: "receipts") as? Bool ?? true {
        didSet { UserDefaults.standard.set(receipts, forKey: "receipts"); router?.sendAcks = receipts }
    }
    /// Conversation tones, like WhatsApp: soft sounds for messages arriving in and leaving the open chat (on by default).
    @Published var conversationTones: Bool = UserDefaults.standard.object(forKey: "convTones") as? Bool ?? true {
        didSet { UserDefaults.standard.set(conversationTones, forKey: "convTones") }
    }
    /// The sound and tap for a new message with the app open: soft in the open chat, the full chime elsewhere; none if muted.
    private func chime(_ cid: String) {
        guard conversations.first(where: { $0.id == cid })?.isMuted != true else { return }
        Notifier.incoming(inOpenChat: activeConversation == cid, tones: conversationTones)
    }
    @Published var hidePreviews = UserDefaults.standard.bool(forKey: "hidePreviews") {
        didSet { UserDefaults.standard.set(hidePreviews, forKey: "hidePreviews") }
    }
    /// Off: announcements are hidden on the Nearby tab and give no notifications (phones still pass them on for others).
    /// Hide offensive words in other people's messages until tapped (on by default; checked on this phone only).
    @Published var filterOffensive: Bool = UserDefaults.standard.object(forKey: "filterWords") as? Bool ?? true {
        didSet { UserDefaults.standard.set(filterOffensive, forKey: "filterWords") }
    }
    /// The signature label (PROTOCOL.md section 12): a check for a verified contact whose signature checked out;
    /// "couldn't confirm" for an unsigned one (shown on SOS alarms only, where it matters most).
    func senderCheck(_ id: String?, signed: Bool) -> SenderCheck? {
        guard signed else { return .unconfirmed }
        // The check needs the signing key itself to come from a code scanned in person: a key heard over the air could
        // have been planted by someone else (PROTOCOL.md section 12).
        guard let id, pinnedSigners.contains(id) else { return nil }
        return peers.first { $0.id == id }?.verified == true ? .verified : nil
    }
    /// True when this text from someone else should stay hidden until tapped.
    func hides(_ text: String) -> Bool { filterOffensive && ContentFilter.isOffensive(text) }
    @Published var showAnnouncements: Bool = UserDefaults.standard.object(forKey: "announcements") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showAnnouncements, forKey: "announcements") }
    }
    /// Off: the public Nearby channel is hidden in Chats, keeps no new messages and gives no notifications.
    /// The phone still passes channel messages on for others (that is the router's job, not this switch's).
    @Published var showChannel: Bool = UserDefaults.standard.object(forKey: "nearbyChannel") == nil || UserDefaults.standard.bool(forKey: "nearbyChannel") {
        didSet {
            UserDefaults.standard.set(showChannel, forKey: "nearbyChannel")
            if !showChannel, let i = index(publicChannelID) { conversations[i].unread = 0; save() }
        }
    }
    @Published var autoDeleteDays = UserDefaults.standard.integer(forKey: "autoDelete") {
        didSet { UserDefaults.standard.set(autoDeleteDays, forKey: "autoDelete"); prune() }
    }
    /// Private messages from someone with no chat here yet: shown as they come, held as a request, or dropped.
    enum StrangerPolicy: String, CaseIterable { case allow, ask, block }
    @Published var strangers = StrangerPolicy(rawValue: UserDefaults.standard.string(forKey: "strangers") ?? "") ?? .ask {
        didSet { UserDefaults.standard.set(strangers.rawValue, forKey: "strangers") }
    }
    /// On: the name and picture we announce to everyone nearby are replaced by `hiddenName`. People who already have
    /// a chat with us keep seeing the name they know (this build and later); a contact code still carries the real name.
    @Published var hideFromStrangers = ChatStore.initialHideMe() {
        didSet { UserDefaults.standard.set(hideFromStrangers, forKey: "hideMe"); applyNickname() }
    }
    static let hiddenName = "Nearsend user"
    /// New installs hide from strangers by default; people who already used the app keep the setting they had (off).
    private static func initialHideMe() -> Bool {
        let d = UserDefaults.standard
        if let v = d.object(forKey: "hideMe") as? Bool { return v }
        let v = !d.bool(forKey: "onboarded")
        d.set(v, forKey: "hideMe")
        return v
    }
    private var announcedName: String { hideFromStrangers ? Self.hiddenName : nickname }
    /// A notification when someone we chat with comes back in range after 30 minutes away (at most every 2 hours each).
    @Published var friendNearbyAlerts: Bool = UserDefaults.standard.object(forKey: "friendNearby") as? Bool ?? true {
        didSet { UserDefaults.standard.set(friendNearbyAlerts, forKey: "friendNearby") }
    }
    private var lastSeen: [String: Date] = (UserDefaults.standard.dictionary(forKey: "lastSeen") as? [String: Double] ?? [:]).mapValues { Date(timeIntervalSince1970: $0) }
    private var friendAlertAt: [String: Date] = [:]
    private var lastSeenSaved = Date.distantPast

    // SOS
    @Published private(set) var alerts: [SosAlert] = []    // alarms heard, newest first (not saved)
    @Published private(set) var mySos: String?             // our alarm id while SOS is on
    @Published var sosNote = ""
    @Published var shareLocation = UserDefaults.standard.bool(forKey: "sosLocation") {
        didSet { UserDefaults.standard.set(shareLocation, forKey: "sosLocation") }
    }
    @Published private(set) var myLocation: CLLocation?
    @Published private(set) var locationStatus: CLAuthorizationStatus = .notDetermined
    private let location = LocationFeed()
    private var locationUsers = 0
    private var sosTimer: Timer?

    init() {
        let d = UserDefaults.standard
        Self.removeLooseFiles()
        // A new user gets a random name once; it is saved now (didSet does not run in init), so it stays the same next launch.
        if d.string(forKey: "nickname") == nil { d.set("anon-\(Int.random(in: 1000...9999))", forKey: "nickname") }
        nickname = d.string(forKey: "nickname") ?? "anon"
        if d.string(forKey: "deviceID") == nil { d.set(UUID().uuidString, forKey: "deviceID") }
        deviceID = d.string(forKey: "deviceID") ?? UUID().uuidString
        #if targetEnvironment(simulator)
        simulated = !d.bool(forKey: "realBluetooth")   // the simulator has no Bluetooth: demo data, unless testing the prompts
        #else
        simulated = false
        d.removeObject(forKey: "demoMode")   // the Demo mode switch is gone: phones that had it on go back to real chats
        #endif
        if simulated { seed() } else { load() }
        drift()
        if myAvatar == nil && UserDefaults.standard.object(forKey: "avatarChosen") == nil {
            // Everyone starts with a picture instead of a blank initial; it can be changed any time on the You tab.
            changeAvatar(Avatars.random(avoiding: Set(peers.compactMap(\.avatar) + conversations.compactMap(\.peer.avatar))))
        }
        ensurePublicChannel()
        locationStatus = location.status
        location.onUpdate = { [weak self] l in Task { @MainActor in self?.myLocation = l; self?.pushLive() } }
        location.onHeading = { [weak self] h in Task { @MainActor in self?.myHeading = h } }
        location.onStatus = { [weak self] s in Task { @MainActor in self?.locationChanged(s) } }
        for name in [UIApplication.didEnterBackgroundNotification, UIApplication.willTerminateNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.saveNow() } }
        }
        // Swiped away: iOS stops the app and no messages arrive until it is opened again (the most common complaint
        // about offline messengers). Say so once. iOS does not always give the app this moment, so it is best effort.
        NotificationCenter.default.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.warnClosed() }
        }
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["closed"])   // open again: no longer true
    }

    /// Debug builds launched with `-storeScreenshots YES`: the simulator's demo data shows the labels a real phone would,
    /// for App Store screenshots. Always false in Release.
    static var storeScreenshots: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "storeScreenshots")
        #else
        false
        #endif
    }
    var relayedCount: Int { peers.filter { $0.hops > 1 }.count }
    /// Bluetooth's state in a word or two, for Settings.
    var bluetoothLabel: String {
        if simulated { return ChatStore.storeScreenshots ? "On" : "Demo data" }
        switch bluetoothState {
        case "ready": return meshActive ? "On" : "Paused"
        case "off": return "Off"
        case "unauthorized": return "Not allowed"
        case "unsupported": return "Unsupported"
        default: return "Starting…"
        }
    }
    var unreadTotal: Int { conversations.reduce(0) { $0 + ($1.id == publicChannelID && !showChannel ? 0 : $1.unread) } }

    // MARK: lifecycle

    /// Called once onboarding is done, so the Bluetooth permission prompt appears at a sensible moment.
    private var keychainWait: NSObjectProtocol?

    func startIfNeeded() {
        guard !simulated, !started else { return }
        let crypto: MeshCrypto
        do { crypto = try KeyStore.loadOrCreate() } catch {
            // Keychain not readable yet (e.g. relaunched in the background before the first unlock): never make a new
            // identity here; start once the phone is unlocked.
            NLog.i("app", "identity not readable yet (\((error as? KeyStore.Failure)?.status ?? 0)): waiting for unlock")
            if keychainWait == nil {
                keychainWait = NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                                                      object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.keychainWait = nil; self?.startIfNeeded() }
                }
            }
            return
        }
        started = true
        myFingerprint = crypto.fingerprint
        myPublicKey = crypto.publicKey
        mySigningKey = crypto.signingPublicKey
        let r = MeshRouter(id: deviceID, name: announcedName, crypto: crypto)
        let t = BLETransport(id: deviceID, name: announcedName, publicKey: crypto.publicKey)
        r.transmit = { [weak t] link, data, done in if let t { t.write(link: link, data: data, done: done) } else { done(false) } }
        r.onPeers = { [weak self] p in Task { @MainActor in self?.setPeers(p) } }
        r.onRepeat = { [weak self] from, id in Task { @MainActor in self?.resendRead(from: from, id: id) } }
        r.onText = { [weak self] from, name, text, hops, id in Task { @MainActor in self?.receiveText(from: from, name: name, text: text, hops: hops, id: id) } }
        r.onLiveLocation = { [weak self] from, payload in Task { @MainActor in self?.receiveLive(from: from, payload: payload) } }
        r.onPublic = { [weak self] from, name, text, id, signed in Task { @MainActor in self?.receivePublic(from: from, name: name, text: text, id: id, signed: signed) } }
        r.onDelivered = { [weak self] id in Task { @MainActor in self?.markDelivered(id) } }
        r.onGroup = { [weak self] from, name, g, gn, ms, text, hops, id in
            let members = ms.map { Member(id: $0.id, name: $0.name) }
            Task { @MainActor in self?.receiveGroup(from: from, name: name, group: g, groupName: gn, members: members, text: text, hops: hops, id: id) }
        }
        r.onSos = { [weak self] from, name, alarm, note, loc, hops, signed in
            Task { @MainActor in self?.receiveSos(from: from, name: name, alarm: alarm, note: note, loc: loc, hops: hops, signed: signed) }
        }
        r.onSosEnd = { [weak self] from, alarm, signed in Task { @MainActor in self?.endSos(from: from, alarm: alarm, signed: signed) } }
        r.onPost = { [weak self] from, name, post, text, exp, hops, signed in
            Task { @MainActor in self?.receivePost(from: from, name: name, post: post, text: text, exp: exp, hops: hops, signed: signed) }
        }
        let signs = signBook
        r.savedSigningKey = { signs.key($0) }
        for id in pinnedSigners { if let k = signs.key(id) { r.pinSigningKey(id, k) } }
        r.onSigningKey = { [weak self] id, key in Task { @MainActor in self?.learnSigningKey(id, key) } }
        r.onPhoto = { [weak self] from, name, photo, bytes, group in
            Task { @MainActor in self?.receivePhoto(from: from, name: name, photo: photo, bytes: bytes, group: group) }
        }
        r.onKey = { [weak self] id, pk in Task { @MainActor in self?.learnKey(id, pk) } }
        let book = keyBook
        r.savedKey = { id in book.key(id) }
        r.relay = relayOthers; r.sendAcks = receipts; r.myAvatar = hideFromStrangers ? nil : myAvatar
        t.onNeighbor = { link, id, name, pk in r.neighborConnected(link: link, id: id, name: name, pk: pk) }
        t.onLost = { r.neighborLost(link: $0) }
        t.onPacket = { data, link in r.receive(data, from: link) }
        t.onRSSI = { r.updateRSSI(link: $0, rssi: $1) }
        t.keep = { r.isContactLink($0) }
        t.redundant = { r.hasOtherLink($0) }
        t.onState = { [weak self, weak r] s in
            Task { @MainActor in
                self?.bluetoothState = s
                if s != "ready" { r?.forgetEveryone() }   // Bluetooth off: show nobody in range
            }
        }
        router = r; transport = t
        // Battery saver also makes Bluetooth scan less (see BLETransport.dutyCycleScan).
        t.saver = PowerMode.shared.saver
        saverWatch = PowerMode.shared.$saver.sink { [weak t] on in t?.saver = on }
        if meshActive { t.start() }
        // Announce every 8 s, or every 16 s in Low Power Mode (relayed people are forgotten after 40 s of silence).
        timer = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.tickCount += 1
                if self.tickCount % (ProcessInfo.processInfo.isLowPowerModeEnabled ? 4 : 2) == 0 { self.router?.tick() }
                self.prune(); self.flushOutbox(); self.rememberSeen()
            }
        }
    }

    func applyNickname() {
        router?.myName = announcedName
        router?.myAvatar = hideFromStrangers ? nil : myAvatar
        transport?.setName(announcedName)
    }

    /// Panic wipe: forget every message, key and setting. The phone gets a brand-new identity.
    func wipeAll() {
        stopSos()
        for id in Array(sharingUntil.keys) { stopSharing(with: id, notify: false) }
        friendLocations = [:]
        leftGroups = []; groupPending = [:]; groupAcks = [:]; alerts = []
        keyBook.replace([:]); signBook.replace([:]); handed = []; posts = []; photoSentAt = [:]; photoTries = [:]; photoProgress = [:]
        try? FileManager.default.removeItem(at: Self.photosDir); photoCache.removeAllObjects()
        Self.removeLooseFiles()
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications(); center.removeAllPendingNotificationRequests(); center.setBadgeCount(0)
        pinnedSigners = []
        transport?.stop(); timer?.invalidate()
        router = nil; transport = nil; started = false; inflight = []
        KeyStore.wipe()
        try? FileManager.default.removeItem(at: Self.fileURL)
        let d = UserDefaults.standard
        ["nickname", "deviceID", "onboarded", "tab", "relay", "receipts", "hidePreviews", "autoDelete", "avatar", "announcements", "avatarChosen",
         "strangers", "hideMe", "friendNearby", "lastSeen", "appLock", "filterWords", "convTones", "nearbyChannel"].forEach { d.removeObject(forKey: $0) }
        strangers = .ask; hideFromStrangers = true; friendNearbyAlerts = true; lastSeen = [:]; friendAlertAt = [:]
        relayOthers = true; receipts = true; hidePreviews = false; autoDeleteDays = 0; myAvatar = nil; showAnnouncements = true; showChannel = true; filterOffensive = true; conversationTones = true
        deviceID = UUID().uuidString; d.set(deviceID, forKey: "deviceID")
        verified = []; blocked = []; peers = []; conversations = []
        myFingerprint = simulated ? myFingerprint : ""
        nickname = "anon-\(Int.random(in: 1000...9999))"
        changeAvatar(Avatars.random(avoiding: []))   // a fresh picture for the fresh identity, as on first launch
        d.removeObject(forKey: "avatarChosen")
        ensurePublicChannel()
        // Bluetooth starts again only from the onboarding's last page (Continue on the name page), as on a first launch,
        // so iOS does not ask about Bluetooth while page 1 is showing.
        if simulated { seed() }
    }

    private func warnClosed() {
        #if DEBUG
        let demo = UserDefaults.standard.bool(forKey: "closedWarningDemo")   // simulator check: -closedWarningDemo YES
        #else
        let demo = false
        #endif
        guard !simulated || demo, meshActive, UserDefaults.standard.bool(forKey: "onboarded") else { return }
        let c = UNMutableNotificationContent()
        c.title = localized("Nearsend is closed")
        c.body = localized("You won't get messages until you open it again. Leave it in the background instead of swiping it away.")
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "closed", content: c, trigger: nil))
    }

    // MARK: conversations

    private func index(_ id: String) -> Int? { conversations.firstIndex { $0.id == id } }

    func ensureConversation(_ peer: Peer) {
        if index(peer.id) == nil { conversations.append(Conversation(id: peer.id, peer: peer, messages: [])) }
    }

    // MARK: strangers and friends nearby

    /// Someone with no chat on this phone wrote to us. nil = drop it (Block), true = keep it as a request (Ask me),
    /// false = a normal chat (Allow, or we already have a chat with them).
    private func strangerGate(_ from: String) -> Bool? {
        if index(from) != nil { return false }
        switch strangers {
        case .allow: return false
        case .ask: return true
        case .block: NLog.i("chat", "dropped a message from a stranger (\(NLog.s(from)))"); return nil
        }
    }

    /// "Accept" on a message request: it becomes a normal chat, and read receipts start working.
    func acceptRequest(_ id: String) {
        guard let i = index(id) else { return }
        conversations[i].request = nil
        save()
        markRead(id)
    }

    /// People we chat with who just came in range: a notification when they were away 30 minutes or more.
    private func friendsArrived(_ arrived: [Peer]) {
        let now = Date()
        if friendNearbyAlerts {
            for p in arrived {
                guard let c = conversations.first(where: { $0.id == p.id }), !c.isGroup, !c.isRequest, !c.isMuted, !c.messages.isEmpty
                else { continue }
                let away = lastSeen[p.id].map { now.timeIntervalSince($0) } ?? .infinity
                let since = friendAlertAt[p.id].map { now.timeIntervalSince($0) } ?? .infinity
                guard away > 30 * 60, since > 2 * 3600 else { continue }
                friendAlertAt[p.id] = now
                Notifier.notify(title: String(format: localized("%@ is nearby"), p.name), body: localized("Say hi, or agree where to meet."))
            }
        }
        rememberSeen(now)
    }

    /// When each person was last in range, saved at most once a minute (it decides who counts as "back").
    private func rememberSeen(_ now: Date = .now) {
        for p in peers { lastSeen[p.id] = now }
        guard now.timeIntervalSince(lastSeenSaved) > 60 else { return }
        lastSeenSaved = now
        let week = now.addingTimeInterval(-7 * 86400)
        lastSeen = lastSeen.filter { $0.value > week }
        UserDefaults.standard.set(lastSeen.mapValues { $0.timeIntervalSince1970 }, forKey: "lastSeen")
    }

    /// The chat is on screen: clear the badge and, in a private chat, send read receipts for their messages
    /// (only when Delivery receipts are on; the router checks).
    /// They sent a message again because our receipts did not reach them: if we already read it, say so again.
    private func resendRead(from: String, id: String) {
        guard receipts, let router, let c = conversations.first(where: { $0.id == from }),
              c.messages.contains(where: { $0.id == id && $0.readSent == true }) else { return }
        router.sendRead(to: from, ref: id)
    }

    func markRead(_ id: String) {
        guard let i = index(id) else { return }
        var changed = false
        if conversations[i].unread > 0 { conversations[i].unread = 0; changed = true }
        if !simulated, !conversations[i].isGroup, !conversations[i].isRequest, id != publicChannelID, receipts, let router {
            for j in conversations[i].messages.indices where !conversations[i].messages[j].mine && conversations[i].messages[j].readSent != true {
                router.sendRead(to: id, ref: conversations[i].messages[j].id)
                conversations[i].messages[j].readSent = true; changed = true
            }
        }
        if changed { save() }
    }

    /// What "Show my code" puts in the QR code: our fingerprint, so a friend can verify us by scanning instead of reading digits.
    /// Our public key, once Bluetooth has started (it is made then); part of the contact card.
    @Published private(set) var myPublicKey: Data?
    /// Our Ed25519 signing key, made with the public key; part of the contact card ("s").
    private(set) var mySigningKey: Data?

    /// What "Show my code" shows: our contact card (id, public key, name), so a friend can add us from anywhere and
    /// verify us at the same time. Before the key exists, just the fingerprint.
    var myCodePayload: String { myContactCode ?? "nearsend:fp:" + Self.compact(myFingerprint) }

    /// "nearsend:c:" + base64url JSON {i: id, k: public key, n: name}. Also shared as text for pasting.
    var myContactCode: String? {
        guard let pk = myPublicKey,
              let json = try? JSONSerialization.data(withJSONObject: ["i": deviceID, "k": pk.base64EncodedString(), "n": nickname,
                                                                      "s": (mySigningKey ?? router?.signingPublicKey)?.base64EncodedString() ?? ""].filter { !$0.value.isEmpty },
                                                     options: [.sortedKeys])
        else { return nil }
        return "nearsend:c:" + json.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private static func parseContact(_ code: String) -> (id: String, key: Data, name: String, signingKey: Data?)? {
        let t = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let r = t.range(of: "nearsend:c:") else { return nil }
        var b = String(t[r.upperBound...]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b = String(b.prefix { !$0.isWhitespace })
        while b.count % 4 != 0 { b += "=" }
        guard let data = Data(base64Encoded: b), data.count < 2_000,
              let o = try? JSONSerialization.jsonObject(with: data) as? [String: String],
              let id = o["i"], !id.isEmpty, id.count <= 64, let ks = o["k"], let key = Data(base64Encoded: ks), key.count == 32
        else { return nil }
        let sk = o["s"].flatMap { Data(base64Encoded: $0) }.flatMap { $0.count == 32 ? $0 : nil }
        return (id, key, String((o["n"] ?? "?").prefix(24)), sk)
    }

    enum AddContactResult: Equatable { case added(id: String, name: String), itsYou, invalid, keyChanged(name: String) }

    /// A contact card scanned or pasted: saves their key and opens a chat with them, even when they are far away
    /// (phones in between carry the messages). Scanning in person also verifies them.
    func addContact(code: String, inPerson: Bool) -> AddContactResult {
        guard let c = Self.parseContact(code) else { return .invalid }
        guard c.id != deviceID else { return .itsYou }
        let fp = MeshCrypto.fingerprint(c.key)
        // A code with a different key for someone we already know is not them (an id never changes its key): refuse it,
        // so a pasted code can never take over a chat.
        // A key only heard over the air could be planted: an in-person scan wins over it, a pasted code does not.
        if let known = keyBook.key(c.id) ?? (inPerson ? nil : router?.currentKey(c.id)), known != c.key { return .keyChanged(name: c.name) }
        var all = keyBook.all(); all[c.id] = c.key; keyBook.replace(all)
        if inPerson {
            verified.insert(fp)
            if let sk = c.signingKey { signBook.set(c.id, sk); router?.pinSigningKey(c.id, sk); pinnedSigners.insert(c.id) }
        }
        let peer = Peer(id: c.id, name: c.name, hops: 2, rssi: -100, verified: verified.contains(fp), fingerprint: fp)
        if let i = index(c.id) { conversations[i].peer.fingerprint = fp; conversations[i].peer.verified = peer.verified }
        else { ensureConversation(peer) }
        peers = peers.map { var p = $0; p.verified = verified.contains(p.fingerprint); return p }
        save()
        flushOutbox()
        return .added(id: c.id, name: c.name)
    }
    private static func compact(_ fp: String) -> String { fp.filter { $0.isHexDigit }.uppercased() }

    /// A scanned code: marks the matching person as verified and returns their name, or nil when nobody here has that fingerprint.
    func verifyScanned(_ payload: String) -> String? {
        if let c = Self.parseContact(payload) {    // a contact card verifies too: its key gives the fingerprint
            if case .added(_, let name) = addContact(code: payload, inPerson: true) { return name }
            return nil   // our own code, or a key that does not match the contact we have: not verified
        }
        guard payload.hasPrefix("nearsend:fp:") else { return nil }
        let fp = Self.compact(String(payload.dropFirst("nearsend:fp:".count)))
        let candidates = peers + conversations.map(\.peer)
        guard fp.count >= 16, let match = candidates.first(where: { !$0.fingerprint.isEmpty && Self.compact($0.fingerprint) == fp }) else { return nil }
        verified.insert(match.fingerprint)
        peers = peers.map { var p = $0; p.verified = verified.contains(p.fingerprint); return p }
        save()
        return match.name
    }

    func toggleVerified(_ peer: Peer) {
        guard !peer.fingerprint.isEmpty else { return }
        if verified.contains(peer.fingerprint) { verified.remove(peer.fingerprint) } else { verified.insert(peer.fingerprint) }
        peers = peers.map { var p = $0; p.verified = verified.contains(p.fingerprint); return p }
        save()
    }

    /// Blocks (or unblocks) a phone. Blocking drops everything new from it and removes what it already put on the public
    /// channel, in groups, as announcements and as SOS alerts. Direct chats stay (hidden messages would confuse), but nothing new arrives.
    func toggleBlocked(_ id: String) {
        if blocked.contains(id) { blocked.remove(id); save(); return }
        blocked.insert(id)
        for i in conversations.indices where conversations[i].id == publicChannelID || conversations[i].isGroup {
            conversations[i].messages.removeAll { $0.senderID == id }
        }
        posts.removeAll { $0.from == id }
        alerts.removeAll { $0.from == id }
        peers.removeAll { $0.id == id }
        save()
    }

    func send(_ text: String, in id: String) {
        guard let i = index(id) else { return }
        // Private and group messages go as pieces up to 2,000 characters; #nearby stays one piece (PROTOCOL.md section 16).
        let text = id == publicChannelID ? MeshRouter.clip(text) : String(text.prefix(MeshRouter.maxLongChars))
        let m = Message(text: text, date: .now, mine: true, state: .sending)
        conversations[i].messages.append(m)
        Notifier.sent(tones: conversationTones)
        save()
        if simulated {
            Task {
                try? await Task.sleep(for: .milliseconds(600)); update(m.id, in: id, .sent)
                try? await Task.sleep(for: .milliseconds(900)); update(m.id, in: id, .delivered)
            }
        } else if id.hasPrefix("g:") {
            groupPending[m.id] = Set(groupTargets(id))
            flushGroup(m, in: id)
        } else if id == publicChannelID {
            if let router {
                router.sendPublic(text, msgID: m.id) { [weak self] outcome in
                    Task { @MainActor in self?.update(m.id, in: id, outcome == .sent ? .sent : .failed) }
                }
            } else { update(m.id, in: id, .failed) }
        } else {
            trySend(m, to: id)
        }
    }

    func retry(_ messageID: String, in id: String) {
        guard let i = index(id), let j = conversations[i].messages.firstIndex(where: { $0.id == messageID }) else { return }
        conversations[i].messages[j].state = .sending
        conversations[i].messages[j].date = .now
        photoTries[messageID] = nil; photoSentAt[messageID] = nil
        if id.hasPrefix("g:") { groupPending[messageID] = Set(groupTargets(id)).subtracting(groupAcks[messageID] ?? []) }
        flushOutbox()
    }

    private func trySend(_ m: Message, to id: String) {
        guard let router, !inflight.contains(m.id) else { return }
        inflight.insert(m.id)
        router.sendText(m.text, to: id, msgID: m.id) { [weak self] outcome in
            Task { @MainActor in
                guard let self else { return }
                self.inflight.remove(m.id)
                switch outcome {
                case .sent: self.update(m.id, in: id, .sent)
                case .failed: self.update(m.id, in: id, .failed)
                case .carried: self.handed.insert(m.id); self.update(m.id, in: id, .relayed)   // a phone nearby carries it
                case .held: self.handed.insert(m.id)                                            // we carry it ourselves
                case .unreachable: break          // stays queued until the person comes into range
                }
            }
        }
    }

    /// Sends queued messages whose recipient is now reachable; gives up after 10 minutes.
    private func flushOutbox() {
        guard !simulated else { return }
        for c in conversations where c.id != publicChannelID {
            if c.isGroup {
                for m in c.messages where m.mine && !(groupPending[m.id]?.isEmpty ?? true) {
                    if Date().timeIntervalSince(m.date) > 600 {
                        groupPending[m.id] = nil
                        if m.state == .sending { update(m.id, in: c.id, .failed) }
                    } else { flushGroup(m, in: c.id) }
                }
                for m in c.messages where m.mine && m.photo != nil && (m.state == .sending || m.state == .sent) { flushPhoto(m, in: c.id) }
                continue
            }
            // Sent but no receipt: the receipt (or the message) was lost. Send it again while they are in range; the
            // receiver answers a repeat with a fresh receipt. Every 20 s, at most 5 times.
            for m in c.messages where m.mine && m.state == .sent && m.photo == nil && peers.contains(where: { $0.id == c.id }) {
                let last = receiptTries[m.id]
                guard (last?.count ?? 0) < 5, Date().timeIntervalSince(last?.at ?? m.date) > 20 else { continue }
                receiptTries[m.id] = (.now, (last?.count ?? 0) + 1)
                trySend(m, to: c.id)
            }
            // Photos and voice notes: sent again (every 30 s, at most 4 times) until their receipt arrives.
            for m in c.messages where m.mine && m.photo != nil && (m.state == .sending || m.state == .sent) { flushPhoto(m, in: c.id) }
            for m in c.messages where m.mine && m.state == .sending {
                if m.photo != nil { continue }
                // Contacts whose key we have get a day (phones nearby carry the message); others 10 minutes.
                let carried = keyBook.key(c.id) != nil
                if Date().timeIntervalSince(m.date) > (carried ? MeshRouter.holdTime : 600) { update(m.id, in: c.id, .failed) }
                else if peers.contains(where: { $0.id == c.id }) || (carried && !handed.contains(m.id)) { trySend(m, to: c.id) }
            }
        }
    }

    private func setPeers(_ list: [Peer]) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        let known = Set(peers.map { $0.id })
        var mapped = list.filter { !blocked.contains($0.id) }.map { p -> Peer in
            var q = p; q.verified = verified.contains(q.fingerprint)
            // Someone who hides from strangers: we have a chat with them, so keep the name and picture we know.
            if q.name == Self.hiddenName, let c = conversations.first(where: { $0.id == q.id }), c.peer.name != Self.hiddenName {
                q.name = c.peer.name; q.avatar = q.avatar ?? c.peer.avatar
            } else if q.nameConfirmed != true, let c = conversations.first(where: { $0.id == q.id && !$0.isGroup && $0.request != true }) {
                // A saved contact: an unsigned announcement (an older app, or someone copying their public key) does not
                // rename them or change their picture.
                q.name = c.peer.name; q.avatar = c.peer.avatar ?? q.avatar
            }
            return q
        }
        mapped.sort { $0.hops == $1.hops ? $0.rssi > $1.rssi : $0.hops < $1.hops }
        if mapped.contains(where: { !known.contains($0.id) }) { Notifier.peerHaptic() }
        friendsArrived(mapped.filter { !known.contains($0.id) })
        peers = mapped
        for p in mapped { if let i = index(p.id) { conversations[i].peer = p } }
        flushOutbox()
    }

    /// The sender's name: as announced nearby, else from the group's member list, else as saved in our chat with them.
    /// Private packets no longer carry the name (PROTOCOL.md, "Names"), so `sent` is often "?".
    private func senderName(_ from: String, sent: String, group: String? = nil, members: [Member]? = nil) -> String {
        if let p = peers.first(where: { $0.id == from }) { return p.name }
        if let m = members?.first(where: { $0.id == from }), !m.name.isEmpty { return m.name }
        if let g = group, let i = index(g), let m = conversations[i].members?.first(where: { $0.id == from }) { return m.name }
        if let i = index(from) { return conversations[i].peer.name }
        return sent
    }

    private func receiveText(from: String, name sent: String, text: String, hops: Int, id: String) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        guard !blocked.contains(from), let request = strangerGate(from) else { return }
        let name = senderName(from, sent: sent)
        let peer = peers.first { $0.id == from } ?? Peer(id: from, name: name, hops: hops, rssi: -80)
        ensureConversation(peer)
        guard let i = index(from), !conversations[i].messages.contains(where: { $0.id == id }) else { return }
        if request { conversations[i].request = true }
        conversations[i].messages.append(Message(id: id, text: text, date: .now, mine: false, hops: hops))
        if activeConversation != from { conversations[i].unread += 1 }
        if conversations[i].isRequest { alert(from, title: localized("Message request"), body: peer.name) }
        else { alert(from, title: name, body: preview(text)) }
        chime(from)
        save()
    }

    private func receivePublic(from: String, name: String, text: String, id: String, signed: Bool) {
        guard !simulated, showChannel else { return }   // simulator demo data: no Bluetooth input; channel switched off: ignore
        guard !blocked.contains(from), let i = index(publicChannelID), !conversations[i].messages.contains(where: { $0.id == id }) else { return }
        var m = Message(id: id, text: text, date: .now, mine: false, sender: name, senderID: from)
        if signed { m.signed = true }
        conversations[i].messages.append(m)
        if activeConversation != publicChannelID { conversations[i].unread += 1 }
        alert(publicChannelID, title: "#nearby · \(name)", body: preview(text))
        save()
    }

    /// Set after a happy moment (our 3rd and 25th message that reached a friend): the app root asks iOS for a rating.
    /// iOS decides whether to show it, at most 3 times a year; never after an error.
    @Published var askForReview = false
    private func noteDelivered() {
        let n = UserDefaults.standard.integer(forKey: "deliveredCount") + 1
        UserDefaults.standard.set(n, forKey: "deliveredCount")
        if n == 3 || n == 25 { askForReview = true }
    }

    private func markDelivered(_ id: String) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        if id.hasPrefix("r:") {   // read receipt for one of our private messages
            let mid = String(id.dropFirst(2))
            for c in conversations where !c.isGroup && c.messages.contains(where: { $0.id == mid }) { update(mid, in: c.id, .read) }
            return
        }
        if id.contains(".") {   // a group copy "<message id>.<member>": delivered once every member confirmed
            let parts = id.split(separator: ".", maxSplits: 1).map(String.init)
            guard parts.count == 2, let c = conversations.first(where: { $0.messages.contains { $0.id == parts[0] } }) else { return }
            groupAcks[parts[0], default: []].insert(parts[1])
            if Set(groupTargets(c.id)).isSubset(of: groupAcks[parts[0]] ?? []) { update(parts[0], in: c.id, .delivered); groupAcks[parts[0]] = nil }
            return
        }
        let firstTime = conversations.contains { $0.messages.contains { $0.id == id && $0.mine && [.sending, .sent, .relayed].contains($0.state) } }
        for c in conversations where c.messages.contains(where: { $0.id == id }) { update(id, in: c.id, .delivered) }
        if firstTime { noteDelivered() }
    }

    private func update(_ mid: String, in id: String, _ s: DeliveryState) {
        guard let i = index(id), let j = conversations[i].messages.firstIndex(where: { $0.id == mid }) else { return }
        let now = conversations[i].messages[j].state
        if now == .read { return }                                    // never downgrade
        if now == .delivered && s != .delivered && s != .read { return }
        conversations[i].messages[j].state = s
        if (s == .delivered || s == .read) && conversations[i].messages[j].deliveredAt == nil { conversations[i].messages[j].deliveredAt = .now }
        if s == .read && conversations[i].messages[j].readAt == nil { conversations[i].messages[j].readAt = .now }
        save()
    }

    // MARK: keys, announcements, pictures, photos, privacy

    private func preview(_ text: String) -> String { hidePreviews ? localized("New message") : text }

    /// True when phones nearby can carry messages to this person while they are away (we have their key).
    func canCarryTo(_ id: String) -> Bool { keyBook.key(id) != nil }

    private func keepKeysFor() -> Set<String> {
        var ids = Set<String>()
        for c in conversations { ids.insert(c.id); for m in c.members ?? [] { ids.insert(m.id) } }
        ids.remove(deviceID); ids.remove(publicChannelID)
        return ids
    }

    /// A key was seen: keep it for people we have a chat or a group with, so we can still write to them when they are away.
    private func learnSigningKey(_ id: String, _ key: Data) {
        guard signBook.key(id) == nil, keepKeysFor().contains(id) else { return }
        signBook.set(id, key)
    }

    private func learnKey(_ id: String, _ pk: Data) {
        guard keyBook.key(id) == nil, keepKeysFor().contains(id) else { return }
        var all = keyBook.all(); all[id] = pk; keyBook.replace(all)
        save()
    }

    func post(_ text: String, hours: Int) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let id = UUID().uuidString
        let exp = Date().addingTimeInterval(Double(hours) * 3600)
        router?.sendPost(clean, postID: id, exp: Int64(exp.timeIntervalSince1970 * 1000))
        posts.insert(Post(id: id, from: deviceID, name: nickname, text: MeshRouter.clip(clean), exp: exp, mine: true), at: 0)
    }

    private func receivePost(from: String, name sent: String, post: String, text: String, exp: Int64, hops: Int, signed: Bool) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        guard !blocked.contains(from), !posts.contains(where: { $0.id == post }) else { return }
        let name = peers.first { $0.id == from }?.name ?? sent
        posts.insert(Post(id: post, from: from, name: name, text: text, exp: Date(timeIntervalSince1970: Double(exp) / 1000), mine: false, hops: hops,
                          signed: signed), at: 0)
        if showAnnouncements { Notifier.notify(title: "\u{1F4E2} \(name)", body: hides(text) ? localized("Hidden message") : preview(text)) }
    }

    /// Drops expired announcements and, if auto-delete is on, messages older than the chosen number of days.
    private func prune() {
        let now = Date()
        if posts.contains(where: { $0.exp <= now }) { posts.removeAll { $0.exp <= now } }
        guard autoDeleteDays > 0 else { return }
        let cutoff = now.addingTimeInterval(-Double(autoDeleteDays) * 86400)
        guard conversations.contains(where: { $0.messages.contains { $0.date < cutoff } }) else { return }
        for c in conversations { for m in c.messages where m.date < cutoff { if let p = m.photo { try? FileManager.default.removeItem(at: Self.photoURL(p)); photoCache.removeObject(forKey: p as NSString) } } }
        for i in conversations.indices { conversations[i].messages.removeAll { $0.date < cutoff } }
        save()
    }

    /// Sets our picture ("<emoji>|<colour>", see Avatars) or clears it (nil = show the initial). Goes out with the next announcement.
    func changeAvatar(_ a: String?) {
        myAvatar = a; router?.myAvatar = a
        UserDefaults.standard.set(true, forKey: "avatarChosen")   // a picture removed on purpose stays removed
        if let a { UserDefaults.standard.set(a, forKey: "avatar") } else { UserDefaults.standard.removeObject(forKey: "avatar") }
    }

    private static var photosDir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("photos", isDirectory: true)
    }
    /// An id as a file name: kept when it is safe, otherwise replaced by its hash, so "../" from another phone or a
    /// transfer file never leaves our folder.
    static func fileSafe(_ id: String) -> String {
        MeshRouter.isSafeID(id) ? id : SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private static func photoURL(_ id: String) -> URL {
        if !FileManager.default.fileExists(atPath: photosDir.path) {
            try? FileManager.default.createDirectory(at: photosDir, withIntermediateDirectories: true)
            excludeFromBackup(photosDir)
        }
        return photosDir.appendingPathComponent(fileSafe(id) + ".img")
    }

    /// Chats, photos and contacts' keys stay on this phone: not in iCloud or computer backups (Move to another phone is the
    /// way to take them along, encrypted with a password).
    private static func excludeFromBackup(_ url: URL) {
        var u = url, v = URLResourceValues(); v.isExcludedFromBackup = true
        try? u.setResourceValues(v)
    }

    /// Files that should not outlive their use: transfer files made for Move to another phone, and documents unpacked for
    /// a preview. Removed at launch and by Erase everything.
    static func removeLooseFiles() {
        let fm = FileManager.default
        for f in (try? fm.contentsOfDirectory(at: fm.temporaryDirectory, includingPropertiesForKeys: nil)) ?? [] where f.pathExtension == "nearsend" {
            try? fm.removeItem(at: f)
        }
        try? fm.removeItem(at: fm.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("docs", isDirectory: true))
    }

    /// Bytes of a stored photo (what went over Bluetooth), or nil when it is missing.
    func photoSize(_ id: String) -> Int? {
        (try? Self.photoURL(id).resourceValues(forKeys: [.fileSizeKey]))?.fileSize   // size only: no file-timestamp API (privacy manifest)
    }

    func loadPhoto(_ id: String) -> UIImage? {
        if let cached = photoCache.object(forKey: id as NSString) { return cached }
        guard let img = UIImage(contentsOfFile: Self.photoURL(id).path) else { return nil }
        photoCache.setObject(img, forKey: id as NSString)
        return img
    }

    /// Shrinks the picture, keeps it on this phone and sends it as soon as the contact (or each group member) is in direct range.
    func sendPhoto(_ data: Data, in id: String) {
        guard id != publicChannelID, index(id) != nil else { return }
        // Shrinking a big picture takes a moment: do it off the main thread so the screen does not stall.
        Task { [weak self] in
            let bytes = await Task.detached(priority: .userInitiated) { Photos.compress(data) }.value
            self?.addPhoto(bytes, in: id)
        }
    }

    /// Forward: the picture is already small enough for Bluetooth, so it goes out again as it is.
    func forwardPhoto(_ pid: String, in id: String) {
        guard id != publicChannelID, index(id) != nil else { return }
        addPhoto(try? Data(contentsOf: Self.photoURL(pid)), in: id)
    }

    /// A recorded voice note (an .m4a file): sent to the contact, or to each group member, like a photo.
    func sendVoice(_ bytes: Data, in id: String) {
        guard id != publicChannelID, VoiceNote.looksLikeAudio(bytes) else { return }
        addPhoto(bytes, in: id, voice: true)
    }

    enum DocumentProblem: Error { case tooBig, unreadable }

    /// A document from Files: wrapped with its name and sent like a photo (to the contact, or to each group member).
    func sendDocument(_ url: URL, in id: String) -> DocumentProblem? {
        guard id != publicChannelID, index(id) != nil else { return .unreadable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let bytes = try? Data(contentsOf: url) else { return .unreadable }
        guard let wrapped = DocumentFile.wrap(name: url.lastPathComponent, bytes: bytes) else { return bytes.isEmpty ? .unreadable : .tooBig }
        addPhoto(wrapped, in: id, file: DocumentFile.unwrap(wrapped)?.name)
        return nil
    }

    /// A received or sent document as a file with its own name, for the preview (kept in Caches, rebuilt when needed).
    func documentURL(_ id: String) -> URL? {
        guard let d = mediaData(id), let doc = DocumentFile.unwrap(d) else { return nil }
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("docs/" + Self.fileSafe(id), isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(doc.name)
        guard (try? doc.bytes.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return nil }
        return url
    }

    /// Where a voice note's bytes are kept, for playing it.
    func mediaData(_ id: String) -> Data? { try? Data(contentsOf: Self.photoURL(id)) }

    /// Demo data only: a 7-second voice note (a made-up voice-like sound, AAC in .m4a) for the store pictures, written
    /// where received voice notes live. Debug builds; the App Store build never has demo data with it.
    /// Debug only: a picture in the demo group when one was copied into the photos folder (`demo-photo.img`), for previews.
    private static func demoPhoto() -> Bool {
        #if DEBUG
        if ["voice", "none"].contains(UserDefaults.standard.string(forKey: "demoMedia")) { return false }   // store pictures
        return FileManager.default.fileExists(atPath: photoURL("demo-photo").path)
        #else
        return false
        #endif
    }

    private static func demoVoice() -> Bool {
        #if DEBUG
        if ["photo", "none"].contains(UserDefaults.standard.string(forKey: "demoMedia")) { return false }   // store pictures
        let url = photoURL("demo-voice")
        if FileManager.default.fileExists(atPath: url.path) { return true }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("demo-voice.m4a")
        try? FileManager.default.removeItem(at: tmp)
        let rate = 16_000.0, secs = 7.0
        do {
            guard let fmt = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
                  let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(rate * secs)) else { return false }
            buf.frameLength = buf.frameCapacity
            let p = buf.floatChannelData![0]
            for i in 0..<Int(buf.frameLength) {          // syllables: a voice-like tone that swells and pauses
                let t = Double(i) / rate
                let env = max(0, sin(t * 2.6) * sin(t * 9.0 + 1)) * (0.6 + 0.4 * sin(t * 0.9))
                p[i] = Float(env * (0.55 * sin(2 * .pi * 170 * t) + 0.25 * sin(2 * .pi * 340 * t) + 0.12 * Double.random(in: -1...1)))
            }
            let file = try AVAudioFile(forWriting: tmp, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate,
                                                                   AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 24_000])
            try file.write(from: buf)
        } catch { return false }
        guard let data = try? Data(contentsOf: tmp) else { return false }
        try? FileManager.default.createDirectory(at: photosDir, withIntermediateDirectories: true)
        return (try? data.write(to: url)) != nil
        #else
        return false
        #endif
    }

    private func addPhoto(_ bytes: Data?, in id: String, voice: Bool = false, file: String? = nil) {
        guard let i = index(id) else { return }
        guard let bytes else { photoError = true; return }
        let pid = UUID().uuidString
        guard (try? bytes.write(to: Self.photoURL(pid), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { photoError = true; return }
        var m = Message(id: pid, text: "", date: .now, mine: true, state: .sending, photo: pid)
        if voice { m.voice = true }
        m.file = file
        conversations[i].messages.append(m)
        Notifier.sent(tones: conversationTones)
        save()
        if simulated {
            Task {
                try? await Task.sleep(for: .milliseconds(900)); update(m.id, in: id, .sent)
                try? await Task.sleep(for: .milliseconds(900)); update(m.id, in: id, .delivered)
            }
        } else { flushPhoto(m, in: id) }
    }

    /// Sends a waiting photo when its person is a direct neighbour; sends it again if no receipt came, then gives up.
    private func flushPhoto(_ m: Message, in cid: String) {
        guard let router, let pid = m.photo else { return }
        if cid.hasPrefix("g:") { flushGroupPhoto(m, in: cid, router: router, file: pid); return }
        if Date().timeIntervalSince(m.date) > MeshRouter.holdTime { update(m.id, in: cid, .failed); return }
        guard peers.contains(where: { $0.id == cid && $0.hops == 1 }) else { return }
        if let last = photoSentAt[m.id], Date().timeIntervalSince(last) < 30 { return }           // chunks are out, waiting for the receipt
        if (photoTries[m.id] ?? 0) >= 4 { update(m.id, in: cid, .failed); return }
        guard let bytes = try? Data(contentsOf: Self.photoURL(pid)) else { update(m.id, in: cid, .failed); return }
        let key = "photo." + m.id
        guard !inflight.contains(key) else { return }
        inflight.insert(key); photoTries[m.id, default: 0] += 1
        router.sendPhoto(bytes, to: cid, photoID: m.id, progress: { [weak self] f in Task { @MainActor in self?.photoProgress[m.id] = f } }) { [weak self] outcome in
            Task { @MainActor in
                guard let self else { return }
                self.inflight.remove(key); self.photoProgress[m.id] = nil
                switch outcome {
                case .sent: self.photoSentAt[m.id] = Date(); self.update(m.id, in: cid, .sent)   // all pieces out; receipt next
                case .failed: self.photoSentAt[m.id] = Date().addingTimeInterval(-20)             // try again soon
                default: self.photoTries[m.id, default: 1] -= 1                                    // person walked away: not a try
                }
            }
        }
    }

    /// A group photo or voice note: one sealed copy per member, each sent when that member is in direct range, with the
    /// copy id "<message id>.<member>" so receipts count toward "delivered" like group texts (see `markDelivered`).
    private func flushGroupPhoto(_ m: Message, in gid: String, router: MeshRouter, file: String) {
        let done = groupAcks[m.id] ?? []
        let waiting = groupTargets(gid).filter { !done.contains($0) }
        if waiting.isEmpty { return }
        // Nobody got it within the hold time: failed. Some members got it: it stays "sent" for the rest.
        if Date().timeIntervalSince(m.date) > MeshRouter.holdTime { if m.state == .sending { update(m.id, in: gid, .failed) }; return }
        guard let bytes = try? Data(contentsOf: Self.photoURL(file)) else { update(m.id, in: gid, .failed); return }
        for member in waiting where peers.contains(where: { $0.id == member && $0.hops == 1 }) {
            let copy = m.id + "." + member
            if let last = photoSentAt[copy], Date().timeIntervalSince(last) < 30 { continue }
            if (photoTries[copy] ?? 0) >= 4 { continue }
            let key = "photo." + copy
            guard !inflight.contains(key) else { continue }
            inflight.insert(key); photoTries[copy, default: 0] += 1
            router.sendPhoto(bytes, to: member, photoID: copy, group: gid,
                             progress: { [weak self] f in Task { @MainActor in self?.photoProgress[m.id] = f } }) { [weak self] outcome in
                Task { @MainActor in
                    guard let self else { return }
                    self.inflight.remove(key); self.photoProgress[m.id] = nil
                    switch outcome {
                    case .sent:
                        self.photoSentAt[copy] = Date()
                        if self.conversations.first(where: { $0.id == gid })?.messages.first(where: { $0.id == m.id })?.state == .sending {
                            self.update(m.id, in: gid, .sent)
                        }
                    case .failed: self.photoSentAt[copy] = Date().addingTimeInterval(-20)
                    default: self.photoTries[copy, default: 1] -= 1
                    }
                }
            }
        }
    }

    private func receivePhoto(from: String, name sent: String, photo: String, bytes: Data, group gid: String? = nil) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        guard !blocked.contains(from) else { return }
        // A group copy goes into the group we share with the sender; an unknown group falls back to the private chat.
        if let gid, gid.hasPrefix("g:"), !leftGroups.contains(gid), let i = index(gid), conversations[i].isGroup,
           conversations[i].members?.contains(where: { $0.id == from }) == true {
            guard !conversations[i].messages.contains(where: { $0.id == photo }) else { return }
            guard (try? bytes.write(to: Self.photoURL(photo), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return }
            let name = senderName(from, sent: sent, group: gid)
            var m = Message(id: photo, text: "", date: .now, mine: false, sender: name, photo: photo, senderID: from)
            if VoiceNote.looksLikeAudio(bytes) { m.voice = true } else if let doc = DocumentFile.unwrap(bytes) { m.file = doc.name }
            conversations[i].messages.append(m)
            if activeConversation != gid { conversations[i].unread += 1 }
            let groupName = conversations[i].peer.name
            alert(gid, title: "\(groupName) · \(name)", body: hidePreviews ? localized("New message") : (m.mediaLabel ?? ""))
            chime(gid)
            save()
            return
        }
        guard let request = strangerGate(from) else { return }
        let peer = peers.first { $0.id == from } ?? Peer(id: from, name: senderName(from, sent: sent), hops: 1, rssi: -80)
        ensureConversation(peer)
        guard let i = index(from), !conversations[i].messages.contains(where: { $0.id == photo }) else { return }
        if request { conversations[i].request = true }
        guard (try? bytes.write(to: Self.photoURL(photo), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil else { return }
        var m = Message(id: photo, text: "", date: .now, mine: false, photo: photo)
        if VoiceNote.looksLikeAudio(bytes) { m.voice = true } else if let doc = DocumentFile.unwrap(bytes) { m.file = doc.name }
        conversations[i].messages.append(m)
        if activeConversation != from { conversations[i].unread += 1 }
        alert(from, title: peer.name, body: hidePreviews ? localized("New message") : (m.mediaLabel ?? ""))
        chime(from)
        save()
    }

    /// Sends our last known position as a map link. `done(false)` when there is no permission or no position yet.
    func sendLocation(in id: String, done: @escaping (Bool) -> Void) {
        guard hasLocationPermission else { requestLocation(); done(false); return }
        useLocation(true)
        Task {
            for _ in 0..<10 where myLocation == nil { try? await Task.sleep(for: .milliseconds(500)) }
            var ok = false
            if let l = myLocation {
                send(String(format: "\u{1F4CD} https://www.openstreetmap.org/?mlat=%.5f&mlon=%.5f", locale: Locale(identifier: "en_US_POSIX"),
                            l.coordinate.latitude, l.coordinate.longitude), in: id)
                ok = true
            }
            useLocation(false)
            done(ok)
        }
    }

    // MARK: groups

    func createGroup(name: String, people: [Peer]) -> String {
        let id = "g:" + UUID().uuidString
        let members = [Member(id: deviceID, name: nickname)] + people.map { Member(id: $0.id, name: $0.name) }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        conversations.append(Conversation(id: id, peer: Peer(id: id, name: title, hops: 1, rssi: -50), messages: [], members: members))
        save()
        return id
    }

    /// Local only: this phone forgets the group and ignores its new messages. The others are not told.
    func leaveGroup(_ id: String) {
        conversations.removeAll { $0.id == id }
        leftGroups.insert(id)
        save()
    }

    // MARK: chat list and message actions (local only, nothing is sent)

    func togglePin(_ id: String) {
        guard let i = index(id) else { return }
        if conversations[i].isPinned { conversations[i].pinnedAt = nil }
        else {
            // like WhatsApp: at most 3 pinned chats, the oldest pin makes room
            let pinned = conversations.indices.filter { conversations[$0].isPinned }.sorted { conversations[$0].pinnedAt! < conversations[$1].pinnedAt! }
            if pinned.count >= 3 { conversations[pinned[0]].pinnedAt = nil }
            conversations[i].pinnedAt = .now
        }
        save()
    }
    func toggleMute(_ id: String) { guard let i = index(id) else { return }; conversations[i].muted = conversations[i].isMuted ? nil : true; save() }
    func toggleLock(_ id: String) { guard let i = index(id) else { return }; conversations[i].locked = conversations[i].isLocked ? nil : true; save() }
    func toggleFavorite(_ id: String) { guard let i = index(id) else { return }; conversations[i].favorite = conversations[i].isFavorite ? nil : true; save() }
    func toggleUnread(_ id: String) { guard let i = index(id) else { return }; conversations[i].unread = conversations[i].unread > 0 ? 0 : 1; save() }

    /// Empties a chat but keeps it in the list.
    func clearChat(_ id: String) {
        guard let i = index(id) else { return }
        for m in conversations[i].messages { if let p = m.photo { try? FileManager.default.removeItem(at: Self.photoURL(p)); photoCache.removeObject(forKey: p as NSString) } }
        conversations[i].messages.removeAll(); conversations[i].unread = 0; conversations[i].pinnedMessage = nil
        save()
    }

    /// Deletes one message from this phone ("Delete for me").
    func deleteMessage(_ mid: String, in id: String) {
        guard let i = index(id), let j = conversations[i].messages.firstIndex(where: { $0.id == mid }) else { return }
        if let p = conversations[i].messages[j].photo { try? FileManager.default.removeItem(at: Self.photoURL(p)); photoCache.removeObject(forKey: p as NSString) }
        conversations[i].messages.remove(at: j)
        if conversations[i].pinnedMessage == mid { conversations[i].pinnedMessage = nil }
        save()
    }

    func pinMessage(_ mid: String?, in id: String) { guard let i = index(id) else { return }; conversations[i].pinnedMessage = mid; save() }

    /// Notification for a new message, unless the chat is muted; locked chats never show the text.
    private func alert(_ cid: String, title: String, body: String) {
        let c = conversations.first { $0.id == cid }
        guard c?.isMuted != true else { return }
        let appLocked = UserDefaults.standard.bool(forKey: "appLock")   // App lock: no message text on the Lock Screen
        Notifier.notify(title: c?.isLocked == true ? localized("Locked chat") : title,
                        body: c?.isLocked == true || appLocked ? localized("New message") : hides(body) ? localized("Hidden message") : body)
    }

    /// Local only. A private chat or group is removed from this phone (a group is left, so its new messages are ignored);
    /// the Nearby channel always stays, so it is only emptied. New messages from the same person start a new chat.
    func deleteConversation(_ id: String) {
        if id == publicChannelID {
            guard let i = index(id) else { return }
            conversations[i].messages.removeAll()
            conversations[i].unread = 0
            save()
        } else if id.hasPrefix("g:") {
            leaveGroup(id)
        } else {
            conversations.removeAll { $0.id == id }
            save()
        }
    }

    func isMe(_ id: String) -> Bool { id == deviceID }

    private func groupTargets(_ id: String) -> [String] {
        (conversations.first { $0.id == id }?.members ?? []).map(\.id).filter { $0 != deviceID }
    }

    /// Sends the copies of `m` whose member is in range now; the rest wait in `groupPending`.
    private func flushGroup(_ m: Message, in gid: String) {
        guard let router, let c = conversations.first(where: { $0.id == gid }), let pending = groupPending[m.id] else { return }
        let members = (c.members ?? []).map { (id: $0.id, name: $0.id == deviceID ? nickname : $0.name) }
        for member in pending where peers.contains(where: { $0.id == member }) || keyBook.key(member) != nil {
            let key = "\(m.id).\(member)"
            guard !inflight.contains(key) else { continue }
            inflight.insert(key)
            router.sendGroup(m.text, group: gid, groupName: c.peer.name, members: members, to: member, msgID: m.id) { [weak self] outcome in
                Task { @MainActor in
                    guard let self else { return }
                    self.inflight.remove(key)
                    if outcome != .unreachable { self.groupPending[m.id]?.remove(member) }
                    let sending = self.conversations.first { $0.id == gid }?.messages.first { $0.id == m.id }?.state == .sending
                    if outcome == .sent { self.update(m.id, in: gid, .sent) }
                    else if outcome == .carried, sending { self.update(m.id, in: gid, .relayed) }
                    else if outcome == .failed, sending, self.groupPending[m.id]?.isEmpty ?? true { self.update(m.id, in: gid, .failed) }
                }
            }
        }
    }

    private func receiveGroup(from: String, name sent: String, group gid: String, groupName: String, members: [Member], text: String, hops: Int, id: String) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        guard !blocked.contains(from), !leftGroups.contains(gid), members.contains(where: { $0.id == deviceID }) else { return }
        let name = senderName(from, sent: sent, group: gid, members: members)
        if index(gid) == nil {
            // A new group from someone we have no chat with follows the strangers setting too.
            guard let request = strangerGate(from) else { return }
            conversations.append(Conversation(id: gid, peer: Peer(id: gid, name: groupName, hops: 1, rssi: -50), messages: [], members: members,
                                              request: request ? true : nil))
        }
        guard let i = index(gid), !conversations[i].messages.contains(where: { $0.id == id }) else { return }
        // Someone outside the group cannot write to it, rename it or add themselves (they would then get every message).
        guard conversations[i].members?.contains(where: { $0.id == from }) ?? true else {
            NLog.i("group", "message for \(NLog.s(gid)) from a non-member \(NLog.s(from)) dropped"); return
        }
        conversations[i].peer.name = String(groupName.prefix(40))
        conversations[i].members = members
        conversations[i].messages.append(Message(id: id, text: text, date: .now, mine: false, hops: hops, sender: name, senderID: from))
        if activeConversation != gid { conversations[i].unread += 1 }
        alert(gid, title: "\(groupName) · \(name)", body: preview(text))
        chime(gid)
        save()
    }

    // MARK: SOS

    var activeAlerts: Int { alerts.filter(\.active).count }
    var hasLocationPermission: Bool { locationStatus == .authorizedWhenInUse || locationStatus == .authorizedAlways }
    func requestLocation() { location.request() }

    func startSos() {
        guard mySos == nil else { return }
        mySos = UUID().uuidString
        useLocation(true)
        sendSosNow()
        sosTimer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in Task { @MainActor in self?.sendSosNow() } }
    }

    func stopSos() {
        guard let alarm = mySos else { return }
        mySos = nil
        sosTimer?.invalidate(); sosTimer = nil
        router?.sendSos(alarm: alarm, note: nil, loc: nil, end: true)
        useLocation(false)
    }

    private func sendSosNow() {
        guard let alarm = mySos else { return }
        router?.sendSos(alarm: alarm, note: sosNote, loc: sharedLocation)
    }

    /// "lat,lon,accuracy" when the user chose to attach it and we have a fix.
    private var sharedLocation: String? {
        guard shareLocation, let l = myLocation else { return nil }
        return String(format: "%.5f,%.5f,%ld", locale: Locale(identifier: "en_US_POSIX"),
                      l.coordinate.latitude, l.coordinate.longitude, Int(l.horizontalAccuracy.rounded()))
    }

    /// The SOS screen (for distances) and an active alarm each hold a "use"; GPS runs only while someone needs it.
    // MARK: Find my friend (live location for one contact, PROTOCOL.md section 15)

    struct FriendLocation: Equatable { var live: LiveLocation; var at: Date }
    /// Contacts sharing their live position with us, until their sharing ends.
    @Published var friendLocations: [String: FriendLocation] = [:]
    /// Contacts we share our live position with, and until when.
    @Published var sharingUntil: [String: Date] = [:]
    @Published var myHeading: Double?
    private var lastLiveSent: [String: (at: Date, loc: CLLocation)] = [:]
    private var liveTimer: Timer?
    private var headingUsers = 0

    func startSharing(with id: String, minutes: Int) {
        guard id != publicChannelID, !id.hasPrefix("g:"), hasLocationPermission else { return }
        if sharingUntil.isEmpty { useLocation(true); if !simulated { location.keepInBackground(true) } }
        sharingUntil[id] = Date().addingTimeInterval(Double(min(max(minutes, 1), 120)) * 60)
        lastLiveSent[id] = nil
        ensureLiveTimer()
        pushLive()
    }

    func stopSharing(with id: String, notify: Bool = true) {
        guard sharingUntil[id] != nil else { return }
        sharingUntil[id] = nil; lastLiveSent[id] = nil
        if notify { router?.sendLiveLocation(LiveLocation.stop, to: id) }
        if sharingUntil.isEmpty { if !simulated { location.keepInBackground(false) }; useLocation(false) }
    }

    /// The compass screen: the phone's heading only while it is open.
    func useHeading(_ on: Bool) {
        headingUsers = max(0, headingUsers + (on ? 1 : -1))
        if headingUsers > 0 { location.startHeading(); useLocation(true) } else { location.stopHeading(); useLocation(false) }
    }

    private func ensureLiveTimer() {
        guard liveTimer == nil else { return }
        liveTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.pushLive() } }
    }

    /// Sends our position to everyone we share with when we moved about 5 m (at most every 10 s) or every 30 s, ends
    /// sharing that ran out, and forgets friends whose sharing ended.
    func pushLive() {
        let now = Date()
        for (id, until) in Array(sharingUntil) {
            if until <= now { stopSharing(with: id); continue }
            guard let l = myLocation, now.timeIntervalSince(l.timestamp) < 120, l.horizontalAccuracy >= 0 else { continue }
            let last = lastLiveSent[id]
            let moved = last.map { l.distance(from: $0.loc) } ?? .infinity
            let age = last.map { now.timeIntervalSince($0.at) } ?? .infinity
            guard (moved >= 5 && age >= 10) || age >= 30 else { continue }
            let live = LiveLocation(lat: l.coordinate.latitude, lon: l.coordinate.longitude, accuracy: l.horizontalAccuracy, until: until)
            if simulated || router?.sendLiveLocation(live.payload, to: id) == true { lastLiveSent[id] = (now, l) }
        }
        for (id, f) in Array(friendLocations) where f.live.until <= now { friendLocations[id] = nil }
        if sharingUntil.isEmpty && friendLocations.isEmpty { liveTimer?.invalidate(); liveTimer = nil }
    }

    private func receiveLive(from: String, payload: String) {
        guard !simulated, !blocked.contains(from), let i = index(from), !conversations[i].isGroup else { return }
        if payload == LiveLocation.stop { friendLocations[from] = nil; return }
        guard let live = LiveLocation.parse(payload) else { return }
        let isNew = friendLocations[from] == nil
        friendLocations[from] = FriendLocation(live: live, at: Date())
        ensureLiveTimer()
        if isNew && activeConversation != from {
            alert(from, title: conversations[i].peer.name, body: localized("Shared their live location with you"))
        }
    }

    func useLocation(_ on: Bool) {
        locationUsers = max(0, locationUsers + (on ? 1 : -1))
        if locationUsers > 0 && hasLocationPermission { location.start() } else { location.stop() }
    }

    private func locationChanged(_ s: CLAuthorizationStatus) {
        locationStatus = s
        if locationUsers > 0 && hasLocationPermission { location.start() }
    }

    private func receiveSos(from: String, name sent: String, alarm: String, note: String?, loc: String?, hops: Int, signed: Bool) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        guard !blocked.contains(from) else { return }
        let p = MeshRouter.validLoc(loc)      // a bad position never crashes us (the router already drops those)
        let name = peers.first { $0.id == from }?.name ?? sent
        var a = SosAlert(alarm: alarm, from: from, name: name, note: note.map { String($0.prefix(200)) }, lat: p?.lat, lon: p?.lon,
                         accuracy: p?.accuracy, hops: hops, date: .now)
        a.signed = signed
        if let i = alerts.firstIndex(where: { $0.alarm == alarm && $0.from == from }) {
            // An unsigned copy never replaces a signed alarm (someone could move its position or let anyone end it), and an
            // ended alarm stays ended: a repeat or a replay does not ring again.
            guard alerts[i].active, signed || !alerts[i].signed else { return }
            alerts[i] = a
        } else {
            // At most 3 alarms per phone and 30 in all, so nobody can flood the list (oldest ended ones go first).
            guard alerts.filter({ $0.from == from && $0.active }).count < 3 else { return }
            alerts.insert(a, at: 0)
            if alerts.count > 30 {
                // Make room with an ended alarm, else the oldest unconfirmed one; a confirmed active alarm is never pushed out.
                if let old = alerts.lastIndex(where: { !$0.active }) ?? alerts.lastIndex(where: { !$0.signed }), old != 0 {
                    alerts.remove(at: old)
                } else { alerts.removeFirst(); return }
            }
            Notifier.alarm(title: "SOS · \(name)", body: note ?? "")
        }
    }

    /// A signed alarm can only be ended by a signed "SOS ended" from the same phone, so nobody can silence someone else's SOS.
    private func endSos(from: String, alarm: String, signed: Bool) {
        guard !simulated else { return }   // simulator demo data: no Bluetooth input
        for i in alerts.indices where alerts[i].from == from && alerts[i].alarm == alarm && (signed || !alerts[i].signed) { alerts[i].active = false }
    }

    private func ensurePublicChannel() {
        if index(publicChannelID) == nil {
            conversations.insert(Conversation(id: publicChannelID, peer: Peer(id: publicChannelID, name: "Nearby", hops: 1, rssi: -50), messages: []), at: 0)
        }
    }

    // MARK: persistence

    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("chat.json")
    }

    /// Writes the chat file soon (after a short pause), so a burst of changes is one write instead of many.
    private func save() {
        guard !simulated, !savePending else { return }
        savePending = true
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            savePending = false
            saveNow()
        }
    }

    /// Writes the chat file now. Also runs when the app goes to the background or is closed.
    func saveNow() {
        guard !simulated else { return }
        let keep = keepKeysFor()
        let keys = keyBook.all().filter { keep.contains($0.key) }.mapValues { $0.base64EncodedString() }
        let skeys = signBook.all().filter { keep.contains($0.key) }.mapValues { $0.base64EncodedString() }
        let state = SavedState(nickname: nickname, conversations: conversations, verified: Array(verified), leftGroups: Array(leftGroups), keys: keys,
                               skeys: skeys, blocked: Array(blocked), pinned: Array(pinnedSigners))
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: Self.fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            Self.excludeFromBackup(Self.fileURL)   // an atomic write makes a new file, so mark it each time
            if !photoFolderMarked { photoFolderMarked = true; Self.excludeFromBackup(Self.photosDir) }   // folders from older versions
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: Self.fileURL), let s = try? JSONDecoder().decode(SavedState.self, from: data) else { return }
        conversations = s.conversations
        verified = Set(s.verified)
        leftGroups = Set(s.leftGroups ?? [])
        blocked = Set(s.blocked ?? [])
        pinnedSigners = Set(s.pinned ?? [])
        keyBook.replace((s.keys ?? [:]).compactMapValues { Data(base64Encoded: $0) })
        signBook.replace((s.skeys ?? [:]).compactMapValues { Data(base64Encoded: $0) })
        prune()
        // Group messages still "sending" go to every member again (who is pending is not saved).
        for c in conversations where c.isGroup {
            for m in c.messages where m.mine && m.state == .sending { groupPending[m.id] = Set(groupTargets(c.id)) }
        }
        // Messages still marked "sending" stay queued; they are retried when the person is next in range.
    }

    // MARK: demo data (simulator)

    private func seed() {
        peers = [
            Peer(id: "a", name: "Maja", hops: 1, rssi: -48, verified: true, fingerprint: "DEMO", avatar: Avatars.encode(Avatars.emojis[6], 1)),
            Peer(id: "b", name: "Erik", hops: 1, rssi: -66, avatar: Avatars.encode(Avatars.emojis[21], 3)),
            Peer(id: "c", name: "Noor", hops: 2, rssi: -78, via: "b", avatar: Avatars.encode(Avatars.emojis[13], 2)),
            Peer(id: "d", name: "Luca", hops: 3, rssi: -88, via: "c"),
            Peer(id: "e", name: "Sofia", hops: 2, rssi: -72, verified: true, via: "a", avatar: Avatars.encode(Avatars.emojis[9], 5)),
        ]
        let now = Date()
        conversations = [
            Conversation(id: publicChannelID, peer: Peer(id: publicChannelID, name: "Nearby", hops: 1, rssi: -50), messages: [
                Message(text: DemoText.t("Anyone near the main stage?"), date: now.addingTimeInterval(-300), mine: false, sender: "Luca", senderID: "d"),
                Message(text: DemoText.t("Yes, by the left speaker"), date: now.addingTimeInterval(-240), mine: true, state: .sent)], unread: 0),
            Conversation(id: "a", peer: peers[0], messages: [
                Message(text: DemoText.t("Are you at the north gate?"), date: now.addingTimeInterval(-900), mine: false),
                Message(text: DemoText.t("Yes, by the water stand"), date: now.addingTimeInterval(-840), mine: true),
                Message(text: DemoText.t("Coming now 👋"), date: now.addingTimeInterval(-60), mine: false)]
                + (Self.demoVoice() ? [Message(id: "demo-voice", text: "", date: now.addingTimeInterval(-30), mine: false, photo: "demo-voice", voice: true)] : [])
                + (Self.demoPhoto() ? [Message(id: "demo-photo-a", text: "", date: now.addingTimeInterval(-20), mine: false, photo: "demo-photo")] : []),
                unread: 1),
            Conversation(id: "c", peer: peers[2], messages: [
                Message(text: DemoText.t("Relayed through Erik, nice range"), date: now.addingTimeInterval(-7200), mine: false, hops: 2)]),
            Conversation(id: "g:demo", peer: Peer(id: "g:demo", name: DemoText.t("Festival crew"), hops: 1, rssi: -50), messages: [
                Message(text: DemoText.t("Meet at the waterfall at 8?"), date: now.addingTimeInterval(-1500), mine: false, sender: "Maja", senderID: "a"),
                Message(text: DemoText.t("Works for me"), date: now.addingTimeInterval(-1400), mine: false, hops: 2, sender: "Erik", senderID: "b"),
                Message(text: DemoText.t("See you there"), date: now.addingTimeInterval(-1300), mine: true)]
                + (Self.demoPhoto() ? [Message(id: "demo-photo", text: "", date: now.addingTimeInterval(-1200), mine: false, sender: "Maja",
                                               photo: "demo-photo", senderID: "a")] : [])
                + (Self.demoVoice() ? [Message(id: "demo-voice-g", text: "", date: now.addingTimeInterval(-1100), mine: false, sender: "Erik",
                                               photo: "demo-voice", senderID: "b", voice: true)] : []),
                members: [Member(id: deviceID, name: nickname), Member(id: "a", name: "Maja"), Member(id: "b", name: "Erik")]),
        ]
        // Near the simulator's default position (Apple Park), so the SOS tab shows a distance and direction.
        myLocation = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 37.3349, longitude: -122.0090), altitude: 0,
                                horizontalAccuracy: 6, verticalAccuracy: 10, timestamp: now)
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "liveDemo") {   // simulator check: Maja shares her position, about 85 m north-east
            friendLocations["a"] = FriendLocation(live: LiveLocation(lat: 37.33544, lon: -122.00830, accuracy: 5,
                                                                      until: now.addingTimeInterval(24 * 60)), at: now.addingTimeInterval(-12))
            myHeading = 0
            if UserDefaults.standard.bool(forKey: "liveShareDemo") { sharingUntil["a"] = now.addingTimeInterval(18 * 60) }
        }
        #endif
        posts = [
            Post(id: "demo-p1", from: "e", name: "Sofia", text: DemoText.t("Free water refills at the info tent until 18:00"), exp: now.addingTimeInterval(5 * 3600), mine: false, hops: 2,
                 signed: true),
            Post(id: "demo-p2", from: "d", name: "Luca", text: DemoText.t("Found: blue backpack near stage B. Ask at the info tent."), exp: now.addingTimeInterval(40 * 60), mine: false, hops: 3),
        ]
        var noor = SosAlert(alarm: "demo-sos", from: "c", name: "Noor", note: DemoText.t("Twisted ankle by the lake path"),
                            lat: 37.3372, lon: -122.0071, accuracy: 9, hops: 2, date: now.addingTimeInterval(-120))
        noor.signed = !UserDefaults.standard.bool(forKey: "signPreview")   // signed in demo data; unsigned only for the label preview
        alerts = [noor]
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "signPreview") {   // a second alarm from a verified contact, for the preview
            var maja = SosAlert(alarm: "demo-sos2", from: "a", name: "Maja", note: "Lost my group near the main stage",
                                lat: 37.3361, lon: -122.0102, accuracy: 12, hops: 1, date: now.addingTimeInterval(-40))
            maja.signed = true
            alerts.insert(maja, at: 0)
            if let i = index(publicChannelID) {   // a channel message from a verified contact
                var m = Message(text: "Water is free at the info tent", date: now.addingTimeInterval(-200), mine: false, sender: "Maja", senderID: "a")
                m.signed = true
                conversations[i].messages.insert(m, at: 1)
            }
        }
        #endif
    }

    private func drift() {
        Task { while true {
            try? await Task.sleep(for: .seconds(2.5))
            guard simulated else { continue }
            for i in peers.indices { peers[i].rssi = max(-95, min(-40, peers[i].rssi + Int.random(in: -3...3))) }
        } }
    }
}

// MARK: - Move to another phone

/// A transfer file holds this phone's identity (private key, id, name, picture), its chats and, optionally, photos and
/// voice notes, sealed with a key made from a password (PBKDF2-SHA256, 600,000 rounds; ChaCha20-Poly1305). Without the
/// password nobody can open it. Layout: "NSXFER1" | salt (16 bytes) | rounds (UInt32, big-endian) | sealed box.
extension ChatStore {
    enum TransferError: LocalizedError {
        case wrongPassword, notATransferFile, noIdentity
        var errorDescription: String? {
            switch self {
            case .wrongPassword: localized("Wrong password, or the file is damaged.")
            case .notATransferFile: localized("This is not a Nearsend transfer file.")
            case .noIdentity: localized("This phone has no identity to move yet.")
            }
        }
    }

    private struct Transfer: Codable {
        var v = 1
        var deviceID: String
        var nickname: String
        var avatar: String?
        var key: Data
        var state: Data?
        var photos: [String: Data]
    }

    private static let transferMagic = Data("NSXFER1".utf8)
    private static let transferAAD = Data("nearsend-transfer-v1".utf8)
    private static let transferRounds: UInt32 = 600_000

    /// Throws if derivation fails, so a file is never sealed with an all-zero key.
    private static func transferKey(_ password: String, salt: Data, rounds: UInt32) throws -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32)
        let status = salt.withUnsafeBytes { s in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), password, password.utf8.count,
                                 s.bindMemory(to: UInt8.self).baseAddress, salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds, &out, out.count)
        }
        guard status == kCCSuccess else { throw CryptoError.badKey }
        return SymmetricKey(data: out)
    }

    /// Writes the transfer file to a temporary folder and returns it, to be shared (AirDrop, Files…).
    func makeTransferFile(password: String, includePhotos: Bool) throws -> URL {
        saveNow()
        if KeyStore.exportKey() == nil { _ = try? KeyStore.loadOrCreate() }   // the simulator (demo data) never made one
        guard let key = KeyStore.exportKey() else { throw TransferError.noIdentity }
        var photos: [String: Data] = [:]
        if includePhotos, let files = try? FileManager.default.contentsOfDirectory(at: Self.photosDir, includingPropertiesForKeys: nil) {
            for f in files where f.pathExtension == "img" { photos[f.deletingPathExtension().lastPathComponent] = try? Data(contentsOf: f) }
        }
        let t = Transfer(deviceID: deviceID, nickname: nickname, avatar: myAvatar, key: key,
                         state: try? Data(contentsOf: Self.fileURL), photos: photos)
        var salt = Data(count: 16)
        guard salt.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }) == errSecSuccess else { throw CryptoError.badData }
        let box = try ChaChaPoly.seal(try JSONEncoder().encode(t), using: try Self.transferKey(password, salt: salt, rounds: Self.transferRounds),
                                      authenticating: Self.transferAAD)
        var rounds = Self.transferRounds.bigEndian
        let file = Self.transferMagic + salt + Data(bytes: &rounds, count: 4) + box.combined
        let day = Date().formatted(.iso8601.year().month().day())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Nearsend transfer \(day).nearsend")
        try file.write(to: url, options: [.atomic, .completeFileProtection])
        NLog.i("app", "transfer file made (\(photos.count) photos)")
        return url
    }

    /// Replaces this phone's identity, chats and settings with the ones in the file. Bluetooth restarts as that identity.
    func restoreTransfer(from url: URL, password: String) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try Data(contentsOf: url)
        let head = Self.transferMagic.count
        guard file.count > head + 20, file.prefix(head) == Self.transferMagic else { throw TransferError.notATransferFile }
        let salt = file.subdata(in: head..<head + 16)
        let rounds = file.subdata(in: head + 16..<head + 20).reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard (100_000...5_000_000).contains(rounds) else { throw TransferError.notATransferFile }
        let plain: Data
        do {
            plain = try ChaChaPoly.open(ChaChaPoly.SealedBox(combined: file.subdata(in: head + 20..<file.count)),
                                        using: try Self.transferKey(password, salt: salt, rounds: rounds), authenticating: Self.transferAAD)
        } catch { throw TransferError.wrongPassword }
        let t = try JSONDecoder().decode(Transfer.self, from: plain)
        try KeyStore.replace(with: t.key)

        stopSos()
        transport?.stop(); timer?.invalidate()
        router = nil; transport = nil; started = false; inflight = []
        handed = []; posts = []; alerts = []; peers = []; photoProgress = [:]; photoCache.removeAllObjects()
        try? FileManager.default.removeItem(at: Self.photosDir)
        for (id, data) in t.photos { try? data.write(to: Self.photoURL(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        if let state = t.state { try state.write(to: Self.fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]) }
        else { try? FileManager.default.removeItem(at: Self.fileURL) }
        deviceID = t.deviceID; UserDefaults.standard.set(t.deviceID, forKey: "deviceID")
        nickname = t.nickname
        if let a = t.avatar { changeAvatar(a) }
        conversations = []
        load()
        ensurePublicChannel()
        NLog.i("app", "transfer restored (\(t.photos.count) photos)")
        startIfNeeded()
    }
}

// MARK: - Demo text (debug)

/// Debug builds only: the simulator's demo chats in the chosen app language, so the store pictures for each country show
/// messages in that language. The App Store build has no demo data and returns the English text unchanged.
enum DemoText {
    // Columns: sv, es, fr, de, pt, it, ar, tr, ru, zh-Hans, ja
    private static let codes = ["sv", "es", "fr", "de", "pt", "it", "ar", "tr", "ru", "zh-Hans", "ja"]
    private static let table: [String: [String]] = [
        "Anyone near the main stage?": ["Någon nära stora scenen?", "¿Alguien cerca del escenario principal?", "Quelqu'un près de la grande scène ?",
            "Jemand an der Hauptbühne?", "Alguém perto do palco principal?", "Qualcuno vicino al palco principale?", "هل أحد قرب المسرح الرئيسي؟",
            "Ana sahneye yakın olan var mı?", "Кто-нибудь у главной сцены?", "有人在主舞台附近吗？", "メインステージの近くに誰かいる？"],
        "Yes, by the left speaker": ["Ja, vid vänstra högtalaren", "Sí, junto al altavoz izquierdo", "Oui, près de l'enceinte de gauche",
            "Ja, am linken Lautsprecher", "Sim, junto à coluna da esquerda", "Sì, vicino alla cassa di sinistra", "نعم، عند السماعة اليسرى",
            "Evet, soldaki hoparlörün yanında", "Да, у левой колонки", "在，左边音箱旁边", "うん、左のスピーカーのそば"],
        "Are you at the north gate?": ["Är du vid norra ingången?", "¿Estás en la puerta norte?", "Tu es à l'entrée nord ?",
            "Bist du am Nordeingang?", "Estás na entrada norte?", "Sei all'ingresso nord?", "هل أنت عند البوابة الشمالية؟",
            "Kuzey kapısında mısın?", "Ты у северного входа?", "你在北门吗？", "北ゲートにいる？"],
        "Yes, by the water stand": ["Ja, vid vattenståndet", "Sí, junto al puesto de agua", "Oui, au stand d'eau",
            "Ja, am Wasserstand", "Sim, junto à banca da água", "Sì, al punto acqua", "نعم، عند كشك الماء",
            "Evet, su standının yanında", "Да, у стойки с водой", "在，饮水点旁边", "うん、給水所のところ"],
        "Coming now 👋": ["Kommer nu 👋", "Ya voy 👋", "J'arrive 👋", "Komme gleich 👋", "Vou já 👋", "Arrivo 👋", "قادم الآن 👋",
            "Geliyorum 👋", "Иду 👋", "马上到 👋", "今行くね 👋"],
        "Relayed through Erik, nice range": ["Skickat via Erik, bra räckvidd", "Llegó a través de Erik, buen alcance",
            "Relayé par Erik, belle portée", "Über Erik weitergeleitet, gute Reichweite", "Passou pelo Erik, bom alcance",
            "Passato tramite Erik, ottima portata", "وصل عبر إريك، مدى رائع", "Erik üzerinden geldi, menzil iyi",
            "Дошло через Эрика, отличная дальность", "经 Erik 转发，距离不错", "Erik経由で届いた、いい距離"],
        "Festival crew": ["Festivalgänget", "Grupo del festival", "La bande du festival", "Festival-Crew", "Malta do festival",
            "Gruppo festival", "رفاق المهرجان", "Festival ekibi", "Фестивальная компания", "音乐节小队", "フェス仲間"],
        "Meet at the waterfall at 8?": ["Ses vid vattenfallet kl. 8?", "¿Nos vemos en la cascada a las 8?",
            "On se retrouve à la cascade à 20 h ?", "Treffen um 8 am Wasserfall?", "Encontramo-nos na cascata às 8?",
            "Ci vediamo alla cascata alle 8?", "نلتقي عند الشلال الساعة 8؟", "8'de şelalede buluşalım mı?",
            "Встречаемся у водопада в 8?", "8 点在瀑布那儿见？", "8時に滝の前で集合？"],
        "Works for me": ["Funkar för mig", "Me va bien", "Ça me va", "Passt mir", "Por mim, ótimo", "Per me va bene", "مناسب لي",
            "Bana uyar", "Мне подходит", "我可以", "大丈夫"],
        "See you there": ["Vi ses där", "Nos vemos allí", "À tout à l'heure", "Bis dann", "Até já", "Ci vediamo lì", "أراكم هناك",
            "Orada görüşürüz", "До встречи", "到时见", "じゃあ、そこで"],
        "Free water refills at the info tent until 18:00": ["Gratis vattenpåfyllning vid infotältet till 18.00",
            "Agua gratis en la carpa de información hasta las 18:00", "Eau gratuite à la tente d'info jusqu'à 18 h",
            "Kostenlos Wasser nachfüllen am Infozelt bis 18 Uhr", "Água grátis na tenda de informações até às 18h00",
            "Acqua gratis alla tenda info fino alle 18:00", "ماء مجاني عند خيمة الاستعلامات حتى 18:00",
            "Bilgi çadırında 18.00'e kadar ücretsiz su", "Бесплатная вода у инфопалатки до 18:00", "信息帐篷免费加水，至 18:00",
            "インフォメーションテントで18時まで給水無料"],
        "Found: blue backpack near stage B. Ask at the info tent.": [
            "Hittad: blå ryggsäck vid scen B. Fråga i infotältet.", "Encontrada: mochila azul cerca del escenario B. Pregunta en información.",
            "Trouvé : sac à dos bleu près de la scène B. Demandez à l'info.", "Gefunden: blauer Rucksack bei Bühne B. Frag am Infozelt.",
            "Encontrada: mochila azul perto do palco B. Pergunte nas informações.", "Trovato: zaino blu vicino al palco B. Chiedi alla tenda info.",
            "عُثر على حقيبة ظهر زرقاء قرب المسرح B. اسأل في خيمة الاستعلامات.", "Bulundu: B sahnesi yakınında mavi sırt çantası. Bilgi çadırına sorun.",
            "Найден синий рюкзак у сцены B. Спросите в инфопалатке.", "捡到：B 舞台附近的蓝色背包，请到信息帐篷认领。",
            "落とし物：Bステージ近くで青いリュック。インフォテントへ。"],
        "Twisted ankle by the lake path": ["Stukad fot vid sjöstigen", "Torcedura de tobillo junto al camino del lago",
            "Cheville tordue près du chemin du lac", "Knöchel umgeknickt am Seeweg", "Torci o tornozelo junto ao caminho do lago",
            "Caviglia slogata sul sentiero del lago", "التواء في الكاحل قرب طريق البحيرة", "Göl yolunda bileğimi burktum",
            "Подвернул ногу у тропы к озеру", "在湖边小路扭伤了脚踝", "湖の小道で足首をひねった"],
    ]

    static func t(_ en: String) -> String {
        #if DEBUG
        let lang = UserDefaults.standard.string(forKey: "language") ?? "system"
        guard let i = codes.firstIndex(of: lang), let row = table[en], i < row.count else { return en }
        return row[i]
        #else
        return en
        #endif
    }
}
