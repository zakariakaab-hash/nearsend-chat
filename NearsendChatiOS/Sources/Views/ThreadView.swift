@preconcurrency import AVFoundation
import LocalAuthentication
import MapKit
import Photos
import PhotosUI
import QuickLook
import UniformTypeIdentifiers
import SwiftUI

struct ThreadView: View {
    @EnvironmentObject var store: ChatStore
    let conversationID: String
    let peer: Peer
    var startReply: Message? = nil        // "Reply privately" from a group: the private chat opens with that message quoted
    @State private var startedReply = false
    @State private var draft = ""
    @State private var showInfo = UserDefaults.standard.bool(forKey: "showInfo")   // `-showInfo YES` launch argument (screenshots)
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.splitDetail) private var splitDetail
    @StateObject private var recorder = VoiceRecorder()
    /// Voice notes go to one contact, like photos (not to groups or the Nearby channel).
    private var canRecord: Bool { !isPublic }   // private chats and groups; the open Nearby channel stays text only
    @State private var showAttach = false
    @State private var afterAttach: (() -> Void)?
    @State private var showCamera = false
    @State private var showPhotoPicker = false
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var bigPhoto: String?
    @State private var noPosition = false
    @State private var locationAsk: PermissionAsk?
    @State private var pickDocument = false
    @State private var previewDoc: URL?
    @State private var docProblem: ChatStore.DocumentProblem?
    @State private var sendLocationWhenAllowed = false   // asked iOS from the attach sheet: send once allowed
    @State private var chooseLive = false                 // Find my friend: how long to share
    @State private var liveMinutesWhenAllowed: Int?       // asked iOS for location first: start sharing once allowed
    @State private var showCompass = Self.compassDemo
    #if DEBUG
    private static let compassDemo = UserDefaults.standard.bool(forKey: "compassDemo")   // screenshots only
    #else
    private static let compassDemo = false
    #endif
    private static var offeredNotifications = false
    @State private var blockTarget: String?
    @State private var profileOf: Peer?
    @State private var report: URL?
    @State private var replyTo: Message?
    @State private var forwarding: Message?
    @State private var privateChat: Peer?            // "Reply privately": the sender's private chat, pushed on top
    @State private var privateQuote: Message?
    @State private var savedToast = UserDefaults.standard.bool(forKey: "savedToast")   // `-savedToast YES` (previews)
    @State private var saveFailed = false
    @State private var deleting: Message?
    @State private var unlocked = false
    @State private var infoFor: Message?
    @Environment(\.scenePhase) private var scenePhase

    private var conversation: Conversation? { store.conversations.first { $0.id == conversationID } }
    private var pinned: Message? { conversation?.pinnedMessage.flatMap { pid in messages.first { $0.id == pid } } }
    private var isPublic: Bool { conversationID == publicChannelID }
    private var messages: [Message] { store.conversations.first { $0.id == conversationID }?.messages ?? [] }
    private var members: [Member]? { store.conversations.first { $0.id == conversationID }?.members }
    private var livePeer: Peer { store.peers.first { $0.id == conversationID } ?? peer }
    private var online: Bool { isPublic || store.peers.contains { $0.id == conversationID } }
    private var encrypted: Bool { store.simulated || !livePeer.fingerprint.isEmpty }

    var body: some View {
        ZStack {
            SkyBackground()
            if conversation?.isLocked == true && !unlocked {
                lockedView
            } else {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    if let pinned { pinnedBar(pinned, proxy: proxy) }
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            SkyPill {
                                Label(isPublic ? "Public · anyone in range can read this"
                                      : members != nil ? "Encrypted separately for each member"
                                      : (encrypted ? "End-to-end encrypted" : "Waiting for encryption keys"),
                                      systemImage: isPublic ? "megaphone.fill" : "lock.fill").font(.caption)
                            }.scaleEffect(0.92).padding(.vertical, 10)
                            if showVerifyBanner { verifyBanner }
                            ForEach(Array(messages.enumerated()), id: \.element.id) { i, m in row(i, m) }
                        }.padding(.horizontal, 16).padding(.top, 8).readableWidth()
                    }
                    .onChange(of: messages.count) { _, _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                if conversation?.isRequest == true { requestBar } else { composer }
            }
            }
        }
        .onAppear { if conversation?.isLocked == true && !unlocked { authenticate() } }
        .onChange(of: unlocked) { _, _ in readIfVisible() }
        .onChange(of: scenePhase) { _, _ in readIfVisible() }
        .onAppear { store.activeConversation = conversationID; readIfVisible() }
        .onAppear {
            guard let startReply, !startedReply else { return }
            startedReply = true; replyTo = startReply; focused = true
        }
        .modifier(PhotoActions(privateChat: $privateChat, privateQuote: privateQuote, savedToast: savedToast, saveFailed: $saveFailed))
        .modifier(LiveActions(peerID: conversationID, name: livePeer.name, chooseLive: $chooseLive, showCompass: $showCompass,
                              start: { startLive($0) }))
        .onDisappear { if store.activeConversation == conversationID { store.activeConversation = nil } }
        .onChange(of: messages.count) { _, _ in readIfVisible() }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)   // otherwise the bar is clear until you scroll and Back/info vanish into the blue sky
        .toolbar(splitDetail ? .automatic : .hidden, for: .tabBar)   // full height on iPhone, like Android; beside the list on iPad
        .toolbar {
            // WhatsApp-style header: picture, then name and status; tapping it opens contact or group info.
            ToolbarItem(placement: .principal) {
                Button { if !isPublic { showInfo = true } } label: {
                    HStack(spacing: 10) {
                        Avatar(name: isPublic ? "#" : livePeer.name, size: 36, avatar: livePeer.shownAvatar)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            if isPublic { Text("Nearby channel").font(.headline).foregroundStyle(Theme.ink) }
                            else { Text(verbatim: livePeer.name).font(.headline).foregroundStyle(Theme.ink) }
                            subtitle.font(.caption2).foregroundStyle(online || members != nil ? Theme.secure : Theme.inkSecondary)
                        }
                        .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isPublic)
            }
            if !isPublic {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showInfo = true } label: { Image(systemName: "info.circle") }
                        .accessibilityLabel(Text(LocalizedStringKey(members != nil ? "Group info" : "Contact info")))
                }
            }
        }
        // Attach: a bottom sheet with what can go over Bluetooth, each with a line on how it travels.
        .sheet(isPresented: $showAttach, onDismiss: {
            // iPad drops a presentation started while the sheet is still closing: start the next one a moment later.
            let next = afterAttach; afterAttach = nil
            if let next { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { next() } }
        }) {
            AttachSheet(name: isPublic ? localized("Nearby channel") : livePeer.name, allowsMedia: !isPublic, isGroup: members != nil,
                        hasCamera: UIImagePickerController.isSourceTypeAvailable(.camera)) { choice in
                switch choice {
                case .photo: afterAttach = { showPhotoPicker = true }
                case .document: afterAttach = { pickDocument = true }
                case .camera: afterAttach = { if let a = Permissions.camera(then: { showCamera = true }) { locationAsk = a } }
                case .location:
                    if store.locationStatus == .notDetermined { afterAttach = { sendLocationWhenAllowed = true; store.requestLocation() } }
                    else if let a = Permissions.locationCard(store.locationStatus) { afterAttach = { locationAsk = a } }
                    else { store.sendLocation(in: conversationID) { ok in if !ok { noPosition = true } } }
                case .live: afterAttach = { chooseLive = true }
                }
                showAttach = false
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickedPhoto, matching: .images)
        .fileImporter(isPresented: $pickDocument, allowedContentTypes: [.item]) { r in
            if case .success(let url) = r { docProblem = store.sendDocument(url, in: conversationID) }
        }
        .quickLookPreview($previewDoc)
        .alert(docProblem == .tooBig ? "File too big for Bluetooth" : "Couldn't read this file",
               isPresented: Binding(get: { docProblem != nil }, set: { if !$0 { docProblem = nil } })) {
            Button("Close", role: .cancel) {}
        } message: {
            if docProblem == .tooBig { Text("Files up to 60 KB fit, like a ticket or a short PDF.") }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { img in
                showCamera = false
                if let img, let data = img.jpegData(compressionQuality: 0.9) { store.sendPhoto(data, in: conversationID) }
            }.ignoresSafeArea()
        }
        // The first time, iOS asks; once allowed, the pin goes out without tapping Location again.
        .onChange(of: store.locationStatus) { _, s in
            if let m = liveMinutesWhenAllowed, s != .notDetermined {
                liveMinutesWhenAllowed = nil
                if store.hasLocationPermission { store.startSharing(with: conversationID, minutes: m) }
            }
            guard sendLocationWhenAllowed, s != .notDetermined else { return }
            sendLocationWhenAllowed = false
            if store.hasLocationPermission { store.sendLocation(in: conversationID) { ok in if !ok { noPosition = true } } }
        }
        .onChange(of: pickedPhoto) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { store.sendPhoto(data, in: conversationID) } else { store.photoError = true }
                pickedPhoto = nil
            }
        }
        .blockConfirmation(for: $blockTarget, store: store)
        .sheet(item: $profileOf) { PeerInfoSheet(peer: $0).environmentObject(store) }
        .bottomConfirm(isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                       title: "Delete message?", message: "Only on this phone. The other person keeps their copy.",
                       action: "Delete for me") { if let m = deleting { store.deleteMessage(m.id, in: conversationID) } }
        .sheet(item: $infoFor) { m in
            MessageInfoSheet(message: m, chatName: members != nil ? livePeer.name : nil)
                .presentationBackground(Color(uiColor: .systemGroupedBackground))   // solid: the chat behind must not show through
        }
        .sheet(item: $forwarding) { m in
            ForwardSheet(text: Reply.split(m.text)?.body ?? m.text, photo: m.photo, from: conversationID).environmentObject(store)
        }
        .opensMail($report)
        .alert("Couldn't use this picture", isPresented: $store.photoError) { Button("Close", role: .cancel) {} }
        .alert("No position yet. Try again outdoors.", isPresented: $noPosition) { Button("Close", role: .cancel) {} }
        // One dialog slot for this chat: location or camera turned off (or blocked), with the way to Settings.
        .permissionDialog(item: $locationAsk, onPrimary: { a in if a != .restricted { SystemSettings.open() } })
        // Notifications are offered after the person's first sent message, not on first launch.
        .onChange(of: messages.last?.id) { _, _ in
            guard messages.last?.mine == true else { return }
            Task {
                let status = await Permissions.notifications()
                guard NotificationOffer.shouldOffer(status: status, hasSentMessage: true, offeredThisLaunch: Self.offeredNotifications)
                else { return }
                Self.offeredNotifications = true
                try? await Task.sleep(for: .milliseconds(800))
                Notifier.requestPermission()
            }
        }
        .fullScreenCover(isPresented: Binding(get: { bigPhoto != nil }, set: { if !$0 { bigPhoto = nil } })) {
            ZStack {
                Color.black.ignoresSafeArea()
                if let id = bigPhoto, let img = store.loadPhoto(id) { Image(uiImage: img).resizable().scaledToFit() }
            }.onTapGesture { bigPhoto = nil }
        }
        .sheet(isPresented: $showInfo) {
            if let members {
                GroupInfoSheet(name: livePeer.name, members: members) {
                    showInfo = false; store.leaveGroup(conversationID); dismiss()
                }.environmentObject(store)
            } else {
                PeerInfoSheet(peer: livePeer) { showInfo = false; store.deleteConversation(conversationID); dismiss() }.environmentObject(store)
            }
        }
    }

    @ViewBuilder private var subtitle: some View {
        if isPublic { Text("Public channel") }
        else if let members { Text("\(members.count) members") }
        else if !online && store.canCarryTo(conversationID) { Text("Away · phones nearby carry your messages to them (up to 24 h)") }
        else if !online { Text("Out of range · will send when nearby") }
        else if livePeer.hops == 1 { Text("Direct link") }
        else { Text("\(livePeer.hops) hops") }
    }

    private var composer: some View {
        VStack(spacing: 6) {
        LiveBars(peerID: conversationID, name: livePeer.name, showCompass: $showCompass)
        if let r = replyTo {
            HStack(spacing: 10) {
                Rectangle().fill(Theme.actionBlue).frame(width: 3).clipShape(Capsule())
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: replyName(r)).font(.caption.weight(.semibold)).foregroundStyle(Theme.actionBlue)
                    Text(verbatim: r.mediaLabel ?? (Reply.split(r.text)?.body ?? r.text))
                        .font(.caption).foregroundStyle(Theme.inkSecondary).lineLimit(1)
                }
                Spacer()
                Button { replyTo = nil } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.inkSecondary).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }.accessibilityLabel("Cancel reply")
            }
            .fixedSize(horizontal: false, vertical: true)   // the blue line must not stretch the bar in a short chat
            .padding(.horizontal, 14).padding(.vertical, 8).glass(radius: Theme.rField)
            .padding(.horizontal, 12).padding(.top, 8)
        }
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message", text: $draft, axis: .vertical)
                .lineLimit(1...5).focused($focused).foregroundStyle(Theme.ink)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .glass(radius: Theme.rField)
                // #nearby fits 180 bytes; a private or group message 2,000 characters (sent as pieces). Count down near
                // the end so nothing is cut off by surprise.
                .overlay(alignment: .bottomTrailing) {
                    let left = isPublic ? MeshRouter.maxTextBytes - draft.utf8.count : MeshRouter.maxLongChars - draft.count
                    if left <= (isPublic ? 30 : 100) {
                        Text(verbatim: "\(left)").font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(left < 0 ? Color.red : Theme.inkSecondary).padding(.trailing, 12).padding(.bottom, 6)
                            .accessibilityLabel(Text("\(max(left, 0)) characters left"))
                    }
                }
            if !isPublic {
                Button { showAttach = true } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.link)
                        .frame(width: 46, height: 46).glass(radius: 23)
                }.accessibilityLabel("Attach")
            }
            if canRecord && draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VoiceRecordButton(recorder: recorder) { data in store.sendVoice(data, in: conversationID) }
            } else {
            Button {
                let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !t.isEmpty else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                let out = replyTo.map { Reply.compose(quoting: $0, from: replyName($0), text: t) } ?? t
                store.send(out, in: conversationID); draft = ""; replyTo = nil
            } label: {
                Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(Theme.actionBlue, in: RoundedRectangle(cornerRadius: Theme.rButton, style: .continuous))
            }
            .accessibilityLabel("Send")
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .overlay { if recorder.isRecording { RecordingBar(recorder: recorder).padding(.trailing, 64) } }
        .padding(.horizontal, 12).padding(.vertical, 8)
        }
        .readableWidth()
        .background(.ultraThinMaterial)
    }

    /// One message, with a day separator above it when it starts a new day.
    @ViewBuilder private func row(_ i: Int, _ m: Message) -> some View {
        if i == 0 || !Calendar.current.isDate(messages[i - 1].date, inSameDayAs: m.date) { DaySeparator(date: m.date) }
        bubble(m, isLastMine: m.mine && m.id == lastMineID).id(m.id)
    }

    private var lastMineID: String? { messages.last(where: { $0.mine })?.id }

    /// A stranger wrote first ("Messages from strangers: Ask me"): accept to reply, or block. No read receipt until accepted.
    private var requestBar: some View {
        VStack(spacing: 10) {
            Text("Message request").font(.headline).foregroundStyle(Theme.ink)
            Text("\(livePeer.name) isn't in your chats yet. They don't know you've seen this.")
                .font(.footnote).foregroundStyle(Theme.inkSecondary).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button(role: .destructive) {
                    // A group from a stranger is left (its messages are ignored); a person is blocked.
                    if !conversationID.hasPrefix("g:") { store.toggleBlocked(conversationID) }
                    store.deleteConversation(conversationID)
                    dismiss()
                } label: {
                    Text(conversationID.hasPrefix("g:") ? "Leave" : "Block").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(.red).background(Color.red.opacity(0.12), in: Capsule())
                }
                Button { store.acceptRequest(conversationID) } label: {
                    Text("Accept").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(.white).background(Theme.actionBlue, in: Capsule())
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity).glass(radius: 24).padding(.horizontal, 12).padding(.bottom, 8)
    }

    /// Private chats with someone not yet verified: a gentle nudge to compare fingerprints, hidden once they are verified.
    @State private var verifyDismissed = false
    private var showVerifyBanner: Bool {
        !isPublic && members == nil && encrypted && !livePeer.verified && !verifyDismissed && !(conversation?.isLocked == true && !unlocked)
    }
    private var verifyBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.shield").font(.title3).foregroundStyle(Theme.link).accessibilityHidden(true)
            Text("Not verified. Compare fingerprints in person to be sure this is really them.")
                .font(.footnote).foregroundStyle(Theme.ink).frame(maxWidth: .infinity, alignment: .leading)
            Button("Verify") { showInfo = true }.font(.footnote.weight(.semibold)).foregroundStyle(Theme.link)
            Button { verifyDismissed = true } label: {
                Image(systemName: "xmark").font(.caption.weight(.semibold)).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
                .foregroundStyle(Theme.inkSecondary).accessibilityLabel(Text("Close"))
        }
        .padding(12).glass(radius: 16).padding(.bottom, 6)
    }

    private func bubble(_ m: Message, isLastMine: Bool = false) -> Bubble {
        let group = isPublic || members != nil
        // Report and Block are on the person's profile: (i) in a private chat; tap the sender's name or picture in a group.
        let openSender: (() -> Void)? = (!m.mine && group && m.senderID != nil) ? {
            let sid = m.senderID ?? ""
            profileOf = store.peers.first { $0.id == sid } ?? Peer(id: sid, name: m.sender ?? "?", hops: m.hops, rssi: -80)
        } : nil
        let plainPhoto = m.photo != nil && !m.isVoice && !m.isDocument
        let forwardAction: (() -> Void)? = (m.photo == nil || plainPhoto) ? { forwarding = m } : nil
        // Groups and the Nearby channel: answer one person in your private chat with them, their message quoted.
        let replyPrivately: (() -> Void)? = (group && !m.mine && m.senderID != nil && !store.blocked.contains(m.senderID ?? "")) ? {
            let sid = m.senderID ?? ""
            let p = store.peers.first { $0.id == sid } ?? store.conversations.first { $0.id == sid }?.peer
                ?? Peer(id: sid, name: m.sender ?? "?", hops: m.hops, rssi: -80)
            store.ensureConversation(p)
            privateQuote = m; privateChat = p
        } : nil
        let isPinnedNow = conversation?.pinnedMessage == m.id
        // Group chats read like Messages: the name on the first bubble of a run from one person, their picture beside the last.
        var first = true, last = true
        if group, !m.mine, let i = messages.firstIndex(where: { $0.id == m.id }) {
            first = i == 0 || messages[i - 1].mine || messages[i - 1].senderID != m.senderID
            last = i == messages.count - 1 || messages[i + 1].mine || messages[i + 1].senderID != m.senderID
        }
        let sid = m.senderID ?? m.sender ?? ""
        let pic = store.peers.first { $0.id == sid }?.shownAvatar ?? Avatars.fallback(for: sid)
        return Bubble(message: m, hideOffensive: !m.mine && store.hides(m.text), senderCheck: isPublic && !m.mine ? store.senderCheck(m.senderID, signed: m.signed == true) : nil, showSender: group && first, avatarColumn: group, showAvatar: last, senderAvatar: pic,
                      showStatusText: isLastMine, photoBytes: m.mine ? m.photo.flatMap { store.photoSize($0) } : nil,
                      progress: store.photoProgress[m.id],
                      loadPhoto: { store.loadPhoto($0) }, onOpenPhoto: { bigPhoto = $0 }, onOpenDocument: { previewDoc = store.documentURL($0) },
                      onRetry: { store.retry(m.id, in: conversationID) },
                      onOpenSender: openSender,
                      onReply: { replyTo = m; focused = true }, onReplyPrivately: replyPrivately, onForward: forwardAction,
                      onSave: plainPhoto ? { savePhoto(m.photo ?? "") } : nil,
                      onPin: { store.pinMessage(isPinnedNow ? nil : m.id, in: conversationID) }, isPinned: isPinnedNow,
                      onDelete: { deleting = m }, onInfo: m.mine ? { infoFor = m } : nil)
    }


    /// Only an open, unlocked chat on screen counts as read (not a locked chat, not the phone in a pocket).
    private func readIfVisible() {
        guard scenePhase == .active, conversation?.isLocked != true || unlocked else { return }
        store.markRead(conversationID)
    }

    private func replyName(_ m: Message) -> String { m.mine ? store.nickname : (m.sender ?? livePeer.name) }

    /// Find my friend: share for the chosen time, asking iOS for location first if needed.
    private func startLive(_ minutes: Int) {
        if store.hasLocationPermission { store.startSharing(with: conversationID, minutes: minutes) }
        else if store.locationStatus == .notDetermined { liveMinutesWhenAllowed = minutes; store.requestLocation() }
        else if let a = Permissions.locationCard(store.locationStatus) { locationAsk = a }
    }

    /// Save: adds the picture to Photos (iOS asks once for "add only" access; nothing in the library is read).
    private func savePhoto(_ pid: String) {
        guard let img = store.loadPhoto(pid) else { return }
        Task {
            guard await PhotoSaver.save(img) else { saveFailed = true; return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            UIAccessibility.post(notification: .announcement, argument: String(localized: "Saved to Photos"))
            withAnimation { savedToast = true }
            try? await Task.sleep(for: .seconds(2))
            withAnimation { savedToast = false }
        }
    }

    private func pinnedBar(_ m: Message, proxy: ScrollViewProxy) -> some View {
        Button { withAnimation { proxy.scrollTo(m.id, anchor: .center) } } label: {
            HStack(spacing: 10) {
                Image(systemName: "pin.fill").foregroundStyle(Theme.actionBlue)
                Text(verbatim: m.mediaLabel ?? (Reply.split(m.text)?.body ?? m.text))
                    .font(.subheadline).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer()
                Button { store.pinMessage(nil, in: conversationID) } label: {
                    Image(systemName: "xmark").foregroundStyle(Theme.inkSecondary).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                    .accessibilityLabel("Unpin")
            }.padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity).background(.ultraThinMaterial)
        }.buttonStyle(.plain).accessibilityLabel("Pinned message")
    }

    private var lockedView: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(.white)
            Text("Locked chat").font(Theme.display(28)).dynamicTypeSize(...DynamicTypeSize.accessibility1).foregroundStyle(.white).textCase(.uppercase)
            PrimaryButton(title: "Unlock") { authenticate() }.frame(maxWidth: 260)
        }
    }

    /// Face ID, Touch ID or the phone's passcode. Without any of these set up the chat simply opens.
    private func authenticate() {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else { unlocked = true; return }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: localized("Unlock this chat")) { ok, _ in
            Task { @MainActor in if ok { unlocked = true } }
        }
    }
}

