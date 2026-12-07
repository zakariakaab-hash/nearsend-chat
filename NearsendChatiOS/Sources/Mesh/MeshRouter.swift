import Foundation

/// `carried`: a phone nearby took a copy for someone who is away. `held`: nobody is around, so we keep carrying it ourselves.
/// `unreachable` means we have no key for the person (nothing to carry).
enum SendOutcome { case sent, unreachable, failed, carried, held }

/// Wire packet (JSON). See PROTOCOL.md. Optional fields are omitted when nil.
struct Packet: Codable {
    var v: Int = 2
    var t: String            // "hi" | "ann" | "msg" | "gm" | "pub" | "post" | "img" | "sos" | "sosx" | "ack" | "vfy"
    var id: String
    var src: String
    var dst: String? = nil
    var ttl: Int
    var ts: Int64
    var n: String? = nil     // sender nickname
    var pk: String? = nil    // ann: base64 X25519 public key
    var ct: String? = nil    // msg: base64 sealed text; img: base64 chunk of a sealed photo
    var tx: String? = nil    // pub / post: plain text
    var ref: String? = nil   // ack: id of the message being acknowledged; sos/sosx: alarm id; post: post id; img: photo id
    var loc: String? = nil   // sos: "lat,lon,accuracyMeters"
    var exp: Int64? = nil    // post: expiry, ms since epoch
    var av: String? = nil    // ann: avatar "<emoji>|<colour index>"
    var ix: Int? = nil       // img: index of this chunk; msg / gm: index of this piece of a long message
    var cnt: Int? = nil      // img: number of chunks in the photo; msg / gm: number of pieces (ref = the message id)
    var g: String? = nil     // img: group id when the photo or voice note belongs to a group chat (each member gets their own sealed copy)
    var sk: String? = nil    // ann / hi: base64 Ed25519 signing public key (section 12)
    var sg: String? = nil    // pub / post / sos / sosx: base64 Ed25519 signature over `signedBytes` (section 12)
}

/// Sealed body of a "gm" packet: group id ("g:..."), group name, members (id + name, sender included) and the text.
struct GroupBody: Codable {
    struct Member: Codable { var id: String; var n: String }
    var g: String
    var gn: String?
    var m: [Member]?
    var tx: String
}

/// Multi-hop relay. Transport independent: the BLE layer (or a test harness) feeds packets in and
/// provides `transmit`. Peers announce themselves every few seconds; announcements, public messages and
/// direct messages are flooded with a hop limit and de-duplicated by packet id. Packets for someone who is away are
/// carried (up to 24 hours) and handed over when that person comes into range.
final class MeshRouter {
    static let startTTL = 5
    static let maxTextBytes = 180                      // one piece: fits one Bluetooth write, so every version reads it
    static let maxLongChars = 2000                     // a private or group message, sent as pieces (PROTOCOL.md section 16)
    static let maxPieces = 50                          // 2,000 characters of 4-byte emoji need 45
    static let peerTimeout: TimeInterval = 40
    static let holdTime: TimeInterval = 24 * 3600      // carried packets and announcements live at most a day
    static let maxHeld = 200
    static let maxPosts = 50
    static let photoChunk = 700                         // bytes of sealed photo per packet
    static let maxPhotoChunks = 90                      // about 60 KB sealed, the most we accept

    // Crowds (PROTOCOL.md section 14). Nothing here changes what goes over the air, only how much of it each phone sends.
    static let crowdNeighbours = 6                      // this many phones in direct range, or
    static let crowdPeople = 25                         // this many people known, counts as a crowd
    static let crowdAnnHops = 2                         // in a crowd, announcements are passed on only to 2 hops
    static let annRelayGap: TimeInterval = 20           // and each phone's announcement at most once per 20 s
    static let crowdPeerTimeout: TimeInterval = 75      // announcements come less often in a crowd: forget people later
    static let aimFreshness: TimeInterval = 60          // a path learnt from an announcement is trusted this long
    static let thinFrom = 8                             // public messages are thinned by phones with this many neighbours
    static let relayBurst = 30.0                        // fair share: a sender's packets we pass on, at once...
    static let relayPerSecond = 0.5                     // ...and refilled per second (30 a minute)
    static let maxHeldPerSender = 40                    // of the 200 carried packets, at most 40 from one sender
    static let maxPostsPerSender = 5                    // of the 50 kept announcements, at most 5 from one sender

    /// `via`: the neighbour a relayed peer's announcement came through (network view).
    private struct PeerInfo { var name: String; var pk: Data; var hops: Int; var lastSeen: Date; var direct: Bool; var via: String? = nil; var avatar: String? = nil
        var confirmed = false }   // name and picture came in an announcement signed with their known signing key

    private final class Incoming {
        let src: String; let cnt: Int; var parts: [Data?]; var last: Date; var group: String?
        init(src: String, cnt: Int, last: Date) { self.src = src; self.cnt = cnt; parts = Array(repeating: nil, count: cnt); self.last = last }
    }

    let myID: String
    var myName: String
    private let crypto: MeshCrypto
    var now: () -> Date = { Date() }

    /// Link ids are "out:<id>" (we connected to that phone and can write to it) or "in:<id>" (it connected to us and we reply
    /// with notifications). A neighbour can have both; direct sends prefer "out:".
    var transmit: ((_ link: String, _ data: Data, _ done: @escaping (Bool) -> Void) -> Void)?
    var onPeers: (([Peer]) -> Void)?
    var onText: ((_ from: String, _ name: String, _ text: String, _ hops: Int, _ msgID: String) -> Void)?
    /// `signed`: the sender's signature checked out with the signing key we know for them (section 12).
    var onPublic: ((_ from: String, _ name: String, _ text: String, _ id: String, _ signed: Bool) -> Void)?
    var onDelivered: ((_ msgID: String) -> Void)?
    /// A private message we already had arrived again: the sender did not get our receipt. The app re-sends a read receipt.
    var onRepeat: ((_ from: String, _ msgID: String) -> Void)?
    /// A live-location update (or "v1;stop") sealed for us by a contact (PROTOCOL.md section 15).
    var onLiveLocation: ((_ from: String, _ payload: String) -> Void)?
    /// QR verification arrived: `from` proved it holds the key we know for it (`fingerprint`) and echoed `code`.
    var onVerify: ((_ from: String, _ fingerprint: String, _ code: String) -> Void)?
    var onGroup: ((_ from: String, _ name: String, _ group: String, _ groupName: String, _ members: [(id: String, name: String)],
                   _ text: String, _ hops: Int, _ msgID: String) -> Void)?
    var onSos: ((_ from: String, _ name: String, _ alarm: String, _ note: String?, _ loc: String?, _ hops: Int, _ signed: Bool) -> Void)?
    var onSosEnd: ((_ from: String, _ alarm: String, _ signed: Bool) -> Void)?
    /// Announcement `post` (stable id) from `from`, shown until `exp` (ms since epoch). Called once per post.
    var onPost: ((_ from: String, _ name: String, _ post: String, _ text: String, _ exp: Int64, _ hops: Int, _ signed: Bool) -> Void)?
    /// A photo from a contact arrived complete and was opened: (from, name, photo id, image bytes).
    var onPhoto: ((_ from: String, _ name: String, _ photo: String, _ bytes: Data, _ group: String?) -> Void)?
    /// Keys of people met before who are not in range now (saved contacts): to seal to them and to open what they sent through a carrier.
    var savedKey: ((_ id: String) -> Data?)?
    /// A peer's key was seen (direct or announced); the app saves it for contacts.
    var onKey: ((_ id: String, _ pk: Data) -> Void)?
    /// Signing keys (section 12): saved ones for people met before, and a callback when a new one is learnt.
    var savedSigningKey: ((_ id: String) -> Data?)?
    var onSigningKey: ((_ id: String, _ key: Data) -> Void)?
    /// Privacy settings: pass on and carry other people's packets; send read receipts (`sendAcks`, the Read receipts switch).
    var relay = true
    /// Random numbers for thinning public floods in a crowd; tests replace it to get the same result every run.
    var random: () -> Double = { Double.random(in: 0..<1) }
    var sendAcks = true
    /// Our own picture (emoji and colour), announced to everyone nearby.
    var myAvatar: String?

