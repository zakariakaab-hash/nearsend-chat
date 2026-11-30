import AVFoundation
import CoreLocation
import SwiftUI
import UserNotifications

/// A small selectable pill (time choices, auto-delete choices).
struct ChipButton<Label: View>: View {
    let selected: Bool
    let action: () -> Void
    @ViewBuilder let label: () -> Label
    var body: some View {
        Button(action: action) {
            label().font(.footnote.weight(.semibold)).padding(.horizontal, 12).padding(.vertical, 7)
                .foregroundStyle(selected ? Color.white : Self.idleText)
                .background(selected ? Theme.actionBlue : Self.idleFill, in: Capsule())
        }.buttonStyle(.plain)
    }
    // Unselected: glass with white text at night (blue on grey failed 4.5:1), deep blue on white by day.
    private static var idleText: Color { Color.adaptive(day: Theme.actionBlueDeep, night: .white) }
    private static var idleFill: Color { Color.adaptive(day: Color.white.opacity(0.7), night: Color.white.opacity(0.16)) }
}

/// Reporting and contact (App Store guideline 1.2). The app has no server, so a report is an email the user sends themself.
enum Support {
    /// Forwarded to the developer's inbox (nearsend.app mail forwarding).
    static let email = "support@nearsend.app"

    static var contactURL: URL? { mail(subject: "Nearsend Chat", body: "") }
    static var feedbackURL: URL? {
        mail(subject: "Nearsend Chat feedback", body: "\n\n---\nApp \(HelpSettingsView.version), iOS \(UIDevice.current.systemVersion)")
    }

    /// A prefilled email reporting `text` (or a whole person when `text` is nil) sent by `name` / `id`.
    static func reportURL(name: String, id: String?, text: String?, date: Date? = nil) -> URL? {
        var body = "Reported person: \(name)\nTheir id: \(id ?? "unknown")\n"
        if let date { body += "Time: \(ISO8601DateFormatter().string(from: date))\n" }
        if let text { body += "Content:\n\(text)\n" }
        body += "\nWhy I am reporting this:\n"
        return mail(subject: "Nearsend Chat report", body: body)
    }

    private static func mail(subject: String, body: String) -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"; c.path = email
        c.queryItems = [URLQueryItem(name: "subject", value: subject)] + (body.isEmpty ? [] : [URLQueryItem(name: "body", value: body)])
        return c.url
    }
}

private struct MailOpener: ViewModifier {
    @Binding var pending: URL?
    @Environment(\.openURL) private var openURL
    @State private var noMail = false
    func body(content: Content) -> some View {
        content
            .onChange(of: pending) { _, url in
                guard let url else { return }
                pending = nil
                openURL(url) { ok in if !ok { noMail = true } }
            }
            .alert("No email app. Write to us at:", isPresented: $noMail) {
                Button("Copy address") { UIPasteboard.general.string = Support.email }
                Button("Close", role: .cancel) {}
            } message: { Text(verbatim: Support.email) }
    }
}

extension View {
    /// Opens the mail URL put in `pending` (a report or "Contact us"); if there is no mail app, shows the address instead.
    func opensMail(_ pending: Binding<URL?>) -> some View { modifier(MailOpener(pending: pending)) }

    /// Asks before blocking the phone whose id is in `target`, then blocks it (see `ChatStore.toggleBlocked`).
    @MainActor func blockConfirmation(for target: Binding<String?>, store: ChatStore) -> some View {
        bottomConfirm(isPresented: Binding(get: { target.wrappedValue != nil }, set: { if !$0 { target.wrappedValue = nil } }),
                      title: "Block this person?",
                      message: "Their messages and announcements are hidden and ignored. You can unblock them in their contact info.",
                      action: "Block", icon: "hand.raised.fill") { if let id = target.wrappedValue { store.toggleBlocked(id) } }
    }