/// Pick a chat to forward a message to. The text is sent as a new message from you.
struct ForwardSheet: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    let text: String
    var photo: String? = nil      // a picture: forwarded to private chats and groups (the Nearby channel is text only)
    let from: String
    var body: some View {
        NavigationStack {
            List(store.conversations.filter { $0.id != from && ($0.id != publicChannelID || (photo == nil && store.showChannel)) }) { c in
                Button {
                    if let photo { store.forwardPhoto(photo, in: c.id) } else { store.send(text, in: c.id) }
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Avatar(name: c.id == publicChannelID ? "#" : c.peer.name, size: 36, avatar: c.peer.shownAvatar).accessibilityHidden(true)
                        if c.id == publicChannelID { Text("Nearby channel") } else { Text(verbatim: c.peer.name) }
                    }
                }.foregroundStyle(Theme.ink)
            }
            .navigationTitle("Forward to")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

struct Bubble: View {
    let message: Message
    var hideOffensive = false              // someone else's text with offensive words: hidden until tapped
    var senderCheck: SenderCheck? = nil    // public channel: signed by a verified contact (check) or not confirmed
    @State private var revealed = false
    var showSender = false
    var avatarColumn = false               // groups and the Nearby channel: a column for the sender's picture
    var showAvatar = false                 // the picture itself, on the last bubble of a run
    var senderAvatar: String? = nil
    var showStatusText = false             // our latest message: say in words where it is, not only ticks
    var photoBytes: Int? = nil             // our photos: how small it was made for Bluetooth
    var progress: Double? = nil
    var loadPhoto: (String) -> UIImage? = { _ in nil }
    var onOpenPhoto: (String) -> Void = { _ in }
    var onOpenDocument: (String) -> Void = { _ in }
    var onRetry: () -> Void = {}
    var onOpenSender: (() -> Void)? = nil  // groups and the Nearby channel: the sender's name or picture opens their profile
    var onReply: (() -> Void)? = nil
    var onReplyPrivately: (() -> Void)? = nil  // groups and the Nearby channel: answer the sender in your private chat
    var onForward: (() -> Void)? = nil
    var onSave: (() -> Void)? = nil            // pictures: save to Photos
    var onPin: (() -> Void)? = nil
    var isPinned = false
    var onDelete: (() -> Void)? = nil
    var onInfo: (() -> Void)? = nil        // our own messages: delivery details

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if message.mine { Spacer(minLength: 60) }
            if avatarColumn && !message.mine {
                Group {
                    if showAvatar { Avatar(name: message.sender ?? "?", size: 28, avatar: senderAvatar).onTapGesture { onOpenSender?() } }
                    else { Color.clear }
                }
                .frame(width: 28, height: 28).padding(.bottom, 18).accessibilityHidden(true)
            }
            VStack(alignment: message.mine ? .trailing : .leading, spacing: 3) {
                if showSender, !message.mine, let s = message.sender {
                    HStack(spacing: 3) {
                        Text(verbatim: s).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                        if senderCheck == .verified {
                            Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(.white).accessibilityLabel(Text("Verified sender"))
                        }
                    }.padding(.leading, 6)
                        .onTapGesture { onOpenSender?() }.accessibilityAddTraits(onOpenSender == nil ? [] : .isButton)
                }
                if let pid = message.photo, message.isDocument {
                    DocumentBubble(name: message.file ?? "", mine: message.mine, progress: progress).onTapGesture { onOpenDocument(pid) }
                } else if let pid = message.photo, message.isVoice {
                    VoiceBubble(id: pid, mine: message.mine, progress: progress)
                } else if let pid = message.photo {
                    PhotoBubble(image: loadPhoto(pid), progress: progress).onTapGesture { onOpenPhoto(pid) }
                } else if let loc = SharedLocation.parse(message.text) {
                    LocationBubble(lat: loc.lat, lon: loc.lon, mine: message.mine)
                } else {
                    Group { if hideOffensive && !revealed { hiddenContent } else { textContent } }
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .foregroundStyle(message.mine ? Color.white : Theme.ink)
                        .modifier(BubbleBackground(mine: message.mine))
                }
                HStack(spacing: 4) {
                    if let photoBytes { Text(verbatim: ByteCountFormatter.string(fromByteCount: Int64(photoBytes), countStyle: .file) + " ·") }
                    Text(message.date, style: .time)
                    if !message.mine && message.hops > 1 { Text("· \(message.hops) hops") }
                    if message.mine { ticks.accessibilityElement().accessibilityLabel(LocalizedStringKey(stateName)) }
                    if message.state == .failed { Text("Tap to retry") }
                    else if showStatusText { Text(LocalizedStringKey(statusText)) }
                }.font(.caption2).foregroundStyle(.white.opacity(0.85)).shadow(color: .black.opacity(0.25), radius: 2)
            }
            if !message.mine { Spacer(minLength: 60) }
        }
        .onTapGesture { if message.state == .failed { onRetry() } }
        .contextMenu {
            if let onReply { Button { onReply() } label: { Label("Reply", systemImage: "arrowshape.turn.up.left") } }
            if let onReplyPrivately { Button { onReplyPrivately() } label: { Label("Reply privately", systemImage: "arrowshape.turn.up.left.circle") } }
            if let onForward { Button { onForward() } label: { Label("Forward", systemImage: "arrowshape.turn.up.right") } }
            if message.photo == nil {
                Button { UIPasteboard.general.string = Reply.split(message.text)?.body ?? message.text } label: { Label("Copy", systemImage: "doc.on.doc") }
            } else if let onSave, let pid = message.photo {
                Button { if let img = loadPhoto(pid) { UIPasteboard.general.image = img } } label: { Label("Copy", systemImage: "doc.on.doc") }
                Button { onSave() } label: { Label("Save", systemImage: "square.and.arrow.down") }
            }
            if let onPin { Button { onPin() } label: { Label(isPinned ? "Unpin" : "Pin", systemImage: isPinned ? "pin.slash" : "pin") } }
            if message.mine, let onInfo { Button { onInfo() } label: { Label("Info", systemImage: "info.circle") } }
            if let onDelete { Button(role: .destructive) { onDelete() } label: { Label("Delete", systemImage: "trash") } }
        }
    }
    /// Plain text, or a quoted line above the reply when the text starts with "↪ name: …".
    @ViewBuilder private var textContent: some View {
        if let r = Reply.split(message.text) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Rectangle().fill(message.mine ? Color.white.opacity(0.8) : Theme.actionBlue).frame(width: 3)
                    Text(verbatim: r.quote).font(.caption).lineLimit(2).opacity(0.85)
                }
                .padding(6).background((message.mine ? Color.white : Theme.actionBlue).opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(verbatim: r.body)
            }
        } else {
            Text(verbatim: message.text)
        }
    }
    /// Offensive text from someone else: a tap shows it (the content filter, App Store guideline 1.2).
    private var hiddenContent: some View {
        Button { revealed = true } label: {
            Label("Hidden: may be offensive. Tap to show.", systemImage: "eye.slash").font(.subheadline)
        }.buttonStyle(.plain)
    }

    private var icon: String {
        switch message.state {
        case .sending: "clock"
        case .sent: "checkmark"
        case .relayed: "arrow.triangle.branch"
        case .delivered, .read: "checkmark"
        case .failed: "exclamationmark.triangle.fill"
        }
    }
    /// Nearsend's own status mark: a ring that closes as the message gets closer (sent, carried, delivered, read).
    @ViewBuilder private var ticks: some View {
        if message.state == .failed { Image(systemName: icon) }
        else { StatusRing(state: message.state) }
    }
    private var statusText: String {
        switch message.state {
        case .sending: "Waiting for a phone nearby"
        case .sent: "Sent"
        case .relayed: "Carried by a phone nearby"
        case .delivered: "Delivered"
        case .read: "Read"
        case .failed: ""
        }
    }
    private var stateName: String {
        switch message.state {
        case .sending: "Sending"
        case .sent: "Sent"
        case .relayed: "Relayed"
        case .delivered: "Delivered"
        case .read: "Read"
        case .failed: "Failed"
        }
    }
}

