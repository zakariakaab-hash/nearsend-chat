import SwiftUI

struct NearbyView: View {
    @EnvironmentObject var store: ChatStore
    @State private var chat: Peer?
    @State private var newPost = false
    @State private var invite = false
    @State private var checkConnection = false
    @State private var ask: PermissionAsk?
    @State private var bluetoothTip = false
    @ObservedObject private var power = PowerMode.shared
    @State private var batteryPercent: Int?   // set when the battery is low and Battery saver is off
    private static var toldThisLaunch = Set<String>()
    private static var batteryHintDismissed = false

    @Environment(\.horizontalSizeClass) private var sizeClass

    @ViewBuilder private func radarColumn(height: CGFloat) -> some View {
        PageTitle(text: "Nearby").padding(.top, 8)
        header
        if let p = batteryPercent, !power.saver, !Self.batteryHintDismissed { batteryHint(p) }
        Card(padding: 12) {
            VStack(spacing: 8) {
                RadarView(peers: RadarView.emptyRadar ? [] : store.peers).frame(height: height)
                legend
                Text("Rings show signal strength, not direction.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary).multilineTextAlignment(.center)
            }
        }
        if showEmpty { emptyCard }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                SkyBackground()
                ScrollViewReader { proxy in
                ScrollView {
                    if sizeClass == .regular {
                        // iPad: the radar on the left, the people and announcements beside it.
                        HStack(alignment: .top, spacing: 24) {
                            VStack(spacing: 16) { radarColumn(height: 340) }.frame(maxWidth: 520)
                            VStack(spacing: 16) {
                                if !RadarView.emptyRadar { peerList }
                                if store.showAnnouncements { announcements }
                            }
                            .padding(.top, 72)
                            .frame(maxWidth: 560)
                        }
                        .padding(.horizontal, 28).padding(.bottom, 24).frame(maxWidth: .infinity)
                    } else {
                        VStack(spacing: 16) {
                            radarColumn(height: 250)
                            if !RadarView.emptyRadar { peerList }
                            if store.showAnnouncements { announcements }
                        }.padding(.horizontal, 20).padding(.bottom, 24).readableWidth()
                    }
                }
                .onAppear {   // debug: `-scrollAnnouncements YES` shows the announcements, for the store pictures
                    if UserDefaults.standard.bool(forKey: "scrollAnnouncements") {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("announcements", anchor: .bottom) }
                    }
                }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $chat) { p in ThreadView(conversationID: p.id, peer: p) }
            .navigationDestination(isPresented: $invite) { ShareAppView() }
            .onAppear {
                #if DEBUG
                let demo = UserDefaults.standard.bool(forKey: "batteryHintDemo")   // simulator check: -batteryHintDemo YES
                #else
                let demo = false
                #endif
                batteryPercent = PowerMode.batteryLow || demo ? max(1, PowerMode.batteryPercent) : nil
            }
            // Level or charger changed: show the card only while the battery is low and not charging.
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryLevelDidChangeNotification)) { _ in
                batteryPercent = PowerMode.batteryLow ? PowerMode.batteryPercent : nil
            }
            .onReceive(NotificationCenter.default.publisher(for: UIDevice.batteryStateDidChangeNotification)) { _ in
                batteryPercent = PowerMode.batteryLow ? PowerMode.batteryPercent : nil
            }
            .sheet(isPresented: $newPost) { NewPostSheet().environmentObject(store) }
            .sheet(isPresented: $checkConnection) { ConnectionCheckSheet().environmentObject(store) }
            // Off: our sheet says how to switch it on in Control Center (iOS's own alert was confusing, and apps cannot
            // switch Bluetooth on). Not allowed: our page in Settings has the switch.
            .permissionDialog(item: $ask, onPrimary: { a in if a == .bluetoothDenied { SystemSettings.open() } })
            #if DEBUG
            // Simulator check of the dialogs: launch with -permissionDemo bluetoothDenied|locationDenied|…
            .onAppear { if let d = UserDefaults.standard.string(forKey: "permissionDemo"), let a = PermissionAsk(rawValue: d) { ask = a } }
            #endif
            // Bluetooth off or not allowed: say so once per launch, in a sheet like iOS's own prompts.
            .onChange(of: store.bluetoothState, initial: true) { _, s in
                guard !store.simulated, ["off", "unauthorized"].contains(s), !Self.toldThisLaunch.contains(s) else {
                    if s == "on" { ask = nil }   // switched on while the sheet is up: it has done its job
                    return
                }
                Self.toldThisLaunch.insert(s)
                // Wait for onboarding's screen change to finish, or iOS refuses to show this one.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    // Off: iOS shows its own alert. Not allowed: our alert with Open Settings (the app's own page).
                    if store.bluetoothState == s, s == "unauthorized" { ask = .bluetoothDenied }
                }
            }
        }
    }

    private var statusOK: Bool { store.meshActive && (store.simulated || store.bluetoothState == "ready") }
    private var needsSettings: Bool { !store.simulated && ["off", "unauthorized"].contains(store.bluetoothState) }
    private var statusText: String {
        if !store.meshActive { return "Mesh paused" }
        if store.simulated { return ChatStore.storeScreenshots ? "Bluetooth live · offline" : "Demo data" }
        switch store.bluetoothState {
        case "ready": return "Bluetooth live · offline"
        case "off": return "Bluetooth is off"
        case "unauthorized": return "Bluetooth not allowed"
        case "unsupported": return "Bluetooth unsupported"
        default: return "Starting Bluetooth…"
        }
    }
    private var subtitle: String {
        if !store.simulated && store.bluetoothState == "unauthorized" { return "Allow Bluetooth for Nearsend Chat in Settings" }
        if !store.simulated && store.bluetoothState == "off" { return "Bluetooth is off. Turn it on in Control Center to find people nearby." }
        if store.peers.isEmpty && !store.simulated { return "Open the app on another phone to connect" }
        return ""
    }

    private var header: some View {
        Card {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    StatusPill(text: LocalizedStringKey(statusText), color: statusOK ? Theme.secure : Theme.inkSecondary)
                    // In range = a direct Bluetooth link. People reached through other phones are counted apart.
                    let direct = max(0, store.peers.count - store.relayedCount)
                    if direct == 1 { Text("1 person in range").font(.title3.weight(.semibold)) }
                    else { Text("\(direct) people in range").font(.title3.weight(.semibold)) }
                    if !subtitle.isEmpty { Text(LocalizedStringKey(subtitle)).font(.footnote).foregroundStyle(Theme.inkSecondary) }
                    else if store.relayedCount > 0 { Text("Plus \(store.relayedCount) through other phones").font(.footnote).foregroundStyle(Theme.inkSecondary) }
                    // Off: only Control Center or Settings can switch Bluetooth on, and the subtitle says so.
                    // Not allowed: our own page in Settings has the switch.
                    if needsSettings && store.bluetoothState == "unauthorized" {
                        Button("Open Settings") { SystemSettings.open() }.font(.footnote.weight(.semibold)).foregroundStyle(Theme.link)
                    } else if needsSettings {
                        Button { if runsOnMac { bluetoothTip = true } else { BluetoothPowerAlert.show() } } label: {
                            Label("Turn on Bluetooth", systemImage: "antenna.radiowaves.left.and.right").font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).frame(minHeight: 40)
                                .foregroundStyle(.white).background(Theme.actionBlue, in: Capsule())
                        }.padding(.top, 4)
                        .bluetoothTip($bluetoothTip)
                    }
                }
                Spacer()
                VStack(spacing: 4) {
                    Toggle("Mesh", isOn: $store.meshActive).labelsHidden().tint(Theme.actionBlue)
                    Text(store.meshActive ? "On" : "Paused").font(.caption2.weight(.semibold)).foregroundStyle(Theme.inkSecondary)
                }
            }
        }
    }

    private var announcements: some View {
        announcementsBody.id("announcements")
    }

    private var announcementsBody: some View {
        VStack(spacing: 12) {
            HStack {
                Text("Announcements").textCase(.uppercase).font(Theme.display(24)).dynamicTypeSize(...DynamicTypeSize.accessibility1).foregroundStyle(.white)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button { newPost = true } label: {
                    HStack(spacing: 2) { Image(systemName: "plus"); Text("Post") }.font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                }
            }
            if store.posts.isEmpty { Card { Text("No announcements nearby.").font(.subheadline).foregroundStyle(Theme.inkSecondary).frame(maxWidth: .infinity, alignment: .leading) } }
            ForEach(store.posts) { PostCard(post: $0) }
        }
    }

    /// Nobody in range on a working phone: say what is happening and what helps. Bluetooth off is handled by the header.
    private var showEmpty: Bool {
        (store.peers.isEmpty && !store.simulated && store.meshActive && store.bluetoothState == "ready") || RadarView.emptyRadar
    }
    /// Battery at 20 % or less and not charging: offer Battery saver once per launch (it lives on the You page).
    private func batteryHint(_ percent: Int) -> some View {
        Card {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "battery.25").font(.title3).foregroundStyle(Color(hex: 0xB45309)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    (Text("Battery low") + Text(verbatim: " · \(percent) %")).font(.headline)
                    Text("Battery saver keeps Nearsend running longer: black screen, dimmer, fewer animations.")
                        .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                    HStack(spacing: 10) {
                        Button { withAnimation { power.saver = true } } label: {
                            Text("Turn on").font(.subheadline.weight(.semibold)).padding(.horizontal, 16).frame(minHeight: 40)
                                .foregroundStyle(.white).background(Theme.actionBlue, in: Capsule())
                        }
                        Button { withAnimation { Self.batteryHintDismissed = true; batteryPercent = nil } } label: {
                            Text("Not now").font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(minHeight: 40).foregroundStyle(Theme.link)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }

    /// Nobody around: the app only works when friends have it too, so the next step is to invite them (design A).
    private var emptyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Nearsend works when your friends have it too").font(.headline)
                Text("Install it together before you go. They need internet once, then never again.")
                    .font(.subheadline).foregroundStyle(Theme.inkSecondary)
                Button { invite = true } label: {
                    Label("Invite your crew", systemImage: "person.badge.plus").font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(.white).background(Theme.actionBlue, in: RoundedRectangle(cornerRadius: Theme.rButton, style: .continuous))
                }.buttonStyle(.plain)
                Text("People show up on the radar when they are about 10 to 50 metres away.")
                    .font(.caption).foregroundStyle(Theme.inkSecondary)
                Button { checkConnection = true } label: {
                    Label("Not finding anyone? Check the connection", systemImage: "stethoscope").font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.link).frame(minHeight: 44)
                }.buttonStyle(.plain)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Filled dot = direct link, ring = relayed: told apart by shape, not colour alone.
    private var legend: some View {
        HStack(spacing: 16) {
            HStack(spacing: 5) { Circle().fill(Theme.actionBlue).frame(width: 10, height: 10); Text("Direct link") }
            HStack(spacing: 5) { Circle().stroke(Theme.actionBlue, lineWidth: 2).frame(width: 9, height: 9); Text("Via relay") }
        }
        .font(.caption).foregroundStyle(Theme.inkSecondary)
        .accessibilityElement(children: .combine)
    }

    /// People first: direct links before relayed ones, strongest signal first.
    private var sortedPeers: [Peer] { store.peers.sorted { ($0.hops, -$0.rssi) < ($1.hops, -$1.rssi) } }

    private var peerList: some View {
        VStack(spacing: 10) {
            if !store.peers.isEmpty {
                Text("People nearby").font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
            }
            ForEach(sortedPeers) { p in
                Button { store.ensureConversation(p); chat = p } label: {
                    Card(padding: 12) {
                        HStack(spacing: 12) {
                            Avatar(name: p.name, online: true, avatar: p.shownAvatar).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Text(verbatim: p.name).font(.headline)
                                    if p.verified { Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.actionBlue).font(.caption).accessibilityLabel("Verified") }
                                }
                                Text(p.closeness).font(.footnote).foregroundStyle(Theme.inkSecondary)
                            }
                            Spacer()
                            SignalBars(rssi: p.rssi, hops: p.hops)
                        }
                    }
                }.buttonStyle(.plain)
            }
        }
    }
}

