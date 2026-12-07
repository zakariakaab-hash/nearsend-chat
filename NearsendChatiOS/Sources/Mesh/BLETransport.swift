import Foundation
import CoreBluetooth

/// Bluetooth LE link layer. Every phone advertises the Nearsend service (peripheral role) and scans for it
/// (central role), so two phones find each other without pairing. It only moves bytes: identities and packets
/// go up to `MeshRouter` (see PROTOCOL.md).
///
/// Two kinds of link, because discovery can be one-sided (e.g. an iPhone app in the background is invisible to Android scans):
/// - "out:<id>": we connected to that phone's server. We write packets to its packet characteristic and receive
///   its notifications.
/// - "in:<id>":  that phone connected to our server and subscribed to our notify characteristic. We reply by notifying it.
final class BLETransport: NSObject {
    static let service = CBUUID(string: "7A3C5E10-9D2B-4F6A-8C1E-4E4541525345")
    static let identityChar = CBUUID(string: "7A3C5E11-9D2B-4F6A-8C1E-4E4541525345")
    static let messageChar = CBUUID(string: "7A3C5E12-9D2B-4F6A-8C1E-4E4541525345")
    static let notifyChar = CBUUID(string: "7A3C5E13-9D2B-4F6A-8C1E-4E4541525345")

    /// Lets iOS relaunch the app in the background and hand back our Bluetooth state if it terminated us (e.g. low memory).
    /// Does not apply after the user force-quits the app from the app switcher.
    private static let centralRestoreID = "app.nearsend.chat.central"
    private static let peripheralRestoreID = "app.nearsend.chat.peripheral"

    private struct Identity: Codable { let id: String; let name: String; let pk: String }

    /// Our central connection to a neighbour's server ("out" link).
    private final class Link {
        let peripheral: CBPeripheral
        var messageChar: CBCharacteristic?
        var notifyChar: CBCharacteristic?
        var identityChar: CBCharacteristic?
        var identity: Identity?
        var notifyReady = false
        var announced = false
        var writes: [(Bool) -> Void] = []
        // Big packets (photo and voice chunks) go as writes without response when the other phone allows it: Bluetooth
        // then sends several per connection event instead of waiting for a reply to each one. iOS paces them for us.
        var fast: [(pieces: [Data], done: (Bool) -> Void)] = []
        var writeSeq: UInt8 = 0
        let since = Date()                                   // when we started connecting
        var rx = Reassembler()
        init(_ p: CBPeripheral) { peripheral = p }
    }

    /// Fragments of one packet waiting to be notified to a subscribed phone.
    private struct Outgoing { let centralID: UUID; var frags: [Data]; let done: (Bool) -> Void }

    var onNeighbor: ((_ link: String, _ id: String, _ name: String, _ pk: Data) -> Void)?
    var onLost: ((_ link: String) -> Void)?
    var onPacket: ((_ data: Data, _ link: String) -> Void)?
    var onRSSI: ((_ link: String, _ rssi: Int) -> Void)?
    var onState: ((String) -> Void)?
    /// Asked before a link is swapped out in a crowd: true keeps it (a contact).
    var keep: ((_ link: String) -> Bool)?
    /// True when the phone behind a link is also connected to us the other way: such links go first when swapping.
    var redundant: ((_ link: String) -> Bool)?

    /// Crowds: an iPhone handles about 8–10 Bluetooth links well. We open at most `maxOut` ourselves (other phones connect
    /// to us as well), prefer strong signals, and every 90 s swap our weakest link for a phone we have not linked to
    /// lately, so messages keep finding a way through the whole crowd (PROTOCOL.md section 14).
    static let maxOut = 7
    private struct Heard { let p: CBPeripheral; var rssi: Int; var at: Date }
    private var around: [UUID: Heard] = [:]                  // Nearsend phones heard but not linked to (we were full)
    private var linkRSSI: [UUID: Int] = [:]
    private var linkedAt: [UUID: Date] = [:]                 // when we last opened a link to a phone