    private var links: [String: String] = [:]      // link id -> peer id (direct neighbours; possibly two links per peer)
    private var peers: [String: PeerInfo] = [:]
    private var rssi: [String: Int] = [:]
    private var seen = Set<String>()
    private var seenOrder: [String] = []
    private var held: [String: (packet: Packet, until: Date)] = [:]   // packet id -> packet for someone away
    private var heldOrder: [String] = []                              // oldest first
    private var posts: [String: Packet] = [:]                         // post id -> announcement
    private var signingKeys: [String: Data] = [:]                     // peer id -> Ed25519 public key (first one seen is kept)
    private var pinnedSigners = Set<String>()                         // ids whose signing key came from a code scanned in person
    private var incoming: [String: Incoming] = [:]                    // photo id -> chunks received so far
    private var donePhotos: [String] = []
    private var ticks = 0
    private var annRelayedAt: [String: Date] = [:]                    // peer id -> when we last passed on its announcement
    private var reAckedAt: [String: Date] = [:]                       // message id -> when we last confirmed a repeat of it
    // Long messages (PROTOCOL.md section 16). Sent: delivery key -> pieces without a receipt yet; piece packet id -> (key, index).
    private var outPieces: [String: (left: Set<Int>, at: Date)] = [:]
    private var pieceOf: [String: (key: String, ix: Int)] = [:]
    // Received: "<sender>|<message id>" -> pieces so far; finished messages are remembered so a late repeat is not shown twice.
    private var inPieces: [String: (cnt: Int, parts: [Int: String], at: Date)] = [:]
    private var joined: [String: Date] = [:]
    private var budget: [String: (tokens: Double, at: Date)] = [:]    // sender id -> relay allowance left
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(id: String, name: String, crypto: MeshCrypto) { myID = id; myName = name; self.crypto = crypto }

    /// A long message cut into pieces of at most `maxTextBytes`, preferably after a space or line break, so that older
    /// versions, which show each piece as its own message, still show readable pieces. Joined again by plain concatenation.
    static func pieces(_ text: String) -> [String] {
        let all = Array(String(text.prefix(maxLongChars)))
        var out: [String] = []; var cur: [Character] = []; var n = 0
        for ch in all {
            let c = ch.utf8.count
            if n + c > maxTextBytes, !cur.isEmpty {
                // Cut after the last space in the final quarter of the piece, if there is one.
                if let sp = cur.lastIndex(where: { $0 == " " || $0 == "\n" }), sp >= cur.count * 3 / 4, sp < cur.count - 1 {
                    out.append(String(cur[...sp])); cur = Array(cur[(sp + 1)...])
                } else { out.append(String(cur)); cur = [] }
                n = cur.reduce(0) { $0 + $1.utf8.count }
            }
            cur.append(ch); n += c
        }
        if !cur.isEmpty || out.isEmpty { out.append(String(cur)) }
        return Array(out.prefix(maxPieces))
    }

    static func clip(_ s: String) -> String {
        var out = ""; var n = 0
        for ch in s { let c = ch.utf8.count; if n + c > maxTextBytes { break }; out.append(ch); n += c }
        return out
    }

    // MARK: neighbours

    /// `sayHello`: when we opened the link ("out:") we tell the other phone who we are, so it can answer over the same
    /// connection even though it never discovered us (the one-directional link problem).
    /// An id never changes its key (Erase everything makes a new id too). A different key for an id we already know, from a
    /// saved contact or a live neighbour, is someone pretending to be that person: refuse it, so messages stay encrypted
    /// to the real one.
    private func keyConflicts(_ id: String, _ pk: Data) -> Bool {
        let known = savedKey?(id).flatMap { $0.count == 32 ? $0 : nil } ?? peers[id]?.pk
        guard let known, known != pk else { return false }
        NLog.i("mesh", "refused a different key for \(NLog.s(id)): possible impersonation")
        return true
    }

    func neighborConnected(link: String, id: String, name: String, pk: Data, sayHello: Bool = true) {
        guard id != myID, pk.count == 32, !keyConflicts(id, pk) else { return }
        links[link] = id
        peers[id] = PeerInfo(name: name, pk: pk, hops: 1, lastSeen: now(), direct: true)
        NLog.i("mesh", "neighbour up \(NLog.s(id)) link=\(NLog.l(link)) sayHello=\(sayHello) (\(links.count) link(s))")
        onKey?(id, pk)
        emitPeers()
        if sayHello { sendHello(to: link) }
        sendAnnounce(to: [link])
        shareStored(link: link, id: id)
    }

    /// Bluetooth is off: nobody is reachable, also the people we only heard of through others.
    func forgetEveryone() {
        guard !links.isEmpty || !peers.isEmpty else { return }
        NLog.i("mesh", "bluetooth off: forgetting \(peers.count) peer(s)")
        links.removeAll(); peers.removeAll(); rssi.removeAll()
        emitPeers()
    }

    func neighborLost(link: String) {
        guard let id = links.removeValue(forKey: link) else { return }
        NLog.i("mesh", "neighbour down \(NLog.s(id)) link=\(NLog.l(link)) (\(links.count) link(s) left)")
        if !links.values.contains(id) { peers.removeValue(forKey: id); rssi.removeValue(forKey: id) }
        emitPeers()
    }