struct SignalBars: View {
    let rssi: Int
    var hops = 1
    private var level: Int { rssi > -55 ? 4 : rssi > -70 ? 3 : rssi > -82 ? 2 : 1 }
    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(1...4, id: \.self) { i in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(i <= level ? Theme.actionBlue : Theme.inkSecondary.opacity(0.3))
                    .frame(width: 4, height: CGFloat(4 + i * 4))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Signal \(level) of 4")
    }
}

/// What Bluetooth can honestly tell: roughly how strong the signal is, never the direction or the exact distance.
extension Peer {
    /// 0 very close, 1 close, 2 far, 3 reached through other phones.
    var band: Int { hops > 1 ? 3 : rssi > -60 ? 0 : rssi > -75 ? 1 : 2 }
    var closeness: LocalizedStringKey {
        switch band {
        case 0: "Very close"
        case 1: "Near"
        case 2: "Far"
        default: hops == 2 ? "Through 1 other phone" : "Through \(hops - 1) other phones"
        }
    }
}

/// Rings by signal strength. People are spread evenly on their ring: where they sit around it means nothing,
/// which the caption under the radar says, so nobody walks off in a direction the app made up.
struct RadarView: View {
    let peers: [Peer]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var power = PowerMode.shared
    private let tail = 0.16 // fraction of a turn the fading tail covers
    private static let rings: [CGFloat] = [0.34, 0.58, 0.80, 1.0]