    private var identity: Identity
    private var central: CBCentralManager?
    private var peripheralManager: CBPeripheralManager?
    private var links: [UUID: Link] = [:]
    private var subscribers: [UUID: CBCentral] = [:]
    private var notifyCharacteristic: CBMutableCharacteristic?
    private var outgoing: [Outgoing] = []
    private var notifySeq: [UUID: UInt8] = [:]
    private var inRx: [UUID: Reassembler] = [:]              // big packets written to us in fragments, per phone
    private var timer: Timer?
    private var rssiTick = 0

    init(id: String, name: String, publicKey: Data) {
        identity = Identity(id: id, name: name, pk: publicKey.base64EncodedString())
        super.init()
    }

    func start() {
        guard central == nil else { return }
        NLog.i("ble", "start: advertising + scanning, my id \(NLog.s(identity.id))")
        // No iOS Bluetooth alert by itself when Bluetooth is off: the Nearby card says it is off, and its Turn on Bluetooth
        // button shows iOS's alert on purpose (`BluetoothPowerAlert`), whose Settings button goes straight to Bluetooth.
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionRestoreIdentifierKey: Self.centralRestoreID,
                                                                         CBCentralManagerOptionShowPowerAlertKey: false])
        peripheralManager = CBPeripheralManager(delegate: self, queue: .main, options: [CBPeripheralManagerOptionRestoreIdentifierKey: Self.peripheralRestoreID,
                                                                                        CBPeripheralManagerOptionShowPowerAlertKey: false])
        // Reading signal strength keeps the radio busy: every 6 s, or every 30 s when saving battery.
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.rssiTick += 1
            self.dropStalledLinks()
            self.dutyCycleScan()
            if self.rssiTick % 30 == 0 { self.rotate() }
            // Full: restart the scan every 30 s so phones around us are heard again with a fresh signal strength.
            if self.rssiTick % 10 == 5, self.links.count >= Self.maxOut, self.scanning, !self.saving { self.central?.stopScan(); self.scanning = false; self.startScan() }
            guard self.rssiTick % (self.saving ? 10 : 2) == 0 else { return }
            self.links.values.forEach { if $0.peripheral.state == .connected, $0.announced { $0.peripheral.readRSSI() } }
        }
    }

    /// Battery saver (or the iPhone's Low Power Mode): scan less. Advertising stays on, so others can still find us.
    var saver = false
    /// The timer runs on the main queue, where the battery level can be read.
    private var saving: Bool {
        saver || ProcessInfo.processInfo.isLowPowerModeEnabled || MainActor.assumeIsolated { PowerMode.batteryLow }
    }
    private(set) var scanning = false
    private(set) var advertising = false   // the connection check shows "Your phone is visible to others"

    /// While saving and already connected to someone, scan 3 s out of every 9 s. With no one connected, scan all the
    /// time, so a phone that comes close is found as quickly as without the saver.
    private func dutyCycleScan() {
        guard let c = central, c.state == .poweredOn else { return }
        let connected = links.values.contains { $0.announced }
        let want = !saving || !connected || rssiTick % 3 == 0
        if want && !scanning { startScan() }
        else if !want && scanning { c.stopScan(); scanning = false }
    }

    /// CoreBluetooth never times out a connection attempt, and a phone without our service stays connected for nothing.
    /// A link that has not become a neighbour within 20 s is closed, so the phone can be found and tried again.
    private func dropStalledLinks() {
        for l in links.values where !l.announced && Date().timeIntervalSince(l.since) > 20 {
            NLog.i("ble", "giving up on \(NLog.l("out:\(l.peripheral.identifier.uuidString)")) after 20 s (\(l.peripheral.state == .connected ? "no Nearsend identity" : "not connected"))")
            if l.peripheral.state == .disconnected { drop(l.peripheral) } else { central?.cancelPeripheralConnection(l.peripheral) }
        }
    }

    func stop() {
        NLog.i("ble", "stop")
        timer?.invalidate(); timer = nil
        central?.stopScan(); scanning = false
        links.values.forEach { central?.cancelPeripheralConnection($0.peripheral) }
        for (id, l) in links { l.writes.forEach { $0(false) }; if l.announced { onLost?("out:\(id.uuidString)") } }
        links.removeAll(); around.removeAll(); linkRSSI.removeAll()
        for id in subscribers.keys { onLost?("in:\(id.uuidString)") }
        subscribers.removeAll(); notifySeq.removeAll(); inRx.removeAll()
        outgoing.forEach { $0.done(false) }; outgoing.removeAll()
        peripheralManager?.stopAdvertising(); advertising = false
        peripheralManager?.removeAllServices()
        central = nil; peripheralManager = nil; notifyCharacteristic = nil
    }

    func setName(_ name: String) {
        identity = Identity(id: identity.id, name: name, pk: identity.pk)
        guard let pm = peripheralManager, pm.state == .poweredOn else { return }
        pm.stopAdvertising(); pm.removeAllServices(); addService()
    }

    /// Sends one packet to a neighbour over "out:" (write) or "in:" (notify). `done(true)` once it was handed over / acknowledged.
    func write(link: String, data: Data, done: @escaping (Bool) -> Void) {
        if link.hasPrefix("out:"), let uuid = UUID(uuidString: String(link.dropFirst(4))),
           let l = links[uuid], let ch = l.messageChar, l.peripheral.state == .connected {
            // One write holds at most 512 bytes: bigger packets (photo and voice chunks) go as fragments.
            // Texts and receipts (one write) keep waiting for a reply; packets that need fragments go fast when the phone
            // allows it (versions before 1.0.3 do not), cut to the size a write without response can carry.
            let fast = ch.properties.contains(.writeWithoutResponse)
                && data.count > l.peripheral.maximumWriteValueLength(for: .withResponse)
            let maxLen = l.peripheral.maximumWriteValueLength(for: fast ? .withoutResponse : .withResponse)
            let pieces = WriteFraming.writes(data, seq: l.writeSeq, max: maxLen)
            guard !pieces.isEmpty else { done(false); return }
            if pieces.count > 1 { l.writeSeq = WriteFraming.next(l.writeSeq) }
            if fast, pieces.count > 1 {
                l.fast.append((pieces, done))
                pumpFast(l)
                return
            }
            final class Once { var reported = false }
            let once = Once()
            for (i, piece) in pieces.enumerated() {
                let last = i == pieces.count - 1
                l.writes.append { ok in
                    guard !once.reported else { return }
                    if !ok || last { once.reported = true; done(ok) }   // first failure, or the last piece acknowledged
                }
                l.peripheral.writeValue(piece, for: ch, type: .withResponse)
            }
        } else if link.hasPrefix("in:"), let uuid = UUID(uuidString: String(link.dropFirst(3))),
                  let c = subscribers[uuid], notifyCharacteristic != nil {
            let seq = notifySeq[uuid, default: 0]; notifySeq[uuid] = seq &+ 1
            let frags = Framing.fragments(data, seq: seq, payload: max(1, c.maximumUpdateValueLength - 3))
            guard !frags.isEmpty else { done(false); return }
            outgoing.append(Outgoing(centralID: uuid, frags: frags, done: done))
            pumpNotify()
        } else {
            NLog.i("ble", "write refused: no such link \(NLog.l(link))")
            done(false)
        }
    }

    /// Sends queued fragments; when iOS's transmit queue is full it resumes in `peripheralManagerIsReady`.
    private func pumpNotify() {
        guard let pm = peripheralManager, let ch = notifyCharacteristic else { return }
        while !outgoing.isEmpty {
            guard let c = subscribers[outgoing[0].centralID] else { outgoing.removeFirst().done(false); continue }
            while !outgoing[0].frags.isEmpty {
                if pm.updateValue(outgoing[0].frags[0], for: ch, onSubscribedCentrals: [c]) { outgoing[0].frags.removeFirst() } else { return }
            }
            outgoing.removeFirst().done(true)
        }
    }

    private func addService() {
        let idChar = CBMutableCharacteristic(type: Self.identityChar, properties: [.read], value: try? JSONEncoder().encode(identity), permissions: [.readable])
        let msgChar = CBMutableCharacteristic(type: Self.messageChar, properties: [.write, .writeWithoutResponse], value: nil, permissions: [.writeable])
        let nChar = CBMutableCharacteristic(type: Self.notifyChar, properties: [.notify], value: nil, permissions: [.readable])
        notifyCharacteristic = nChar
        let svc = CBMutableService(type: Self.service, primary: true)
        svc.characteristics = [idChar, msgChar, nChar]
        peripheralManager?.add(svc)
    }

    private func startScan() {
        guard let c = central, c.state == .poweredOn else { return }
        c.scanForPeripherals(withServices: [Self.service], options: nil); scanning = true
    }

    /// A link becomes a neighbour once we have subscribed to its notifications AND read its identity.
    private func maybeAnnounce(_ p: CBPeripheral) {
        guard let l = links[p.identifier], !l.announced, l.notifyReady, let id = l.identity,
              let pk = Data(base64Encoded: id.pk), pk.count == 32, id.id != identity.id else { return }
        l.announced = true
        NLog.i("ble", "link ready out:\(NLog.s(id.id)) \(NLog.l("out:\(p.identifier.uuidString)")) (notifications on, identity read)")
        onNeighbor?("out:\(p.identifier.uuidString)", id.id, id.name, pk)
        p.readRSSI()
    }

    private func stateName(_ s: CBManagerState) -> String {
        switch s {
        case .poweredOn: "ready"
        case .poweredOff: "off"
        case .unauthorized: "unauthorized"
        case .unsupported: "unsupported"
        default: "starting"
        }
    }
}