    private func sendHello(to link: String) {
        var p = Packet(t: "hi", id: UUID().uuidString, src: myID, ttl: 1, ts: ms())
        p.n = myName; p.pk = crypto.publicKey.base64EncodedString(); p.sk = crypto.signingPublicKey.base64EncodedString()
        p = signedAnnounce(p)
        remember(p.id)
        write(p, on: link)
    }

    // MARK: signatures (PROTOCOL.md section 12)

    /// What a signature covers: everything a relay does not change (not the packet id, ttl or dst; a post's copies get new ids).
    static func signedBytes(_ p: Packet) -> Data {
        let parts = ["nearsend-sig-v1", p.t, p.src, String(p.ts), p.n ?? "", p.tx ?? "", p.ref ?? "", p.loc ?? "", p.exp.map(String.init) ?? ""]
        return Data(parts.joined(separator: "\u{1F}").utf8)
    }
    /// What an announcement's signature covers ("hi" and "ann", section 12): name, keys and picture, so a stranger who
    /// copies a contact's public key cannot rename them or change their picture. Older apps send it unsigned.
    static func announceBytes(_ p: Packet) -> Data {
        let parts = ["nearsend-ann-v1", p.t, p.src, String(p.ts), p.n ?? "", p.pk ?? "", p.sk ?? "", p.av ?? ""]
        return Data(parts.joined(separator: "\u{1F}").utf8)
    }
    private func signedAnnounce(_ p: Packet) -> Packet {
        var q = p; q.sg = crypto.sign(Self.announceBytes(p))?.base64EncodedString(); return q
    }
    /// Only a key pinned in person decides anything: `true` signed with it; `false` unsigned or a wrong signature
    /// (dropped: the real phone always signs). A key learned over the air could have been planted by someone else, so
    /// for those the answer is `nil` (shown, never confirmed) and a wrong signature cannot cut the real phone off.
    private func checkAnnounce(_ p: Packet) -> Bool? {
        guard pinnedSigners.contains(p.src), let key = signingKeys[p.src] else { return nil }
        guard let s = p.sg, let sig = Data(base64Encoded: s) else { return false }
        return MeshCrypto.verify(sig, of: Self.announceBytes(p), key: key)
    }
    /// A signing key checked in person (from a scanned contact code): replaces whatever was learned over the air.
    func pinSigningKey(_ id: String, _ key: Data) {
        guard key.count == 32 else { return }
        signingKeys[id] = key
        pinnedSigners.insert(id)
    }
    var signingPublicKey: Data { crypto.signingPublicKey }
    /// The public key we currently hear for an id (a live neighbour or announcement), if any.
    func currentKey(_ id: String) -> Data? { peers[id]?.pk }