struct BubbleBackground: ViewModifier {
    let mine: Bool
    func body(content: Content) -> some View {
        if mine {
            content.background(Theme.actionBlue, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        } else {
            content.glass(radius: 20)
        }
    }
}

/// Fingerprint comparison: two people read their digits to each other in person to rule out an impostor.
struct PeerInfoSheet: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    let peer: Peer
    var onDelete: (() -> Void)? = nil
    @State private var blockTarget: String?
    @State private var report: URL?
    @State private var confirmDelete = false

    var body: some View {
        ZStack {
            SkyBackground()
            ScrollView {
            VStack(spacing: 16) {
                Avatar(name: peer.name, size: 80, avatar: peer.shownAvatar).padding(.top, 24).accessibilityHidden(true)
                Text(verbatim: peer.name).font(.title2.weight(.semibold)).foregroundStyle(.white)
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Their fingerprint", systemImage: "key.fill").font(.subheadline.weight(.semibold))
                        Text(verbatim: peer.fingerprint.isEmpty ? "—" : peer.fingerprint)
                            .font(.system(.title3, design: .monospaced)).foregroundStyle(Theme.link)
                        Text("Ask them to read the digits on their You tab. If they match, nobody is impersonating them.")
                            .font(.footnote).foregroundStyle(Theme.inkSecondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                // Marking as verified is the main step; taking it back is a quiet secondary button.
                if peer.verified {
                    Button { store.toggleVerified(peer); dismiss() } label: {
                        Text("Remove verification").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.link)
                            .frame(maxWidth: .infinity).padding(.vertical, 14).glass(radius: Theme.rButton)
                    }
                } else {
                    PrimaryButton(title: "Mark as verified") { store.toggleVerified(peer); dismiss() }
                }
                let isBlocked = store.blocked.contains(peer.id)
                if isBlocked { StatusPill(text: "Blocked · their messages are ignored", color: .red) }
                Button { if isBlocked { store.toggleBlocked(peer.id) } else { blockTarget = peer.id } } label: {
                    Text(LocalizedStringKey(isBlocked ? "Unblock" : "Block")).font(.subheadline.weight(.semibold))
                        .foregroundStyle(isBlocked ? Theme.link : .red).frame(maxWidth: .infinity).padding(.vertical, 14).glass(radius: Theme.rButton)
                }
                Button { report = Support.reportURL(name: peer.name, id: peer.id, text: nil) } label: {
                    Label("Report", systemImage: "flag.fill").font(.subheadline.weight(.semibold))
                        .foregroundStyle(.red).frame(maxWidth: .infinity).padding(.vertical, 14).glass(radius: Theme.rButton)
                }
                if onDelete != nil {
                    Button { confirmDelete = true } label: {
                        Label("Delete chat", systemImage: "trash").font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red).frame(maxWidth: .infinity).padding(.vertical, 14).glass(radius: Theme.rButton)
                    }
                }
                Button("Close") { dismiss() }.foregroundStyle(.white).padding(.bottom, 16)
            }.padding(.horizontal, 20).readableWidth(560)
            }
        }
        .bottomConfirm(isPresented: $confirmDelete, title: "Delete chat",
                       message: "Only on this phone. The other person keeps their copy.", action: "Delete chat") { onDelete?() }
        .blockConfirmation(for: $blockTarget, store: store)
        .opensMail($report)
        .presentationDetents([.medium, .large])
    }
}