extension BLETransport: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        NLog.i("ble", "central state: \(stateName(c.state))")
        onState?(stateName(c.state))
        if c.state == .poweredOn { startScan() } else { scanning = false; dropAllLinks() }
    }

    /// Called first after a background relaunch: re-adopt the connections iOS kept alive for us and re-read their identities.
    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for p in restored where links[p.identifier] == nil {
            links[p.identifier] = Link(p)
            p.delegate = self
            switch p.state {
            case .connected: p.discoverServices([Self.service])
            case .disconnected: c.connect(p)
            default: break      // still connecting; iOS will report the result
            }
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard links[p.identifier] == nil else { return }
        let r = RSSI.intValue == 127 ? -100 : RSSI.intValue      // 127: not available
        guard links.count < Self.maxOut else { around[p.identifier] = Heard(p: p, rssi: r, at: Date()); return }  // full: maybe later
        NLog.i("ble", "found \(NLog.l("out:\(p.identifier.uuidString)")) rssi=\(r), connecting")
        open(p)
    }

    private func open(_ p: CBPeripheral) {
        around.removeValue(forKey: p.identifier)
        linkedAt[p.identifier] = Date()
        links[p.identifier] = Link(p)
        p.delegate = self
        central?.connect(p)
    }

    /// Full and someone new is around: swap our weakest link (never a contact's; links that are doubled by a connection
    /// the other way go first) for the phone we have not linked to for longest, or a much stronger one.
    private func rotate() {
        guard let c = central, c.state == .poweredOn, links.count >= Self.maxOut else { return }
        let t = Date()
        around = around.filter { t.timeIntervalSince($0.value.at) < 60 && links[$0.key] == nil }
        linkedAt = linkedAt.filter { t.timeIntervalSince($0.value) < 3600 }
        func isNew(_ id: UUID) -> Bool { linkedAt[id].map { t.timeIntervalSince($0) > 600 } ?? true }
        guard let cand = around.values.max(by: { (isNew($0.p.identifier) ? 1 : 0, $0.rssi) < (isNew($1.p.identifier) ? 1 : 0, $1.rssi) }) else { return }
        let name = { (l: Link) in "out:\(l.peripheral.identifier.uuidString)" }
        let swappable = links.values.filter { $0.announced && t.timeIntervalSince($0.since) > 60 && !(keep?(name($0)) ?? false) }
        guard let weakest = swappable.min(by: {
            ((redundant?(name($0)) ?? false) ? 0 : 1, linkRSSI[$0.peripheral.identifier] ?? -100) <
            ((redundant?(name($1)) ?? false) ? 0 : 1, linkRSSI[$1.peripheral.identifier] ?? -100)
        }) else { return }
        let weakRSSI = linkRSSI[weakest.peripheral.identifier] ?? -100
        guard isNew(cand.p.identifier) || cand.rssi > weakRSSI + 6 else { return }
        NLog.i("ble", "crowd: swapping \(NLog.l(name(weakest))) (rssi \(weakRSSI)) for \(NLog.l("out:\(cand.p.identifier.uuidString)")) (rssi \(cand.rssi))")
        c.cancelPeripheralConnection(weakest.peripheral)
        open(cand.p)
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        NLog.i("ble", "connected \(NLog.l("out:\(p.identifier.uuidString)")), discovering services")
        p.discoverServices([Self.service])
    }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        NLog.i("ble", "connect FAILED \(NLog.l("out:\(p.identifier.uuidString)")): \(error?.localizedDescription ?? "no error")")
        drop(p)
    }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        NLog.i("ble", "disconnected \(NLog.l("out:\(p.identifier.uuidString)")): \(error?.localizedDescription ?? "clean")")
        drop(p)
    }

    /// Writes queued fast pieces while iOS has room; a packet is reported sent once its last piece is handed over.
    private func pumpFast(_ l: Link) {
        guard let ch = l.messageChar else { return }
        while let first = l.fast.first, l.peripheral.state == .connected {
            guard l.peripheral.canSendWriteWithoutResponse else { return }   // peripheralIsReady(...) calls us again
            l.peripheral.writeValue(first.pieces[0], for: ch, type: .withoutResponse)
            if first.pieces.count == 1 { l.fast.removeFirst(); first.done(true) }
            else { l.fast[0].pieces.removeFirst() }
        }
    }

    private func drop(_ p: CBPeripheral) {
        guard let l = links.removeValue(forKey: p.identifier) else { return }
        linkRSSI.removeValue(forKey: p.identifier)
        l.writes.forEach { $0(false) }
        l.fast.forEach { $0.done(false) }
        if l.announced { onLost?("out:\(p.identifier.uuidString)") }
        // Re-report the phone if it comes back into range.
        central?.stopScan(); startScan()
    }
}