    /// WhatsApp-style confirmation: a sheet at the bottom with the question, a red action and Cancel, instead of the
    /// floating bubble iOS 26 draws for a confirmation dialog.
    func bottomConfirm(isPresented: Binding<Bool>, title: LocalizedStringKey, message: LocalizedStringKey,
                       action: LocalizedStringKey, icon: String = "trash", perform: @escaping () -> Void) -> some View {
        sheet(isPresented: isPresented) {
            ConfirmSheet(title: title, message: message, action: action, icon: icon) {
                perform(); isPresented.wrappedValue = false
            } cancel: { isPresented.wrappedValue = false }
        }
    }
}

struct PostCard: View {
    @EnvironmentObject var store: ChatStore
    let post: Post
    @State private var revealed = false
    @State private var profile: Peer?
    var body: some View {
        Card(padding: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "megaphone.fill").font(.title3).foregroundStyle(Theme.actionBlue).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    // Report and Block live on the person's profile: tap the name.
                    HStack(spacing: 4) {
                        Text(verbatim: post.mine ? post.name + " (" + localized("You") + ")" : post.name).font(.subheadline.weight(.semibold))
                        if !post.mine, store.senderCheck(post.from, signed: post.signed) == .verified { SignedBadge() }
                    }
                        .onTapGesture { if !post.mine { profile = store.peers.first { $0.id == post.from } ?? Peer(id: post.from, name: post.name, hops: post.hops, rssi: -80) } }
                        .accessibilityAddTraits(post.mine ? [] : .isButton)
                    if !post.mine && !revealed && store.hides(post.text) {
                        Button { revealed = true } label: {
                            Label("Hidden: may be offensive. Tap to show.", systemImage: "eye.slash").font(.subheadline)
                        }.buttonStyle(.plain).foregroundStyle(Theme.inkSecondary)
                    } else {
                        Text(verbatim: post.text)
                    }
                    HStack(spacing: 4) {
                        left
                        if post.hops > 1 { Text("\u{00B7} \(post.hops) hops") }
                    }.font(.caption).foregroundStyle(Theme.inkSecondary)
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .sheet(item: $profile) { PeerInfoSheet(peer: $0).environmentObject(store) }
    }
    @ViewBuilder private var left: some View {
        let secs = post.exp.timeIntervalSinceNow
        if secs >= 3600 { Text("\(Int(secs / 3600)) h left") } else { Text("\(max(1, Int(secs / 60))) min left") }
    }
}