/// "Info" on one of our messages, like WhatsApp's: when it was sent and whether and when it was delivered.
/// There are no read receipts yet: the mesh protocol only confirms delivery to the other phone.
struct MessageInfoSheet: View {
    let message: Message
    var chatName: String? = nil
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(verbatim: message.mediaLabel ?? (Reply.split(message.text)?.body ?? message.text))
                        .lineLimit(6)
                }
                Section {
                    row("Sent", .sent, message.state == .sending ? nil : message.date, done: message.state != .sending && message.state != .failed)
                    if message.state == .relayed {
                        Label { Text("Carried by a phone nearby") } icon: { StatusRing(state: .relayed, tint: Theme.ink, size: 17) }
                            .foregroundStyle(Theme.ink)
                    }
                    row("Delivered", .delivered, message.deliveredAt, done: message.state == .delivered || message.state == .read)
                    if chatName == nil { row("Read", .read, message.readAt, done: message.state == .read) }
                    if message.state == .failed {
                        Label("Not sent. Tap the message to try again.", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                } footer: {
                    // Sent is local (it left this phone), Delivered is confirmed by the other phone: never mixed up.
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Sent means it left your phone over Bluetooth. Delivered means their phone confirmed it.")
                        Text(chatName != nil ? "Delivered means every member's phone received it." : "Read appears when they open the chat, if both of you have Delivery receipts on.")
                    }
                }
            }
            .navigationTitle("Message info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }

    private func row(_ title: LocalizedStringKey, _ state: DeliveryState, _ date: Date?, done: Bool) -> some View {
        HStack {
            Label { Text(title) } icon: {
                StatusRing(state: state, tint: done ? Theme.secure : Theme.inkSecondary,
                           readFill: done ? Theme.secure : Theme.inkSecondary.opacity(0.5), readDot: .white, size: 17)
            }.foregroundStyle(done ? Theme.secure : Theme.inkSecondary)
            Spacer()
            if let date, done { Text(date, format: .dateTime.day().month().hour().minute()).foregroundStyle(Theme.inkSecondary) }
            else if !done { Text("Waiting").foregroundStyle(Theme.inkSecondary) }
        }
    }
}