extension BLETransport: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard let svc = p.services?.first(where: { $0.uuid == Self.service }) else {
            NLog.i("ble", "\(NLog.l("out:\(p.identifier.uuidString)")) has no Nearsend service: \(error?.localizedDescription ?? "not offered")"); return
        }
        p.discoverCharacteristics([Self.identityChar, Self.messageChar, Self.notifyChar], for: svc)
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let link = links[p.identifier] else { return }
        for ch in service.characteristics ?? [] {
            if ch.uuid == Self.messageChar { link.messageChar = ch }
            if ch.uuid == Self.notifyChar { link.notifyChar = ch }
            if ch.uuid == Self.identityChar { link.identityChar = ch }
        }
        if let n = link.notifyChar { p.setNotifyValue(true, for: n) } else { link.notifyReady = true }   // older peers have no notify characteristic
        if let ic = link.identityChar { p.readValue(for: ic) }
    }

    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor ch: CBCharacteristic, error: Error?) {
        guard let link = links[p.identifier] else { return }
        link.notifyReady = true
        maybeAnnounce(p)
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let link = links[p.identifier], let data = ch.value else { return }
        if ch.uuid == Self.identityChar {
            link.identity = try? JSONDecoder().decode(Identity.self, from: data)
            maybeAnnounce(p)
        } else if ch.uuid == Self.notifyChar, let packet = link.rx.add(data) {
            onPacket?(packet, "out:\(p.identifier.uuidString)")
        }
    }

    func peripheral(_ p: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard error == nil, links[p.identifier]?.announced == true else { return }
        linkRSSI[p.identifier] = RSSI.intValue
        onRSSI?("out:\(p.identifier.uuidString)", RSSI.intValue)
    }

    func peripheralIsReady(toSendWriteWithoutResponse p: CBPeripheral) {
        if let l = links[p.identifier] { pumpFast(l) }
    }

    func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
        guard let link = links[p.identifier], !link.writes.isEmpty else { return }
        if let error { NLog.i("ble", "write to \(NLog.l("out:\(p.identifier.uuidString)")) failed: \(error.localizedDescription)") }
        link.writes.removeFirst()(error == nil)
    }
}