struct NewPostSheet: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var hours = 6

    var body: some View {
        ZStack {
            SkyBackground()
            ScrollView {
                VStack(spacing: 14) {
                    Text("Announcements").font(.title2.weight(.semibold)).foregroundStyle(.white).padding(.top, 20)
                    TextField("Write an announcement…", text: $text, axis: .vertical).lineLimit(3...6)
                        .foregroundStyle(Theme.ink).padding(14).glass(radius: Theme.rField)
                    Text("Visible for").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.9)).frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 8) {
                        ForEach([1, 6, 24], id: \.self) { h in ChipButton(selected: hours == h, action: { hours = h }) { Text("\(h) h") } }
                        Spacer()
                    }
                    Text("Public · not encrypted. Phones nearby keep it and show it to people who arrive later, until it expires.").font(.footnote).foregroundStyle(.white.opacity(0.9)).frame(maxWidth: .infinity, alignment: .leading)
                    PrimaryButton(title: "Post announcement") { store.post(text, hours: hours); dismiss() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .opacity(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.4 : 1)
                    Button("Cancel") { dismiss() }.foregroundStyle(.white)
                }.padding(.horizontal, 20).readableWidth(560)
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Choose an emoji and a colour for your picture. Changes apply at once and go out with the next announcement.
struct AvatarPickerSheet: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var emoji: String?
    @State private var color = 0

    var body: some View {
        ZStack {
            SkyBackground()
            ScrollView {
                VStack(spacing: 14) {
                    Text("Your picture").font(.title2.weight(.semibold)).foregroundStyle(.white).padding(.top, 20)
                    Avatar(name: store.nickname, size: 88, avatar: store.myAvatar).accessibilityHidden(true)
                    Text("Pick an emoji and a colour. Friends you add see it next to your name.").font(.footnote).multilineTextAlignment(.center).foregroundStyle(.white.opacity(0.9))
                    Card {
                        VStack(spacing: 14) {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                                ForEach(Avatars.emojis, id: \.self) { e in
                                    Button { emoji = e; apply() } label: {
                                        Text(e).font(.title).dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 44, height: 44)
                                            .background(e == emoji ? Theme.actionBlue.opacity(0.22) : Theme.ink.opacity(0.06), in: Circle())
                                    }.buttonStyle(.plain)
                                }
                            }
                            HStack(spacing: 8) {
                                ForEach(0..<Avatars.colors, id: \.self) { i in
                                    Button { color = i; apply() } label: {
                                        Circle().fill(LinearGradient(colors: [avatarColors[i].0, avatarColors[i].1], startPoint: .top, endPoint: .bottom))
                                            .frame(width: 30, height: 30).overlay(Circle().stroke(Theme.ink, lineWidth: i == color ? 3 : 0))
                                    }.buttonStyle(.plain)
                                }
                            }
                            Button("Use my initial") { emoji = nil; color = 0; store.changeAvatar(nil) }.font(.subheadline.weight(.semibold)).foregroundStyle(Theme.link)
                        }.frame(maxWidth: .infinity)
                    }
                    Button("Close") { dismiss() }.foregroundStyle(.white).padding(.bottom, 20)
                }.padding(.horizontal, 20).readableWidth(560)
            }
        }
        .onAppear { if let c = Avatars.parse(store.myAvatar) { emoji = c.emoji; color = c.color } }
        .presentationDetents([.large])
    }

    private func apply() { store.changeAvatar(emoji.map { Avatars.encode($0, color) }) }
}

/// A photo in a chat: the picture (or a placeholder) with a percentage while it is being sent.
struct PhotoBubble: View {
    let image: UIImage?
    var progress: Double? = nil
    var body: some View {
        ZStack {
            if let image { Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: 240) }
            else { Image(systemName: "photo").font(.system(size: 40)).foregroundStyle(.white).frame(width: 140, height: 120) }
            if let progress {
                Text(verbatim: "\(Int(progress * 100))%").font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 4).background(.black.opacity(0.55), in: Capsule())
            }
        }
        .background(Color.black.opacity(0.15))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// A signed message from a verified contact: a small blue check next to the name.
struct SignedBadge: View {
    var body: some View {
        Image(systemName: "checkmark.seal.fill").font(.caption).foregroundStyle(Theme.actionBlue)
            .accessibilityLabel(Text("Verified sender"))
    }
}

/// A public message or SOS whose sender could not be confirmed (unknown signing key or an older app). Shown, never hidden.
struct UnconfirmedLine: View {
    var body: some View {
        Label("Couldn't confirm who sent this", systemImage: "questionmark.circle")
            .font(.caption).foregroundStyle(Theme.inkSecondary)
    }
}

/// A document in a chat: its icon, name and kind; a tap opens the system preview (QuickLook).
struct DocumentBubble: View {
    let name: String
    let mine: Bool
    var progress: Double? = nil
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text.fill").font(.system(size: 26)).foregroundStyle(mine ? .white : Theme.actionBlue)
                .frame(width: 40, height: 46).background((mine ? Color.white : Theme.actionBlue).opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).font(.subheadline.weight(.semibold)).lineLimit(2)
                if let progress { Text(verbatim: "\(Int(progress * 100))%").font(.caption) }
                else { Text(verbatim: (name as NSString).pathExtension.uppercased()).font(.caption).opacity(0.75) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(mine ? Color.white : Theme.ink)
        .padding(10).frame(maxWidth: 260, alignment: .leading)
        .modifier(BubbleBackground(mine: mine))
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

/// The body of `bottomConfirm`: sized to its content, like WhatsApp's delete sheet.
struct ConfirmSheet: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey
    let action: LocalizedStringKey
    var icon = "trash"
    let confirm: () -> Void
    let cancel: () -> Void
    @State private var height: CGFloat = 280
    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 6) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(message).font(.subheadline).foregroundStyle(Theme.inkSecondary)
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 8).padding(.bottom, 6)
            Button(role: .destructive) { confirm() } label: {
                Label(action, systemImage: icon).font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
            }
            .foregroundStyle(Color(hex: 0xE5484D)).glass(radius: 16)
            Button { cancel() } label: {
                Text("Cancel").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
            }
            .foregroundStyle(Theme.link).glass(radius: 16)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.top, 24).padding(.bottom, 12)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Permission sheets