/// A shared position: a small map (skipped in Battery saver) and a button that opens Apple Maps at that spot.
private struct LocationBubble: View {
    let lat: Double, lon: Double, mine: Bool
    @ObservedObject private var power = PowerMode.shared
    @Environment(\.openURL) private var openURL
    private var coordinate: CLLocationCoordinate2D { .init(latitude: lat, longitude: lon) }
    var body: some View {
        Button { open() } label: {
            VStack(alignment: .leading, spacing: 0) {
                if !power.saver {
                    Map(initialPosition: .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 600, longitudinalMeters: 600)),
                        interactionModes: []) {
                        Marker("", coordinate: coordinate).tint(Theme.actionBlue)
                    }
                    .frame(width: 240, height: 130)
                    .allowsHitTesting(false)
                }
                HStack(spacing: 8) {
                    Image(systemName: "mappin.circle.fill").font(.title3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Location").font(.subheadline.weight(.semibold))
                        Text("Open in Maps").font(.caption).opacity(0.8)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).opacity(0.6)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .frame(width: 240, alignment: .leading)
            }
            .foregroundStyle(mine ? Color.white : Theme.ink)
            .modifier(BubbleBackground(mine: mine))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Location"))
        .accessibilityHint(Text("Open in Maps"))
    }
    private func open() {
        let s = String(format: "https://maps.apple.com/?ll=%.5f,%.5f&q=%.5f,%.5f", locale: Locale(identifier: "en_US_POSIX"), lat, lon, lat, lon)
        if let url = URL(string: s) { openURL(url) }
    }
}