extension BLETransport: CBPeripheralManagerDelegate {
    /// iOS may hand back the service we had published before termination. We always rebuild it (below) so the identity
    /// it serves matches the current nickname and we never publish the service twice.
    func peripheralManager(_ pm: CBPeripheralManager, willRestoreState dict: [String: Any]) {}

    /// Bluetooth went off (or "new connections" off in Control Centre): iOS does not always report each disconnect, so
    /// forget every connection now. Otherwise people stay listed as in range with Bluetooth off.
    private func dropAllLinks() {
        for (id, l) in links { l.writes.forEach { $0(false) }; if l.announced { onLost?("out:\(id.uuidString)") } }
        links.removeAll(); around.removeAll(); linkRSSI.removeAll()
        for id in subscribers.keys { onLost?("in:\(id.uuidString)") }
        subscribers.removeAll(); notifySeq.removeAll(); inRx.removeAll()
        outgoing.forEach { $0.done(false) }; outgoing.removeAll()
    }

    func peripheralManagerDidUpdateState(_ pm: CBPeripheralManager) {
        NLog.i("ble", "peripheral state: \(pm.state == .poweredOn ? "ready" : "not ready")")
        guard pm.state == .poweredOn else { advertising = false; return }
        pm.stopAdvertising(); advertising = false; pm.removeAllServices()
        addService()
    }