/// A permission that is off or blocked, shown as a plain iOS alert (`permissionDialog`). The first time, iOS asks with its own
/// prompt and the app shows nothing of its own.
enum PermissionAsk: String, Identifiable {
    case bluetoothDenied, locationDenied, locationServicesOff
    case cameraDenied, microphoneDenied, restricted
    var id: String { rawValue }

    var title: String {
        switch self {
        case .bluetoothDenied: "Bluetooth is not allowed"
        case .locationDenied: "Location is off for Nearsend Chat"
        case .locationServicesOff: "Location Services is off"
        case .cameraDenied: "Camera is off for Nearsend Chat"
        case .microphoneDenied: "Microphone is off for Nearsend Chat"
        case .restricted: "Blocked on this iPhone"
        }
    }
    var message: String {
        switch self {
        case .bluetoothDenied: "Nearsend Chat needs Bluetooth to find people nearby. Turn it on in Settings › Nearsend Chat › Bluetooth."
        case .locationDenied: "To share your position, allow location in Settings › Nearsend Chat › Location."
        case .locationServicesOff: "Attaching your position needs Location Services. Tap Turn on Location Services, then Settings, and switch it on."
        case .cameraDenied: "To take photos and scan QR codes, allow the camera in Settings › Nearsend Chat › Camera."
        case .microphoneDenied: "To record voice notes, allow the microphone in Settings › Nearsend Chat › Microphone."
        case .restricted: "This is turned off by Screen Time or a profile on this iPhone, so Nearsend Chat's own settings can't change it. Ask whoever manages the phone, or check Settings › Screen Time › Content & Privacy Restrictions."
        }
    }
    var primary: LocalizedStringKey {
        switch self {
        case .restricted: "OK"
        case .bluetoothDenied, .locationDenied, .cameraDenied, .microphoneDenied: "Open Settings"
        case .locationServicesOff: "Turn on Location Services"
        }
    }
    var hasSecondary: Bool { self != .restricted }
}

/// Each framework's own permission status mapped onto the shared `PermissionStatus` (see `PermissionStep`), plus the
/// requests themselves. Nothing here shows UI; callers pick the dialog from the step.
enum Permissions {
    static var camera: PermissionStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .allowed
        case .notDetermined: .notAsked
        case .restricted: .restricted
        default: .denied
        }
    }
    static var microphone: PermissionStatus {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: .allowed
        case .undetermined: .notAsked
        default: .denied            // iOS reports Screen Time blocks as denied for the microphone
        }
    }
    static func location(_ s: CLAuthorizationStatus) -> PermissionStatus {
        switch s {
        case .authorizedWhenInUse, .authorizedAlways: .allowed
        case .notDetermined: .notAsked
        case .restricted: .restricted
        default: .denied
        }
    }
    static func notifications() async -> PermissionStatus {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: .allowed
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    /// Uses the camera now, or after iOS's own prompt the first time. Returns the sheet to show when it is off or blocked.
    static func camera(then use: @escaping () -> Void) -> PermissionAsk? {
        switch PermissionStep.step(camera) {
        case .proceed: use(); return nil
        case .askSystem: requestCamera { if $0 { use() } }; return nil
        case .openSettings: return .cameraDenied
        case .blocked: return .restricted
        }
    }
    /// The sheet for a refused or blocked permission; nil when allowed or not asked yet (then iOS asks itself).
    static func microphoneCard() -> PermissionAsk? { card(PermissionStep.step(microphone), denied: .microphoneDenied) }
    static func locationCard(_ s: CLAuthorizationStatus) -> PermissionAsk? { card(PermissionStep.step(location(s)), denied: .locationDenied) }

    private static func card(_ step: PermissionStep, denied: PermissionAsk) -> PermissionAsk? {
        switch step {
        case .proceed, .askSystem: nil
        case .openSettings: denied
        case .blocked: .restricted
        }
    }

    static func requestCamera(then done: @escaping (Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .video) { ok in DispatchQueue.main.async { done(ok) } }
    }
    static func requestMicrophone(then done: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { ok in DispatchQueue.main.async { done(ok) } }
    }
}