/// "Today", "Yesterday" or the date, between messages from different days.
private struct DaySeparator: View {
    let date: Date
    var body: some View {
        Group {
            if Calendar.current.isDateInToday(date) { Text("Today") }
            else if Calendar.current.isDateInYesterday(date) { Text("Yesterday") }
            else { Text(date, format: .dateTime.weekday(.wide).day().month(.wide)) }
        }
        .font(.caption.weight(.semibold)).foregroundStyle(.white)
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background(Theme.skyPill, in: Capsule())
        .padding(.vertical, 6)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The system camera, for "Camera" in the + menu. Calls back with the photo, or nil when cancelled.
private struct CameraPicker: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}

extension Message {
    /// What lists, replies and notifications show for a photo or voice note.
    var mediaLabel: String? {
        guard photo != nil else { return nil }
        if let file { return "\u{1F4C4} " + file }
        return isVoice ? "\u{1F3A4} " + localized("Voice message") : "\u{1F4F7} " + localized("Photo")
    }
}

// MARK: voice notes

/// Records a short voice note as small AAC (mono, 16 kHz, 12 kbit/s): about 1.5 KB a second, so 12 seconds fit Bluetooth like a photo.
@MainActor final class VoiceRecorder: NSObject, ObservableObject, AVAudioRecorderDelegate {
    @Published private(set) var isRecording = false
    @Published private(set) var elapsed: TimeInterval = 0
    @Published var denied = false
    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var onFinish: ((Data) -> Void)?
    private var held = false          // the finger is still on the button (permission can arrive after it let go)
    private var url: URL { FileManager.default.temporaryDirectory.appendingPathComponent("voice-note.m4a") }

    func start(onFinish: @escaping (Data) -> Void) {
        guard !isRecording, !held else { return }
        held = true
        AVAudioApplication.requestRecordPermission { ok in
            Task { @MainActor in
                guard ok else { self.held = false; self.denied = true; return }
                guard self.held else { return }          // a quick tap: let go before recording could start
                self.begin(onFinish)
            }
        }
    }
    private func begin(_ onFinish: @escaping (Data) -> Void) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try? session.setActive(true)
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000,
                                       AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 12_000]
        guard let r = try? AVAudioRecorder(url: url, settings: settings) else { NLog.i("voice", "recorder could not be created"); return }
        r.delegate = self
        guard r.record(forDuration: VoiceNote.maxSeconds) else { NLog.i("voice", "recording did not start"); return }
        NLog.i("voice", "recording")
        recorder = r; self.onFinish = onFinish; elapsed = 0; isRecording = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.elapsed = self?.recorder?.currentTime ?? 0 }
        }
    }
    /// Stops; sends unless `cancel` or shorter than a second.
    func stop(cancel: Bool = false) {
        held = false
        guard let r = recorder else { return }
        let long = r.currentTime >= 1
        if cancel || !long { onFinish = nil }
        r.stop()          // the delegate hands over the file
    }
    nonisolated func audioRecorderDidFinishRecording(_ r: AVAudioRecorder, successfully ok: Bool) {
        Task { @MainActor in
            self.timer?.invalidate(); self.timer = nil; self.isRecording = false; self.recorder = nil
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            let data = ok ? VoiceRecorder.shrink(self.url) : nil
            NLog.i("voice", "finished ok=\(ok) bytes=\(data?.count ?? -1) send=\(self.onFinish != nil)")
            if let done = self.onFinish, let data { done(data) }
            self.onFinish = nil
            try? FileManager.default.removeItem(at: self.url)
        }
    }
}

extension VoiceRecorder {
    /// Re-encodes a recording as AAC, mono, 16 kHz, 12 kbit/s (about 1.5 KB a second, the smallest this encoder makes),
    /// whatever format the microphone gave.
    /// nil when it cannot be read or is still too big for Bluetooth.
    nonisolated static func shrink(_ src: URL) -> Data? {
        let out = FileManager.default.temporaryDirectory.appendingPathComponent("voice-small.m4a")
        try? FileManager.default.removeItem(at: out)
        defer { try? FileManager.default.removeItem(at: out) }
        let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16_000.0,
                                       AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 12_000]
        guard let input = try? AVAudioFile(forReading: src) else { return nil }
        do {
            let output = try AVAudioFile(forWriting: out, settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
            guard let conv = AVAudioConverter(from: input.processingFormat, to: output.processingFormat) else { return nil }
            let inBuf = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 4096)!
            let ratio = output.processingFormat.sampleRate / input.processingFormat.sampleRate
            var done = false
            while !done {
                let outBuf = AVAudioPCMBuffer(pcmFormat: output.processingFormat, frameCapacity: AVAudioFrameCount(4096 * ratio) + 64)!
                var err: NSError?
                let status = conv.convert(to: outBuf, error: &err) { _, st in
                    do { try input.read(into: inBuf) } catch { st.pointee = .endOfStream; return nil }
                    if inBuf.frameLength == 0 { st.pointee = .endOfStream; return nil }
                    st.pointee = .haveData; return inBuf
                }
                if outBuf.frameLength > 0 { try output.write(from: outBuf) }
                if status == .endOfStream || status == .error { done = true }
            }
        } catch { return nil }
        guard let raw = try? Data(contentsOf: out) else { return nil }
        let data = VoiceNote.stripPadding(raw)
        guard VoiceNote.looksLikeAudio(data), data.count <= 60_000 else { return nil }
        return data
    }
}

/// Hold to record, let go to send, slide left to cancel.
struct VoiceRecordButton: View {
    @ObservedObject var recorder: VoiceRecorder
    let send: (Data) -> Void
    @State private var cancelling = false
    @State private var micAsk: PermissionAsk?
    @State private var checkedThisPress = false
    @State private var pressStart: Date?
    @State private var holdHint = false

    /// Records only when the microphone is allowed. The first time iOS asks (then hold the button again); if it is
    /// off or blocked, a sheet says so instead of starting.
    private func startIfAllowed() {
        switch PermissionStep.step(Permissions.microphone) {
        case .proceed: recorder.start(onFinish: send)
        case .askSystem: if !checkedThisPress { checkedThisPress = true; Permissions.requestMicrophone { _ in } }
        default: if !checkedThisPress { checkedThisPress = true; micAsk = Permissions.microphoneCard() }
        }
    }
    var body: some View {
        Image(systemName: "mic.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(recorder.isRecording ? Color(hex: 0xE5484D) : Theme.actionBlue,
                        in: RoundedRectangle(cornerRadius: Theme.rButton, style: .continuous))
            .scaleEffect(recorder.isRecording ? 1.15 : 1)
            .animation(.easeOut(duration: 0.15), value: recorder.isRecording)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { v in
                        if pressStart == nil { pressStart = Date() }
                        if !recorder.isRecording && !cancelling { startIfAllowed() }
                        cancelling = v.translation.width < -90
                        if cancelling { recorder.stop(cancel: true) }
                    }
                    .onEnded { _ in
                        // A quick tap records nothing useful: drop it and say how it works.
                        let quick = Date().timeIntervalSince(pressStart ?? Date()) < 0.4
                        pressStart = nil
                        if quick && recorder.isRecording {
                            recorder.stop(cancel: true); holdHint = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { holdHint = false }
                        } else if !cancelling { recorder.stop() }
                        cancelling = false; checkedThisPress = false
                    }
            )
            .overlay(alignment: .top) {
                if holdHint {
                    Text("Hold to record").font(.caption.weight(.semibold)).foregroundStyle(.white).fixedSize()
                        .padding(.horizontal, 10).padding(.vertical, 6).background(.black.opacity(0.75), in: Capsule())
                        .offset(x: -30, y: -40).transition(.opacity).allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.2), value: holdHint)
            .accessibilityLabel(Text(recorder.isRecording ? "Stop and send voice message" : "Record voice message"))
            .accessibilityAddTraits(.isButton)
            // VoiceOver cannot hold: activating starts recording, activating again sends it.
            .accessibilityAction { if recorder.isRecording { recorder.stop() } else { checkedThisPress = false; startIfAllowed() } }
            .permissionDialog(item: $micAsk, onPrimary: { a in
                if a == .microphoneDenied { SystemSettings.open() }
            })
            .permissionDialog(isPresented: $recorder.denied, ask: .microphoneDenied, onPrimary: { SystemSettings.open() })
    }
}