    var body: some View {
        GeometryReader { g in
            let size = min(g.size.width, g.size.height)
            let c = CGPoint(x: g.size.width / 2, y: g.size.height / 2)
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    Circle().stroke(Theme.ink.opacity(i == 3 ? 0.06 : 0.12), style: StrokeStyle(lineWidth: 1, dash: i == 3 ? [3, 4] : []))
                        .frame(width: size * Self.rings[i], height: size * Self.rings[i])
                }

                // Thin sweep: shows the app is looking for phones. It says nothing about where they are.
                // Driven by the clock, so it keeps turning after tab switches and coming back from the background
                // (a one-time repeating animation stopped there and never restarted).
                if !Self.hideSweep { TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !sweeping)) { tl in
                    AngularGradient(stops: [
                        .init(color: .clear, location: 0),
                        .init(color: .clear, location: 1 - tail),
                        .init(color: Theme.actionBlue.opacity(0.35), location: 0.999),
                        .init(color: .clear, location: 1),
                    ], center: .center)
                    .mask(Circle())
                    .rotationEffect(.degrees(sweeping ? tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 4) / 4 * 360 : 0))
                }
                .frame(width: size, height: size) }

                // No labels on the rings: each person's distance is said in words in the list below.
                Circle().fill(Theme.actionBlue).frame(width: 14, height: 14)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .shadow(color: Theme.actionBlue.opacity(0.6), radius: 8)

                ForEach(placed, id: \.peer.id) { item in
                    let r = Self.rings[item.peer.band] * size / 2
                    VStack(spacing: 3) {
                        Circle().fill(item.peer.hops == 1 ? Theme.actionBlue : Color.white)
                            .overlay(Circle().stroke(Theme.actionBlue, lineWidth: 2))
                            .frame(width: 13, height: 13)
                        Text(verbatim: item.peer.name).font(.caption2.weight(.medium)).foregroundStyle(Theme.ink)
                            .dynamicTypeSize(...DynamicTypeSize.large)   // the list below shows every name at full size
                    }
                    .position(x: c.x + cos(item.angle) * r, y: c.y + sin(item.angle) * r)
                    .animation(.easeInOut(duration: 0.6), value: item.peer.band)
                }
            }
            // Fill the whole space: a GeometryReader puts its content at the top left, so with nobody around (no
            // `.position` markers to stretch it) the rings sat against the left edge of the card instead of the middle.
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Radar")
        .accessibilityValue(peers.count == 1 ? "1 person nearby" : "\(peers.count) people nearby")
    }

    /// Everyone on a ring gets an equal share of it, leaving the top free for the ring's name. Sorted by id so
    /// people keep their place while the signal changes.
    private var placed: [(peer: Peer, angle: CGFloat)] {
        var out: [(peer: Peer, angle: CGFloat)] = []
        for band in 0..<4 {
            let group = peers.filter { $0.band == band }.sorted { $0.id < $1.id }
            let start = -60.0 + Double(band) * 17, span = 300.0   // degrees, 0 = right, 90 = down; skips the top
            for (k, p) in group.enumerated() {
                let deg = start + span * (Double(k) + 0.5) / Double(group.count)
                out.append((p, CGFloat(deg * .pi / 180)))
            }
        }
        return out
    }

    /// The sweep turns while the app is in front, motion is allowed, and neither Low Power Mode nor Battery saver is on.
    /// Website picture (`-noSweep YES`, debug builds): the radar without its sweep, which the website animates itself.
    #if DEBUG
    private static let hideSweep = UserDefaults.standard.bool(forKey: "noSweep")
    /// Simulator check (`-emptyRadar YES`, debug builds): the radar with nobody around.
    static let emptyRadar = UserDefaults.standard.bool(forKey: "emptyRadar")
    #else
    private static let hideSweep = false
    static let emptyRadar = false
    #endif
    private var sweeping: Bool { scenePhase == .active && !reduceMotion && !power.lowPower }
}