    func peripheralManager(_ pm: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        guard error == nil else { NLog.i("ble", "adding the GATT service FAILED: \(error?.localizedDescription ?? "")"); return }
        pm.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [Self.service]])
    }

    func peripheralManagerDidStartAdvertising(_ pm: CBPeripheralManager, error: Error?) {
        advertising = error == nil
        if let error { NLog.i("ble", "advertising FAILED: \(error.localizedDescription)") } else { NLog.i("ble", "advertising started") }
    }

    func peripheralManager(_ pm: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        if characteristic.uuid == Self.notifyChar {
            subscribers[central.identifier] = central
            NLog.i("ble", "subscriber joined \(NLog.l("in:\(central.identifier.uuidString)")) (max \(central.maximumUpdateValueLength) bytes per notify)")
        }
    }

    func peripheralManager(_ pm: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        guard characteristic.uuid == Self.notifyChar, subscribers.removeValue(forKey: central.identifier) != nil else { return }
        notifySeq.removeValue(forKey: central.identifier); inRx.removeValue(forKey: central.identifier)
        NLog.i("ble", "subscriber left \(NLog.l("in:\(central.identifier.uuidString)"))")
        onLost?("in:\(central.identifier.uuidString)")
        pumpNotify()
    }

    func peripheralManagerIsReady(toUpdateSubscribers pm: CBPeripheralManager) { pumpNotify() }

    func peripheralManager(_ pm: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for r in requests where r.characteristic.uuid == Self.messageChar {
            guard let data = r.value else { continue }
            let link = "in:\(r.central.identifier.uuidString)"
            if WriteFraming.isFragment(data) {
                var rx = inRx[r.central.identifier] ?? Reassembler()
                if let packet = rx.add(data) { onPacket?(packet, link) }
                inRx[r.central.identifier] = rx
            } else {
                onPacket?(data, link)
            }
        }
        if let first = requests.first { pm.respond(to: first, withResult: .success) }
    }
}

/// "Turn on Bluetooth" buttons: shows iOS's own Bluetooth alert, whose Settings button opens Settings › Bluetooth (apps
/// cannot open that page or switch Bluetooth on themselves). A short-lived manager asks for it each time, so it shows
/// again on every tap. On a Mac the buttons show our own tip instead (menu bar Control Center).
enum BluetoothPowerAlert {
    private static var manager: CBCentralManager?
    static func show() {
        manager = CBCentralManager(delegate: nil, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: true])
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { manager = nil }
    }
}