/// Shown over the text field while recording: time left and how to cancel.
struct RecordingBar: View {
    @ObservedObject var recorder: VoiceRecorder
    var body: some View {
        HStack(spacing: 10) {
            Circle().fill(Color(hex: 0xE5484D)).frame(width: 10, height: 10)
            Text(verbatim: String(format: "0:%02d / 0:%02d", Int(recorder.elapsed), Int(VoiceNote.maxSeconds)))
                .font(.body.monospacedDigit()).foregroundStyle(Theme.ink)
            Spacer(minLength: 4)
            Label("Slide to cancel", systemImage: "chevron.left").font(.footnote).foregroundStyle(Theme.inkSecondary)
        }
        .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 46)
        .glass(radius: Theme.rField)
    }
}

/// Plays one voice note at a time.
@MainActor final class VoicePlayer: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = VoicePlayer()
    @Published private(set) var playing: String?
    @Published private(set) var progress: Double = 0
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func toggle(_ id: String, data: Data?) {
        if playing == id { stop(); return }
        stop()
        guard let data, let p = try? AVAudioPlayer(data: data, fileTypeHint: AVFileType.m4a.rawValue) else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        p.delegate = self; p.play(); player = p; playing = id; progress = 0
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let p = self.player, p.duration > 0 else { return }
                self.progress = p.currentTime / p.duration
            }
        }
    }
    func stop() {
        player?.stop(); player = nil; timer?.invalidate(); timer = nil; playing = nil; progress = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.stop() }
    }
    /// Loudness of a voice note in `bars` slices, 0...1, for the bars in its bubble.
    nonisolated static func levels(_ data: Data?, bars: Int) -> [Double] {
        let flat = [Double](repeating: 0.15, count: bars)
        guard let data else { return flat }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        guard (try? data.write(to: url)) != nil, let file = try? AVAudioFile(forReading: url),
              let buf = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buf)) != nil, let ch = buf.floatChannelData?[0], buf.frameLength > 0 else { return flat }
        let n = Int(buf.frameLength), per = max(1, n / bars)
        var out = (0..<bars).map { b -> Double in
            var sum: Float = 0
            let start = b * per, end = min(n, start + per)
            guard start < end else { return 0 }
            for i in start..<end { sum += ch[i] * ch[i] }
            return Double((sum / Float(end - start)).squareRoot())
        }
        // Scaled to the loudest part, but never below a speaking level, so a near-silent note shows low bars.
        let peak = max(out.max() ?? 0, 0.05)
        out = out.map { max(0.08, min(1, $0 / peak)) }
        return out
    }

    func duration(_ data: Data?) -> TimeInterval {
        guard let data, let p = try? AVAudioPlayer(data: data, fileTypeHint: AVFileType.m4a.rawValue) else { return 0 }
        return p.duration
    }
}

/// A voice note in the chat: play/pause, a progress line and its length.
struct VoiceBubble: View {
    let id: String
    let mine: Bool
    var progress: Double? = nil
    @EnvironmentObject private var store: ChatStore
    @ObservedObject private var player = VoicePlayer.shared
    @State private var length: TimeInterval = 0
    @State private var levels = [Double](repeating: 0.15, count: 28)
    private var isPlaying: Bool { player.playing == id }
    var body: some View {
        HStack(spacing: 10) {
            Button { player.toggle(id, data: store.mediaData(id)) } label: {
                Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: 16, weight: .bold))
                    .frame(width: 36, height: 36)
                    .background((mine ? Color.white : Theme.actionBlue).opacity(0.2), in: Circle())
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(isPlaying ? "Pause" : "Play voice message"))
            VStack(alignment: .leading, spacing: 4) {
                // WhatsApp-style sound bars: louder parts are taller; the played part is filled in.
                let played = isPlaying ? player.progress : (progress ?? 0)
                HStack(alignment: .center, spacing: 2) {
                    ForEach(levels.indices, id: \.self) { i in
                        Capsule()
                            .fill((mine ? Color.white : Theme.actionBlue).opacity(Double(i) / Double(levels.count) < played ? 1 : 0.4))
                            .frame(width: 2.5, height: 4 + 20 * levels[i])
                    }
                }.frame(height: 24)
                Text(verbatim: String(format: "0:%02d", Int(length.rounded())))
                    .font(.caption.monospacedDigit()).opacity(0.85)
            }
            .frame(width: 130)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .foregroundStyle(mine ? Color.white : Theme.ink)
        .modifier(BubbleBackground(mine: mine))
        .onAppear {
            let data = store.mediaData(id)
            length = player.duration(data)
            if levels.allSatisfy({ $0 == 0.15 }) { levels = VoicePlayer.levels(data, bars: levels.count) }
        }
    }
}

/// The + menu: "Send to <name>" and one row per kind of attachment, saying how it fits Bluetooth.
private struct AttachSheet: View {
    enum Choice { case photo, camera, document, location, live }
    let name: String
    let allowsMedia: Bool   // private chats and groups (not the open Nearby channel)
    var isGroup = false
    private var allowsLive: Bool { allowsMedia && !isGroup }   // Find my friend: private chats only
    let hasCamera: Bool
    let pick: (Choice) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Send to \(name)").font(.headline).foregroundStyle(Theme.ink).padding(.horizontal, 4)
            VStack(spacing: 0) {
                if allowsMedia {
                    row("Photo", "Made small, about 20 KB, so it fits Bluetooth", "photo", .photo)
                    Divider().padding(.leading, 70)
                    // Always listed; a device without a camera (iPad without one, the simulator) shows it as unavailable.
                    row("Camera", hasCamera ? "Take a photo and send it" : "No camera on this device", "camera", .camera).disabled(!hasCamera).opacity(hasCamera ? 1 : 0.5)
                    Divider().padding(.leading, 70)
                    row("Document", "Up to 60 KB, like a ticket or a short PDF", "doc", .document)
                    Divider().padding(.leading, 70)
                }
                row("Location", "Your position as a map pin", "mappin.and.ellipse", .location)
                if allowsLive {
                    Divider().padding(.leading, 70)
                    row("Live location", "So they can find you with a compass", "location.north.circle", .live)
                }
            }.glass(radius: 16)
            if allowsMedia {
                Label("For a voice message, hold the microphone button in the chat.", systemImage: "mic")
                    .font(.footnote).foregroundStyle(Theme.inkSecondary).padding(.horizontal, 4)
                if isGroup {
                    Label("Photos and voice messages reach each member when they are close to you.", systemImage: "person.3")
                        .font(.footnote).foregroundStyle(Theme.inkSecondary).padding(.horizontal, 4)
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 22).padding(.bottom, 8)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(allowsMedia ? 420 + (isGroup ? 44 : 64) : 170)])
        .presentationDragIndicator(.visible)
    }
    private func row(_ title: LocalizedStringKey, _ sub: LocalizedStringKey, _ icon: String, _ c: Choice) -> some View {
        Button { pick(c) } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(Theme.link)
                    .frame(width: 42, height: 42).background(Theme.actionBlue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body).foregroundStyle(Theme.ink)
                    Text(sub).font(.caption).foregroundStyle(Theme.inkSecondary)
                }
                Spacer()
            }
            .padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// The message status mark (design option D, "ring fill"): sending is a faint ring, sent a quarter, carried by a phone