/// "Not finding anyone?": a live checklist of what has to be true for two phones to find each other, and what to try.
/// The most common complaint about offline messengers is "it doesn't find my friend even side by side".
struct ConnectionCheckSheet: View {
    @EnvironmentObject var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var secs = 0

    var body: some View {
        NavigationStack {
            Group {
                let on = store.simulated || store.bluetoothState == "ready"
                let found = RadarView.emptyRadar ? 0 : store.peers.count
                List {
                    Section {
                        check(on, on ? "Bluetooth is on" : "Bluetooth is off")
                        check(on && store.radioVisible, "Your phone is visible to others")
                        check(on && store.radioLooking, "Looking for phones")
                        if found == 1 { check(true, "1 phone found") }
                        else if found > 1 { check(true, "\(found) phones found") }
                        else { check(false, "No Nearsend phone found yet (\(secs) s)") }
                    }
                    Section {
                        tip("1.circle", "Open Nearsend on both phones and keep it on screen for a minute.")
                        tip("2.circle", "Hold the phones about 1 metre apart.")
                        tip("3.circle", "Airplane mode is fine, but keep Bluetooth on.")
                        tip("4.circle", "Your friend needs Nearsend too. Other apps can't see you.")
                    } header: { Text("Try this") }
                    Section {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            store.restartRadio(); secs = 0
                        } label: { Label("Check again", systemImage: "arrow.clockwise") }
                    }
                }
            }
            // A plain one-second tick with no animation; each tick also reads the radio state again.
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    var t = Transaction(); t.disablesAnimations = true
                    withTransaction(t) { secs += 1 }
                }
            }
            .navigationTitle("Connection check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color(uiColor: .systemGroupedBackground))   // solid: the blue button behind must not show through
    }

    private func check(_ ok: Bool, _ title: LocalizedStringKey) -> some View {
        Label { Text(title) } icon: {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? Theme.secure : Color.red)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(LocalizedStringKey(ok ? "Done" : "Not yet")))
    }

    private func tip(_ icon: String, _ text: LocalizedStringKey) -> some View {
        Label { Text(text) } icon: { Image(systemName: icon).foregroundStyle(Theme.actionBlue) }
    }
}


/// How to switch Bluetooth on, on a Mac (iPhone and iPad get iOS's own alert, see `BluetoothPowerAlert`).
extension View {
    func bluetoothTip(_ shown: Binding<Bool>) -> some View {
        alert("Turn on Bluetooth", isPresented: shown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(verbatim: onDevice("Swipe down from the top right corner of the screen to open Control Center, then tap the Bluetooth icon. Nearsend Chat finds people nearby as soon as it is on."))
        }
    }
}