    /// Ids from other phones that become file names (photo and document ids): letters, digits, "-", "_" and "." only,
    /// no "..". Up to 128 characters: a group copy is "<message id>.<member id>", 73 characters with two UUIDs.
    static func isSafeID(_ id: String) -> Bool {
        guard (1...128).contains(id.count), !id.contains("..") else { return false }
        return id.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) && $0.isASCII || $0 == "-" || $0 == "." || $0 == "_" }
    }
    /// An SOS position "lat,lon,accuracy": three finite numbers in range, or nil (a bad one must never crash a phone).
    static func validLoc(_ loc: String?) -> (lat: Double, lon: Double, accuracy: Int)? {
        guard let loc, loc.utf8.count <= 80 else { return nil }
        let raw = loc.split(separator: ",", omittingEmptySubsequences: false)
        let parts = raw.compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard raw.count == 3, parts.count == 3, parts.allSatisfy({ $0.isFinite }),
              (-90...90).contains(parts[0]), (-180...180).contains(parts[1]), (0...100_000).contains(parts[2]) else { return nil }
        return (parts[0], parts[1], Int(parts[2].rounded()))
    }
    private func signed(_ p: Packet) -> Packet {
        var q = p; q.sg = crypto.sign(Self.signedBytes(p))?.base64EncodedString(); return q
    }
    /// Learns a peer's signing key; the first one seen for an id (or saved for a contact) is kept, a different one refused.
    private func learnSigningKey(_ id: String, _ b64: String?) {
        guard let b64, let key = Data(base64Encoded: b64), key.count == 32 else { return }
        if let known = signingKeys[id] ?? savedSigningKey?(id) {
            if known != key { NLog.i("mesh", "refused a different signing key for \(NLog.s(id))") }
            else { signingKeys[id] = known }
            return
        }
        signingKeys[id] = key
        onSigningKey?(id, key)
    }
    /// `true` signed by the sender; `nil` cannot tell: no signing key known (a stranger) or no signature (an older app, or
    /// relayed by one that drops the field); `false` forged: we know the sender's key and the signature is wrong.
    /// Unconfirmed messages are still shown (never an SOS lost), but get no check mark and cannot end a signed SOS.
    private func check(_ p: Packet) -> Bool? {
        guard let key = signingKeys[p.src] ?? savedSigningKey?(p.src), let s = p.sg, let sig = Data(base64Encoded: s) else { return nil }
        return MeshCrypto.verify(sig, of: Self.signedBytes(p), key: key)
    }
    /// SOS, SOS end and channel messages are live: refuse copies older than 15 minutes or more than 5 minutes ahead.
    private func isFresh(_ p: Packet) -> Bool {
        let age = ms() - p.ts
        return age <= 15 * 60 * 1000 && age >= -5 * 60 * 1000
    }

    func updateRSSI(link: String, rssi value: Int) {
        guard let id = links[link] else { return }
        if let old = rssi[id], abs(old - value) < 4 { return }      // small wobble: nothing to redraw
        rssi[id] = value
        emitPeers()
    }

    private func write(_ p: Packet, on link: String) {
        guard let data = try? encoder.encode(p) else { return }
        transmit?(link, data) { _ in }
    }

    // MARK: carrying packets for people who are away

    /// A phone came into range: deliver what we carry for it, give it a copy of the rest to carry too, and show it the
    /// announcements it may have missed.
    private func shareStored(link: String, id: String) {
        expire()
        deliverHeld(to: id)
        for p in heldPackets() where p.dst != id && (relay || p.src == myID) {
            var q = p; q.ttl = Self.startTTL
            write(q, on: link)
        }
        for p in Array(posts.values) where relay || p.src == myID {
            var copy = Packet(t: "post", id: UUID().uuidString, src: p.src, ttl: 1, ts: p.ts)
            copy.n = p.n; copy.tx = p.tx; copy.ref = p.ref; copy.exp = p.exp; copy.sg = p.sg
            remember(copy.id)
            write(copy, on: link)
        }
    }

    /// `id` became reachable: send what we hold for it. Copies handed straight to it are done; flooded ones stay until acked.
    private func deliverHeld(to id: String) {
        for p in heldPackets() where p.dst == id {
            let direct = bestLink(for: id) != nil
            NLog.i("mesh", "deliver held \(p.t) \(NLog.s(p.id)) to \(NLog.s(id)) direct=\(direct)")
            var q = p; q.ttl = Self.startTTL
            route(q, except: nil) { [weak self] r in if r == .sent && direct { self?.dropHeld(p.id) } }
        }
    }

    private func hold(_ p: Packet) {
        guard let dst = p.dst, dst != myID else { return }
        dropHeld(p.id)
        NLog.i("mesh", "hold \(p.t) \(NLog.s(p.id)) for \(NLog.s(dst)) (\(held.count + 1) held)")
        let sent = Date(timeIntervalSince1970: Double(p.ts) / 1000)
        held[p.id] = (p, min(sent, now()).addingTimeInterval(Self.holdTime))   // a sender clock in the future cannot keep it longer
        heldOrder.append(p.id)
        // Fair share of the store: one sender cannot push everyone else's carried messages out.
        let mine = heldOrder.filter { held[$0]?.packet.src == p.src }
        if mine.count > Self.maxHeldPerSender, let oldest = mine.first { dropHeld(oldest) }
        while heldOrder.count > Self.maxHeld { held.removeValue(forKey: heldOrder.removeFirst()) }
    }

    private func dropHeld(_ id: String) {
        if held.removeValue(forKey: id) != nil { heldOrder.removeAll { $0 == id } }
    }

    private func heldPackets() -> [Packet] { heldOrder.compactMap { held[$0]?.packet } }

    private func expire() {
        let t = now()
        for (id, h) in held where h.until < t { dropHeld(id) }
        let nowMs = ms()
        posts = posts.filter { ($0.value.exp ?? 0) > nowMs }
    }

    private func keyOf(_ id: String) -> Data? {
        if let k = peers[id]?.pk { return k }
        if let k = savedKey?(id), k.count == 32 { return k }
        return nil
    }

    // MARK: periodic

    /// Call every ~8 seconds: floods our announcement and forgets relayed peers we stopped hearing about.
    func tick() {
        ticks += 1
        let crowd = crowded
        let cutoff = now().addingTimeInterval(-(crowd ? Self.crowdPeerTimeout : Self.peerTimeout))
        let before = peers.count
        peers = peers.filter { $0.value.direct || $0.value.lastSeen > cutoff }
        if peers.count != before { emitPeers() }
        expire()
        let t = now()
        incoming = incoming.filter { t.timeIntervalSince($0.value.last) <= 120 }
        annRelayedAt = annRelayedAt.filter { t.timeIntervalSince($0.value) < 60 }
        reAckedAt = reAckedAt.filter { t.timeIntervalSince($0.value) < 60 }
        inPieces = inPieces.filter { t.timeIntervalSince($0.value.at) < Self.holdTime }
        joined = joined.filter { t.timeIntervalSince($0.value) < Self.holdTime }
        outPieces = outPieces.filter { t.timeIntervalSince($0.value.at) < Self.holdTime }
        pieceOf = pieceOf.filter { outPieces[$0.value.key] != nil }
        budget = budget.filter { t.timeIntervalSince($0.value.at) < 120 }
        // In a crowd, announce every other tick: with hundreds of phones the announcements alone would fill the air.
        if !crowd || ticks % 2 == 1 { sendAnnounce(to: allBestLinks(except: nil)) }
    }

    // MARK: crowds

    /// Bluetooth asks before swapping a link out in a crowd: links to contacts stay.
    func isContactLink(_ link: String) -> Bool {
        guard let id = links[link] else { return false }
        return savedKey?(id) != nil
    }

    /// Ids of the phones in direct range.
    func neighbourIDs() -> Set<String> { Set(links.values) }

    /// How many carried packets come from `src` (tests: the fair share of the store).
    func heldCount(from src: String) -> Int { held.values.filter { $0.packet.src == src }.count }

    /// The phone behind `link` is also connected through another link (it connected to us as well).
    func hasOtherLink(_ link: String) -> Bool {
        guard let id = links[link] else { return false }
        return links.contains { $0.key != link && $0.value == id }
    }

    /// Many phones in direct range, or many people known: send less (see the constants above).
    var crowded: Bool { Set(links.values).count >= Self.crowdNeighbours || peers.count >= Self.crowdPeople }

    /// Chance that we pass on a public message (pub, post) that did not come straight from its sender: always with fewer
    /// than 8 neighbours, three in four or more with many, where every phone hears it from several neighbours anyway.
    func relayChance() -> Double {
        let n = Set(links.values).count
        guard n >= Self.thinFrom else { return 1 }
        return max(0.75, min(1, 6.5 / Double(n)))
    }

    /// Fair share: each sender gets `relayBurst` packets passed on at once, refilled at `relayPerSecond`.
    private func spend(_ src: String) -> Bool {
        let t = now()
        var b = budget[src] ?? (Self.relayBurst, t)
        b.tokens = min(Self.relayBurst, b.tokens + t.timeIntervalSince(b.at) * Self.relayPerSecond); b.at = t
        guard b.tokens >= 1 else { budget[src] = b; return false }
        b.tokens -= 1; budget[src] = b
        return true
    }

    private func sendAnnounce(to targets: [String]) {
        var p = Packet(t: "ann", id: UUID().uuidString, src: myID, ttl: Self.startTTL, ts: ms())
        p.n = myName; p.pk = crypto.publicKey.base64EncodedString(); p.av = myAvatar; p.sk = crypto.signingPublicKey.base64EncodedString()
        p = signedAnnounce(p)
        remember(p.id)
        guard let data = try? encoder.encode(p) else { return }
        for l in targets { transmit?(l, data) { _ in } }
    }

    // MARK: sending

    /// Sends now if `dst` is reachable. If not, but we know its key (a contact), the message is stored and carried:
    /// `.carried` when a phone nearby took a copy, `.held` when nobody is around yet. `.unreachable` only without a key.
    func sendText(_ text: String, to dst: String, msgID: String, completion: @escaping (SendOutcome) -> Void) {
        guard let pk = keyOf(dst) else { completion(.unreachable); return }
        let parts = Self.pieces(text)
        if parts.count == 1 {
            guard let ct = try? crypto.seal(parts[0], peerPK: pk, myID: myID, peerID: dst, aad: msgID) else { completion(.failed); return }
            var p = Packet(t: "msg", id: msgID, src: myID, dst: dst, ttl: Self.startTTL, ts: ms())
            p.ct = ct.base64EncodedString()               // no name: private packets don't repeat it (PROTOCOL.md, Names)
            sendOrCarry(p, completion: completion)
            return
        }
        sendPieces(parts, key: msgID, msgID: msgID, completion: completion) { i, part in
            let id = "\(msgID)#\(i)"
            guard let ct = try? self.crypto.seal(part, peerPK: pk, myID: self.myID, peerID: dst, aad: id) else { return nil }
            var p = Packet(t: "msg", id: id, src: self.myID, dst: dst, ttl: Self.startTTL, ts: self.ms())
            p.ct = ct.base64EncodedString()
            return p
        }
    }

    /// Sends the pieces of a long message that have no receipt yet (all of them the first time). `key` is what
    /// `onDelivered` reports once every piece is confirmed: the message id, or "<message id>.<member>" for a group copy.
    private func sendPieces(_ parts: [String], key: String, msgID: String, completion: @escaping (SendOutcome) -> Void,
                            make: (Int, String) -> Packet?) {
        let left = outPieces[key]?.left ?? Set(parts.indices)
        outPieces[key] = (left, now())
        var packets: [Packet] = []
        for i in parts.indices where left.contains(i) {
            guard var p = make(i, parts[i]) else { completion(.failed); return }
            p.ix = i; p.cnt = parts.count; p.ref = msgID
            pieceOf[p.id] = (key, i)
            packets.append(p)
        }
        guard !packets.isEmpty else { completion(.sent); return }
        // One outcome for the whole message: the least good of its pieces.
        let rank: [SendOutcome] = [.sent, .carried, .held, .unreachable, .failed]
        var worst = SendOutcome.sent; var pending = packets.count
        for p in packets {
            sendOrCarry(p) { r in
                if (rank.firstIndex(of: r) ?? 4) > (rank.firstIndex(of: worst) ?? 0) { worst = r }
                pending -= 1
                if pending == 0 { completion(worst) }
            }
        }
    }

    /// A receipt for one piece; the whole message counts as delivered once every piece has one.
    private func delivered(_ ref: String) {
        guard let (key, ix) = pieceOf[ref] else { onDelivered?(ref); return }
        pieceOf[ref] = nil
        guard var o = outPieces[key] else { return }
        o.left.remove(ix)
        if o.left.isEmpty { outPieces[key] = nil; onDelivered?(key) } else { outPieces[key] = o }
    }

    /// Keeps a received piece; returns the whole text once every piece is there (exactly once per message).
    private func collect(_ p: Packet, text: String) -> (msgID: String, text: String)? {
        guard let ref = p.ref, !ref.isEmpty, !ref.contains("#"), let ix = p.ix, let cnt = p.cnt,
              (2...Self.maxPieces).contains(cnt), (0..<cnt).contains(ix),
              p.id == "\(ref)#\(ix)" || p.id.hasPrefix("\(ref)#\(ix).") else { return nil }
        let k = p.src + "|" + ref
        guard joined[k] == nil else { return nil }
        var e = inPieces[k] ?? (cnt, [:], now())
        guard e.cnt == cnt else { return nil }
        e.parts[ix] = text; e.at = now()
        if e.parts.count == cnt {
            inPieces[k] = nil; joined[k] = now()
            return (ref, (0..<cnt).map { e.parts[$0] ?? "" }.joined())
        }
        inPieces[k] = e
        return nil
    }

    /// "Find my friend": one live-location update for a contact. Sealed like a message, sent only when the contact is
    /// reachable (an old position is worthless), never carried for later and never acknowledged, to keep the mesh quiet.
    @discardableResult
    func sendLiveLocation(_ payload: String, to dst: String) -> Bool {
        guard peers[dst] != nil, let pk = keyOf(dst) else { return false }
        let id = UUID().uuidString
        guard let ct = try? crypto.seal(payload, peerPK: pk, myID: myID, peerID: dst, aad: id) else { return false }
        var p = Packet(t: "loc", id: id, src: myID, dst: dst, ttl: Self.startTTL, ts: ms())
        p.ct = ct.base64EncodedString()
        remember(id)
        route(p, except: nil, completion: nil)
        return true
    }

    private func sendOrCarry(_ p: Packet, completion: @escaping (SendOutcome) -> Void) {
        // A message sent again (no receipt yet) is flooded: the path we aimed it at the first time may be gone.
        let retry = seen.contains(p.id)
        remember(p.id)
        if let dst = p.dst, peers[dst] != nil { route(p, except: nil, aimed: !retry, completion: completion); return }
        hold(p)
        route(p, except: nil) { r in completion(r == .sent ? .carried : .held) }
    }

    /// Public announcement, kept by every phone until `exp` (at most a day) and shown to phones that arrive later.
    func sendPost(_ text: String, postID: String, exp: Int64) {
        var p = Packet(t: "post", id: UUID().uuidString, src: myID, ttl: Self.startTTL, ts: ms())
        p.n = myName; p.tx = Self.clip(text); p.ref = postID
        p.exp = min(exp, ms() + Int64(Self.holdTime * 1000))
        p = signed(p)
        remember(p.id); keepPost(p)
        route(p, except: nil, completion: nil)
    }

    private func keepPost(_ p: Packet) {
        guard let ref = p.ref else { return }
        posts[ref] = p
        let theirs = posts.filter { $0.value.src == p.src }
        if theirs.count > Self.maxPostsPerSender, let oldest = theirs.min(by: { ($0.value.exp ?? 0) < ($1.value.exp ?? 0) })?.key {
            posts.removeValue(forKey: oldest)
        }
        while posts.count > Self.maxPosts, let victim = posts.min(by: { ($0.value.exp ?? 0) < ($1.value.exp ?? 0) })?.key { posts.removeValue(forKey: victim) }
    }

    func sendPublic(_ text: String, msgID: String, completion: @escaping (SendOutcome) -> Void) {
        var p = Packet(t: "pub", id: msgID, src: myID, dst: nil, ttl: Self.startTTL, ts: ms())
        p.n = myName; p.tx = Self.clip(text)
        p = signed(p)
        remember(msgID)
        route(p, except: nil, completion: completion)
    }

    /// After scanning `dst`'s QR code: send back its one-time `code`, sealed to the key `pk` taken from the QR.
    func sendVerify(_ code: String, to dst: String, pk: Data, completion: @escaping (SendOutcome) -> Void) {
        let id = UUID().uuidString
        guard let ct = try? crypto.seal(code, peerPK: pk, myID: myID, peerID: dst, aad: id) else { completion(.failed); return }
        var p = Packet(t: "vfy", id: id, src: myID, dst: dst, ttl: Self.startTTL, ts: ms())
        p.ct = ct.base64EncodedString()               // no name: private packets don't repeat it (PROTOCOL.md, Names)
        remember(id)
        route(p, except: nil, completion: completion)
    }

    /// One sealed copy of a group message for member `dst`; the packet id is "<msgID>.<dst>" so each copy is acked on its own.
    func sendGroup(_ text: String, group: String, groupName: String, members: [(id: String, name: String)], to dst: String,
                   msgID: String, completion: @escaping (SendOutcome) -> Void) {
        guard let pk = keyOf(dst) else { completion(.unreachable); return }
        let id = "\(msgID).\(dst)"
        let parts = Self.pieces(text)
        if parts.count > 1 {
            sendPieces(parts, key: id, msgID: msgID, completion: completion) { i, part in
                let pid = "\(msgID)#\(i).\(dst)"
                let body = GroupBody(g: group, gn: groupName, m: members.map { GroupBody.Member(id: $0.id, n: $0.name) }, tx: part)
                guard let json = try? self.encoder.encode(body), let str = String(data: json, encoding: .utf8),
                      let ct = try? self.crypto.seal(str, peerPK: pk, myID: self.myID, peerID: dst, aad: pid) else { return nil }
                var p = Packet(t: "gm", id: pid, src: self.myID, dst: dst, ttl: Self.startTTL, ts: self.ms())
                p.ct = ct.base64EncodedString()
                return p
            }
            return
        }
        let body = GroupBody(g: group, gn: groupName, m: members.map { GroupBody.Member(id: $0.id, n: $0.name) }, tx: parts[0])
        guard let json = try? encoder.encode(body), let str = String(data: json, encoding: .utf8),
              let ct = try? crypto.seal(str, peerPK: pk, myID: myID, peerID: dst, aad: id) else { completion(.failed); return }
        var p = Packet(t: "gm", id: id, src: myID, dst: dst, ttl: Self.startTTL, ts: ms())
        p.ct = ct.base64EncodedString()               // no name: private packets don't repeat it (PROTOCOL.md, Names)
        sendOrCarry(p, completion: completion)
    }

    /// SOS goes to everyone, unencrypted, like "pub". The app repeats it while the alarm is on; `alarm` ties repeats together.
    func sendSos(alarm: String, note: String?, loc: String?, end: Bool = false) {
        var p = Packet(t: end ? "sosx" : "sos", id: UUID().uuidString, src: myID, ttl: Self.startTTL, ts: ms())
        p.n = myName; p.ref = alarm
        if !end, let note, !note.trimmingCharacters(in: .whitespaces).isEmpty { p.tx = Self.clip(note) }
        if !end { p.loc = loc }
        p = signed(p)
        remember(p.id)
        route(p, except: nil, completion: nil)
    }

    // MARK: photos: sealed, cut into chunks, sent one by one to a neighbour, never passed on (PROTOCOL.md section 11)

    /// Sends `bytes` (an already compressed image) to `dst`, which must be a direct Bluetooth neighbour we have the key of.
    /// Completion: `.sent` when every chunk was handed to Bluetooth (the receipt comes later through `onDelivered`),
    /// `.unreachable` when the person is not in direct range (or walked away), `.failed` on a write error.
    func sendPhoto(_ bytes: Data, to dst: String, photoID: String, group: String? = nil, progress: @escaping (Double) -> Void, completion: @escaping (SendOutcome) -> Void) {
        guard let pk = keyOf(dst) else { NLog.i("photo", "send to \(NLog.s(dst)) waits: no key yet"); completion(.unreachable); return }
        guard peers[dst]?.direct == true, bestLink(for: dst) != nil else {
            NLog.i("photo", "send to \(NLog.s(dst)) waits: not a direct neighbour (direct=\(peers[dst]?.direct == true), link=\(bestLink(for: dst) != nil))")
            completion(.unreachable); return
        }
        guard let sealed = try? crypto.sealData(bytes, peerPK: pk, myID: myID, peerID: dst, aad: photoID) else { completion(.failed); return }
        let cnt = (sealed.count + Self.photoChunk - 1) / Self.photoChunk
        NLog.i("photo", "send to \(NLog.s(dst)): \(bytes.count) bytes, \(cnt) chunk(s)")
        guard cnt <= Self.maxPhotoChunks else { completion(.failed); return }
        func next(_ i: Int) {
            if i == cnt { NLog.i("photo", "send done, \(cnt) chunk(s) handed to Bluetooth"); completion(.sent); return }
            guard let link = bestLink(for: dst) else { NLog.i("photo", "send stopped at chunk \(i)/\(cnt): peer gone"); completion(.unreachable); return }
            let lo = i * Self.photoChunk, hi = min(sealed.count, (i + 1) * Self.photoChunk)
            var p = Packet(t: "img", id: UUID().uuidString, src: myID, dst: dst, ttl: 1, ts: ms())
            p.ct = sealed.subdata(in: lo..<hi).base64EncodedString(); p.ref = photoID; p.ix = i; p.cnt = cnt; p.g = group
            remember(p.id)
            guard let data = try? encoder.encode(p), let t = transmit else { completion(.failed); return }
            t(link, data) { ok in
                if ok { progress(Double(i + 1) / Double(cnt)); next(i + 1) } else { NLog.i("photo", "chunk \(i)/\(cnt) write failed"); completion(.failed) }
            }
        }
        next(0)
    }

    private func receiveImg(_ p: Packet) {
        guard let ref = p.ref, Self.isSafeID(ref), let ix = p.ix, let cnt = p.cnt,
              (1...Self.maxPhotoChunks).contains(cnt), (0..<cnt).contains(ix) else { return }
        if donePhotos.contains(ref) {
            // Sent again: our receipt was lost. Confirm once more (on its last chunk, so a repeat gets one receipt).
            if ix == cnt - 1 { NLog.i("photo", "repeat of \(NLog.s(ref)) from \(NLog.s(p.src)): receipt sent again"); sendAck(to: p.src, ref: ref) }
            return
        }
        guard let pk = keyOf(p.src) else {                            // only from people whose key we have
            if ix == 0 { NLog.i("photo", "from \(NLog.s(p.src)) dropped: no key for the sender yet") }
            return
        }
        guard let s = p.ct, let part = Data(base64Encoded: s), !part.isEmpty, part.count <= Self.photoChunk + 16 else { return }
        let inc: Incoming
        if let existing = incoming[ref] { inc = existing }
        else {
            guard incoming.count < 4 else { return }
            inc = Incoming(src: p.src, cnt: cnt, last: now())
            incoming[ref] = inc
        }
        guard inc.src == p.src, inc.cnt == cnt else { return }
        inc.parts[ix] = part; inc.last = now(); if let g = p.g { inc.group = g }
        guard !inc.parts.contains(where: { $0 == nil }) else { return }
        incoming.removeValue(forKey: ref)
        var sealed = Data()
        for piece in inc.parts { if let piece { sealed.append(piece) } }
        guard let bytes = try? crypto.openData(sealed, peerPK: pk, myID: myID, peerID: p.src, aad: ref) else {
            NLog.i("photo", "from \(NLog.s(p.src)): all \(cnt) chunk(s) arrived but could not be opened"); return
        }
        NLog.i("photo", "received from \(NLog.s(p.src)): \(bytes.count) bytes in \(cnt) chunk(s)")
        donePhotos.append(ref); if donePhotos.count > 100 { donePhotos.removeFirst() }
        onPhoto?(p.src, p.n ?? peers[p.src]?.name ?? "?", ref, bytes, inc.group)
        // A photo is confirmed even when delivery receipts are off: without it the sender cannot tell a lost chunk from success.
        sendAck(to: p.src, ref: ref)
    }

    // MARK: receiving

    func receive(_ data: Data, from link: String?) {
        guard let p = try? decoder.decode(Packet.self, from: data), p.v == 2, p.src != myID else { return }
        if seen.contains(p.id) {
            // A repeat of a private message for us means our receipt was lost on the way: answer it again, once (a flooded
            // repeat arrives here as several copies).
            if p.t == "msg", p.dst == myID, now().timeIntervalSince(reAckedAt[p.id] ?? .distantPast) > 10 {
                reAckedAt[p.id] = now(); ack(p); onRepeat?(p.src, p.id)
            }
            return
        }
        remember(p.id)
        let hops = max(1, Self.startTTL + 1 - p.ttl)
        if p.t != "ann" {
            NLog.i("mesh", "rx \(p.t) \(NLog.s(p.id)) from \(NLog.s(p.src)) to \(p.dst == nil ? "all" : (p.dst == myID ? "me" : NLog.s(p.dst))) ttl=\(p.ttl) hops=\(hops) via \(NLog.l(link))")
        }
        switch p.t {
        case "hi":                       // a phone that connected to us introduces itself; we can now reply over that connection
            guard let link, let s = p.pk, let pk = Data(base64Encoded: s), pk.count == 32 else { return }
            let verdict = checkAnnounce(p)
            if verdict == false { NLog.i("mesh", "hi from \(NLog.s(p.src)) dropped: bad signature"); return }
            if !keyConflicts(p.src, pk) { learnSigningKey(p.src, p.sk) }
            neighborConnected(link: link, id: p.src, name: p.n ?? "?", pk: pk, sayHello: false)
            if verdict == true { peers[p.src]?.confirmed = true; emitPeers() }
        case "ann":
            guard let s = p.pk, let pk = Data(base64Encoded: s), pk.count == 32, !keyConflicts(p.src, pk) else { return }
            let verdict = checkAnnounce(p)
            if verdict == false { NLog.i("mesh", "ann from \(NLog.s(p.src)) dropped: bad signature"); return }
            learnSigningKey(p.src, p.sk)
            let direct = peers[p.src]?.direct ?? false
            let wasKnown = peers[p.src] != nil
            peers[p.src] = PeerInfo(name: String((p.n ?? "?").prefix(40)), pk: pk, hops: direct ? 1 : hops, lastSeen: now(), direct: direct,
                                    via: direct ? nil : link.flatMap { links[$0] }, avatar: Avatars.valid(p.av), confirmed: verdict == true)
            onKey?(p.src, pk)
            emitPeers()
            if !wasKnown { NLog.i("mesh", "new peer \(NLog.s(p.src)) via announcement, \(hops) hop(s)"); deliverHeld(to: p.src) }
            forward(p, from: link)
        case "msg":
            if p.dst == myID {
                guard let pk = keyOf(p.src), let s = p.ct, let ct = Data(base64Encoded: s),
                      let text = try? crypto.open(ct, peerPK: pk, myID: myID, peerID: p.src, aad: p.id) else {
                    NLog.i("mesh", "msg \(NLog.s(p.id)) from \(NLog.s(p.src)) dropped: no key, wrong key or damaged"); return
                }
                ack(p)
                if p.cnt != nil {                          // a piece of a long message: shown once all pieces are here
                    if let whole = collect(p, text: text) { onText?(p.src, p.n ?? peers[p.src]?.name ?? "?", whole.text, hops, whole.msgID) }
                    return
                }
                onText?(p.src, p.n ?? peers[p.src]?.name ?? "?", text, hops, p.id)
            } else { passOn(p, from: link) }
        case "loc":                      // live location for one contact: opened by them, passed on (never held) by others
            if p.dst == myID {
                guard let pk = keyOf(p.src), let s = p.ct, let ct = Data(base64Encoded: s),
                      let payload = try? crypto.open(ct, peerPK: pk, myID: myID, peerID: p.src, aad: p.id) else { return }
                onLiveLocation?(p.src, payload)
            } else { forward(p, from: link) }
        case "img":
            if p.dst == myID { receiveImg(p) }      // photos only ever go to one neighbour: never forwarded
        case "post":
            guard let ref = p.ref, let tx = p.tx, let e = p.exp else { return }
            let verdict = check(p)
            if verdict == false { NLog.i("mesh", "post \(NLog.s(ref)) from \(NLog.s(p.src)) dropped: bad signature"); return }
            // Senders cap posts at a day; one that claims longer is refused (its signed expiry cannot be shortened by us).
            guard e > ms(), e <= ms() + Int64(Self.holdTime * 1000) + 5 * 60 * 1000 else { return }
            let exp = e
            let fresh = posts[ref] == nil
            var kept = p; kept.dst = nil
            keepPost(kept)
            if fresh { onPost?(p.src, p.n ?? "?", ref, tx, exp, hops, verdict == true) }
            forward(p, from: link)
        case "gm":
            if p.dst == myID {
                guard let pk = keyOf(p.src), let s = p.ct, let ct = Data(base64Encoded: s),
                      let str = try? crypto.open(ct, peerPK: pk, myID: myID, peerID: p.src, aad: p.id),
                      let body = try? decoder.decode(GroupBody.self, from: Data(str.utf8)),
                      body.g.hasPrefix("g:"), !body.tx.isEmpty else {
                    NLog.i("mesh", "group msg \(NLog.s(p.id)) from \(NLog.s(p.src)) dropped: no key, wrong key or damaged"); return
                }
                let members = (body.m ?? []).filter { !$0.id.isEmpty }.map { (id: $0.id, name: $0.n) }
                let gn = body.gn.flatMap { $0.isEmpty ? nil : $0 } ?? "?"
                ack(p)
                if p.cnt != nil {
                    if let whole = collect(p, text: body.tx) { onGroup?(p.src, p.n ?? peers[p.src]?.name ?? "?", body.g, gn, members, whole.text, hops, whole.msgID) }
                    return
                }
                onGroup?(p.src, p.n ?? peers[p.src]?.name ?? "?", body.g, gn, members, body.tx, hops, String(p.id.split(separator: ".").first ?? ""))
            } else { passOn(p, from: link) }
        case "pub", "sos", "sosx":
            // Forged (we know the sender's signing key and the signature fails) or stale: not shown, not passed on.
            var verdict = check(p)
            // A channel message with a wrong signature is dropped. An SOS never is: the signing key we hold may have been
            // planted by someone else before we first heard the real phone, so it is shown as unconfirmed instead.
            if verdict == false && p.t == "pub" { NLog.i("mesh", "pub \(NLog.s(p.id)) from \(NLog.s(p.src)) dropped: bad signature"); return }
            if verdict == false { NLog.i("mesh", "\(p.t) \(NLog.s(p.id)) from \(NLog.s(p.src)): signature does not match, shown unconfirmed"); verdict = nil }
            guard isFresh(p) else { NLog.i("mesh", "\(p.t) \(NLog.s(p.id)) dropped: too old or from the future"); return }
            if p.t == "sos", p.loc != nil, Self.validLoc(p.loc) == nil { NLog.i("mesh", "sos \(NLog.s(p.id)) dropped: bad position"); return }
            switch p.t {
            case "pub": if let tx = p.tx { onPublic?(p.src, p.n ?? "?", tx, p.id, verdict == true) }
            case "sos": if let alarm = p.ref { onSos?(p.src, p.n ?? "?", alarm, p.tx, p.loc, hops, verdict == true) }
            default: if let alarm = p.ref { onSosEnd?(p.src, alarm, verdict == true) }
            }
            forward(p, from: link)
        case "ack":
            if let ref = p.ref { dropHeld(ref) }            // delivered: carriers drop their copy as the ack passes
            if p.dst == myID, let ref = p.ref { delivered(ref) } else { passOn(p, from: link) }
        case "vfy":
            if p.dst == myID {
                guard let info = peers[p.src], let s = p.ct, let ct = Data(base64Encoded: s),
                      let code = try? crypto.open(ct, peerPK: info.pk, myID: myID, peerID: p.src, aad: p.id) else { return }
                onVerify?(p.src, MeshCrypto.fingerprint(info.pk), code)
            } else { passOn(p, from: link) }
        default: break
        }
    }

    // MARK: internals

    /// Delivery receipts are always sent: without one the sender shows "Waiting for a phone nearby" for good, keeps
    /// sending again, and phones carrying a copy never drop it. The Read receipts setting (`sendAcks`) covers only `sendRead`.
    private func ack(_ p: Packet) {
        sendAck(to: p.src, ref: p.id)
    }

    /// A read receipt is an ordinary ack whose ref is "r:<message id>": every version passes acks on, and versions
    /// without read receipts find no message with that id and ignore it (PROTOCOL.md, receipts).
    func sendRead(to dst: String, ref: String) {
        guard sendAcks else { return }
        sendAck(to: dst, ref: "r:" + ref)
    }

    private func sendAck(to dst: String, ref: String) {
        var ack = Packet(t: "ack", id: UUID().uuidString, src: myID, dst: dst, ttl: Self.startTTL, ts: ms())
        ack.ref = ref
        sendOrCarry(ack) { _ in }                         // (sendOrCarry remembers its id)
    }

    /// A packet for someone else: pass it on, and keep a copy to carry if that person is not reachable now.
    private func passOn(_ p: Packet, from link: String?) {
        guard relay else { return }
        if let dst = p.dst, peers[dst] == nil { hold(p) }
        forward(p, from: link)
    }

    private func forward(_ p: Packet, from link: String?) {
        guard relay, p.ttl > 1 else { return }
        switch p.t {
        case "sos", "sosx", "ack":
            break                                    // alarms and receipts always travel
        case "ann":
            // In a crowd only to 2 hops, and each phone's announcement at most once per 20 s.
            if crowded {
                if Self.startTTL + 1 - p.ttl >= Self.crowdAnnHops { return }
                if let last = annRelayedAt[p.src], now().timeIntervalSince(last) < Self.annRelayGap { return }
                annRelayedAt[p.src] = now()
            }
        default:
            guard spend(p.src) else { NLog.i("mesh", "not passing on \(p.t) \(NLog.s(p.id)): \(NLog.s(p.src)) used its share"); return }
            // Public messages are thinned in a crowd; the sender's own neighbours always pass them on.
            if p.dst == nil, Self.startTTL + 1 - p.ttl > 1, random() >= relayChance() { return }
        }
        var q = p; q.ttl -= 1
        route(q, except: link, completion: nil)
    }

    private func bestLink(for peer: String) -> String? {
        let ls = links.filter { $0.value == peer }.map { $0.key }.sorted()
        return ls.first { $0.hasPrefix("out:") } ?? ls.first
    }

    /// One link per neighbouring phone (never both of its links), skipping the phone a packet came from.
    private func allBestLinks(except exceptPeer: String?) -> [String] {
        Set(links.values).filter { $0 != exceptPeer }.sorted().compactMap { bestLink(for: $0) }
    }

    /// Sends straight to the destination if it is a neighbour. A packet for someone we heard about recently goes only
    /// towards the neighbour their announcement came through; otherwise (and when the app sends it again) it floods.
    private func route(_ p: Packet, except: String?, aimed: Bool = true, completion: ((SendOutcome) -> Void)?) {
        let from = except.flatMap { links[$0] }
        var targets = allBestLinks(except: from)
        if let dst = p.dst {
            if let direct = bestLink(for: dst) { targets = [direct] }
            else if aimed, let info = peers[dst], !info.direct, let via = info.via, via != from,
                    now().timeIntervalSince(info.lastSeen) < Self.aimFreshness, let l = bestLink(for: via) { targets = [l] }
        }
        guard !targets.isEmpty, let data = try? encoder.encode(p) else {
            if p.t != "ann" { NLog.i("mesh", "tx \(p.t) \(NLog.s(p.id)): \(targets.isEmpty ? "nobody in range" : "could not encode")") }
            completion?(targets.isEmpty ? .unreachable : .failed); return
        }
        if p.t != "ann" { NLog.i("mesh", "tx \(p.t) \(NLog.s(p.id)) to \(p.dst == nil ? "all" : NLog.s(p.dst)) ttl=\(p.ttl) over \(targets.count) link(s)") }
        var pending = targets.count; var ok = false
        for l in targets {
            transmit?(l, data) { success in
                if !success { NLog.i("mesh", "tx \(p.t) \(NLog.s(p.id)) failed on \(NLog.l(l))") }
                if success { ok = true }
                pending -= 1
                if pending == 0 { completion?(ok ? .sent : .failed) }
            }
        }
    }

    private func emitPeers() {
        onPeers?(peers.map { id, i in
            let r = i.direct ? (rssi[id] ?? -80) : -70 - 8 * i.hops
            return Peer(id: id, name: i.name, hops: i.hops, rssi: min(-40, max(-95, r)), fingerprint: MeshCrypto.fingerprint(i.pk), via: i.via, avatar: i.avatar,
                        nameConfirmed: i.confirmed ? true : nil)
        }.sorted { $0.id < $1.id })
    }

    private func remember(_ id: String) {
        seen.insert(id); seenOrder.append(id)
        if seenOrder.count > 1500 { seen.remove(seenOrder.removeFirst()) }
    }
    private func ms() -> Int64 { Int64(now().timeIntervalSince1970 * 1000) }
}