/// nearby a half, delivered the whole ring with a dot, read a filled mint disc. Told apart by shape, not only by colour.
struct StatusRing: View {
    let state: DeliveryState
    var tint: Color = .white
    var readFill: Color = Color(hex: 0x7CF5C4)
    var readDot: Color = Color(hex: 0x0C447C)
    var size: CGFloat = 13
    private var arc: CGFloat {
        switch state { case .sending, .failed: 0; case .sent: 0.25; case .relayed: 0.5; case .delivered, .read: 1 }
    }
    var body: some View {
        let w = max(1.4, size * 0.12)
        ZStack {
            if state == .read {
                Circle().fill(readFill)
                Circle().fill(readDot).frame(width: size * 0.32, height: size * 0.32)
            } else {
                Circle().stroke(tint.opacity(0.35), lineWidth: w)
                if arc > 0 {
                    Circle().trim(from: 0, to: arc).stroke(tint, style: StrokeStyle(lineWidth: w, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                if state == .delivered { Circle().fill(tint).frame(width: size * 0.32, height: size * 0.32) }
            }
        }
        .padding(w / 2)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// What the picture menu needs on the chat screen: the private chat it opens, the "Saved" note and the Settings hint.
private struct PhotoActions: ViewModifier {
    @Binding var privateChat: Peer?
    let privateQuote: Message?
    let savedToast: Bool
    @Binding var saveFailed: Bool
    func body(content: Content) -> some View {
        content
            .navigationDestination(item: $privateChat) { p in ThreadView(conversationID: p.id, peer: p, startReply: privateQuote) }
            .overlay(alignment: .bottom) {
                if savedToast {           // just above the message field, clear of the chat header
                    Label("Saved to Photos", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16).padding(.vertical, 10).glass(radius: 20).padding(.bottom, 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .alert("Couldn't save the picture", isPresented: $saveFailed) {
                Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }
                Button("Close", role: .cancel) {}
            } message: { Text("Allow Nearsend Chat to add photos in Settings.") }
    }
}

/// Adds a picture to the Photos library with "add only" access.
enum PhotoSaver {
    static func save(_ image: UIImage) async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { return false }
        do {
            try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.creationRequestForAsset(from: image) }
            return true
        } catch { return false }
    }
}

/// Find my friend in the chat: a notice when the friend shares their live location (with "Find"), and one while we share ours.
private struct LiveBars: View {
    @EnvironmentObject var store: ChatStore
    let peerID: String
    let name: String
    @Binding var showCompass: Bool
    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { ctx in
            VStack(spacing: 6) {
                if let f = store.friendLocations[peerID] {
                    bar(icon: "location.north.circle.fill",
                        text: Text("\(name) is sharing their live location"), detail: Text("\(minutesLeft(f.live.until, ctx.date)) min left"),
                        button: Text("Find \(name)")) { showCompass = true }
                }
                if let until = store.sharingUntil[peerID] {
                    bar(icon: "location.fill", text: Text("You're sharing your live location"), detail: Text("\(minutesLeft(until, ctx.date)) min left"),
                        button: Text("Stop"), destructive: true) { store.stopSharing(with: peerID) }
                }
            }
        }
    }
    private func minutesLeft(_ until: Date, _ now: Date) -> Int { max(1, Int((until.timeIntervalSince(now) / 60).rounded(.up))) }
    private func bar(icon: String, text: Text, detail: Text, button: Text, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.title3).foregroundStyle(Theme.actionBlue).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                text.font(.footnote).foregroundStyle(Theme.ink)
                detail.font(.caption).foregroundStyle(Theme.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button(action: action) {
                button.font(.footnote.weight(.semibold)).padding(.horizontal, 14).frame(minHeight: 36)
                    .foregroundStyle(destructive ? Color.red : .white)
                    .background(destructive ? Color.red.opacity(0.12) : Theme.actionBlue, in: Capsule())
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 14).padding(.vertical, 8).glass(radius: Theme.rField)
        .padding(.horizontal, 12).padding(.top, 6)
    }
}

/// The duration picker and the compass sheet, kept apart from the chat body so it type-checks quickly.
private struct LiveActions: ViewModifier {
    let peerID: String
    let name: String
    @Binding var chooseLive: Bool
    @Binding var showCompass: Bool
    let start: (Int) -> Void
    func body(content: Content) -> some View {
        content
            .confirmationDialog(Text("Share your live location with \(name)"), isPresented: $chooseLive, titleVisibility: .visible) {
                Button("For 15 minutes") { start(15) }
                Button("For 30 minutes") { start(30) }
                Button("For 1 hour") { start(60) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Only \(name) sees it, encrypted. It keeps going with the app in the background and stops by itself.")
            }
            .sheet(isPresented: $showCompass) { CompassSheet(peerID: peerID, name: name) }
    }
}

/// Find my friend: an arrow towards the friend, the distance and how fresh the position is.
struct CompassSheet: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    let peerID: String
    let name: String

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                VStack(spacing: 18) {
                    if let f = store.friendLocations[peerID] {
                        if let me = store.myLocation {
                            found(f, me, ctx.date)
                        } else {
                            Spacer()
                            ProgressView()
                            Text("Finding your position…").foregroundStyle(Theme.inkSecondary)
                            Spacer()
                        }
                    } else {
                        Spacer()
                        Image(systemName: "location.slash").font(.largeTitle).foregroundStyle(Theme.inkSecondary).accessibilityHidden(true)
                        Text("\(name) stopped sharing their location.").multilineTextAlignment(.center)
                        Spacer()
                    }
                }
                .padding(24)
            }
            .navigationTitle(Text("Find \(name)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
        .onAppear { store.useHeading(true) }
        .onDisappear { store.useHeading(false) }
    }

    @ViewBuilder private func found(_ f: ChatStore.FriendLocation, _ me: CLLocation, _ now: Date) -> some View {
        let db = LiveLocation.distanceAndBearing(fromLat: me.coordinate.latitude, fromLon: me.coordinate.longitude,
                                                 toLat: f.live.lat, toLon: f.live.lon)
        let heading = store.myHeading
        let ago = max(0, Int(now.timeIntervalSince(f.at)))
        let accuracy = Int(max(f.live.accuracy, me.horizontalAccuracy).rounded())
        Spacer(minLength: 0)
        ZStack {
            Circle().stroke(Theme.actionBlue.opacity(0.25), lineWidth: 2)
            Circle().fill(Theme.actionBlue.opacity(0.08)).padding(30)
            Image(systemName: "location.north.fill").font(.system(size: 72, weight: .semibold)).foregroundStyle(Theme.actionBlue)
                .rotationEffect(.degrees(db.bearing - (heading ?? 0)))
                .animation(.easeOut(duration: 0.3), value: heading)
        }
        .frame(width: 240, height: 240)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Direction to \(name)"))
        .accessibilityValue(Text(verbatim: point(db.bearing)))
        Text(verbatim: distance(db.metres)).font(.system(size: 44, weight: .bold, design: .rounded)).foregroundStyle(Theme.ink)
        (Text(verbatim: point(db.bearing) + " · ") + Text("updated \(ago) s ago")).font(.subheadline).foregroundStyle(Theme.inkSecondary)
        Text(heading == nil ? "This device has no compass: the arrow points as on a map, with north up."
                            : "Accuracy about \(accuracy) m. Hold your phone flat.")
            .font(.footnote).foregroundStyle(Theme.inkSecondary).multilineTextAlignment(.center)
        Spacer(minLength: 0)
        if store.sharingUntil[peerID] == nil {
            Button { store.startSharing(with: peerID, minutes: 30) } label: {
                Label("Share mine back for 30 minutes", systemImage: "location.fill").font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 52).foregroundStyle(.white).background(Theme.actionBlue, in: Capsule())
            }.disabled(!store.hasLocationPermission)
        }
    }

    private func distance(_ m: Double) -> String {
        Measurement(value: m, unit: UnitLength.meters).formatted(.measurement(width: .abbreviated, usage: .road))
    }
    private func point(_ bearing: Double) -> String {
        let points = localized("N,NE,E,SE,S,SW,W,NW").split(separator: ",").map(String.init)
        return points.count == 8 ? points[Int((bearing + 22.5) / 45) % 8] : ""
    }
}