/// An alert drawn like iOS's own permission prompts (iOS 26): a rounded card in the middle of a dimmed screen with the
/// title, one paragraph and full-width buttons stacked one under the other, all the same style. Used when a permission
/// is off or blocked; standard alerts put two buttons side by side and cannot be laid out this way.
struct StackedAlert: View {
    let ask: PermissionAsk
    var allowsLater = true
    let onPrimary: () -> Void
    var onLater: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var shown = false
    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.3 : 0).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: onDevice(ask.title)).font(.headline).foregroundStyle(.primary)
                    Text(verbatim: onDevice(ask.message)).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }.padding(.horizontal, 10)
                VStack(spacing: 8) {
                    button(ask.primary) { onPrimary() }
                    if ask.hasSecondary && allowsLater { button("Not now") { onLater() } }
                }
            }
            .padding(.top, 22).padding([.horizontal, .bottom], 14)
            .frame(maxWidth: 320)
            .modifier(AlertGlass())
            .scaleEffect(shown ? 1 : 1.08).opacity(shown ? 1 : 0)
            .padding(.horizontal, 36)
        }
        .presentationBackground(.clear)
        .onAppear { withAnimation(.easeOut(duration: 0.22)) { shown = true } }
        .accessibilityAddTraits(.isModal)
    }
    private func button(_ title: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button { dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { action() } } label: {
            Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 48).background(Color.primary.opacity(0.1), in: Capsule())
        }.buttonStyle(.plain)
    }
}

/// The alert card's background: Liquid Glass on iOS 26 (the colours behind show through, as in iOS's own prompts),
/// a frosted card before that.
private struct AlertGlass: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content.background(.regularMaterial, in: shape).shadow(color: .black.opacity(0.25), radius: 30, y: 10)
        }
        #else
        content.background(.regularMaterial, in: shape).shadow(color: .black.opacity(0.25), radius: 30, y: 10)
        #endif
    }
}

extension View {
    /// A permission that is off or blocked: an alert in the style of iOS's own prompts (`StackedAlert`), with one
    /// paragraph on how to fix it and the main button (Open Settings, Turn on Location Services or OK) above Not now.
    func permissionDialog(item: Binding<PermissionAsk?>, allowsLater: Bool = true,
                          onPrimary: @escaping (PermissionAsk) -> Void, onLater: @escaping (PermissionAsk) -> Void = { _ in }) -> some View {
        fullScreenCover(item: item) { a in
            StackedAlert(ask: a, allowsLater: allowsLater, onPrimary: { onPrimary(a) }, onLater: { onLater(a) })
        }
        .transaction(value: item.wrappedValue) { $0.disablesAnimations = true }
    }

    func permissionDialog(isPresented: Binding<Bool>, ask: PermissionAsk, allowsLater: Bool = true,
                          onPrimary: @escaping () -> Void, onLater: @escaping () -> Void = {}) -> some View {
        fullScreenCover(isPresented: isPresented) {
            StackedAlert(ask: ask, allowsLater: allowsLater, onPrimary: onPrimary, onLater: onLater)
        }
        .transaction(value: isPresented.wrappedValue) { $0.disablesAnimations = true }
    }
}
