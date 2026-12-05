import AudioToolbox
import CoreBluetooth
import CoreLocation
import Foundation
import Security
import UIKit
import UserNotifications

/// Stores the device's private key in the Keychain. Wiping it gives the phone a brand-new identity.
/// A new identity is made only when there is no key at all (`errSecItemNotFound`). Any other Keychain error, such as a
/// locked phone (`errSecInteractionNotAllowed`), throws, so the caller waits and retries instead of losing the identity.
enum KeyStore {
    struct Failure: Error { let status: OSStatus }
    private static let service = "app.nearsend.chat"
    private static let account = "identity-sk"
    private static var identity: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    /// The stored key; nil when there is none. Throws on any other Keychain error.
    private static func read() throws -> Data? {
        var q = identity
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        switch SecItemCopyMatching(q as CFDictionary, &out) {
        case errSecSuccess: return out as? Data
        case errSecItemNotFound: return nil
        case let status: throw Failure(status: status)
        }
    }

    /// Add, or update the existing item (never delete-then-add, which loses the key if the add fails).
    private static func save(_ key: Data) throws {
        var add = identity
        add[kSecValueData as String] = key
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        switch SecItemAdd(add as CFDictionary, nil) {
        case errSecSuccess: return
        case errSecDuplicateItem:
            let status = SecItemUpdate(identity as CFDictionary, [kSecValueData as String: key] as CFDictionary)
            guard status == errSecSuccess else { throw Failure(status: status) }
        case let status: throw Failure(status: status)
        }
    }

    static func loadOrCreate() throws -> MeshCrypto {
        if let data = try read() {
            if let c = try? MeshCrypto(privateKeyData: data) { return c }
            NLog.i("app", "stored identity key is damaged: making a new one")
        }
        let c = MeshCrypto()
        try save(c.privateKeyData)
        return c
    }

    static func wipe() {
        let status = SecItemDelete(identity as CFDictionary)
        if status != errSecSuccess && status != errSecItemNotFound { NLog.i("app", "keychain delete failed: \(status)") }
    }

    /// For "Move to another phone": the private key goes into the password-encrypted transfer file.
    static func exportKey() -> Data? { try? read() }

    /// Restoring a transfer file: this phone takes over the identity it carries.
    static func replace(with key: Data) throws {
        _ = try MeshCrypto(privateKeyData: key)   // refuse anything that is not a valid key
        try save(key)
    }
}

/// Local notifications for messages that arrive while the app is not on screen, plus small haptics.
enum Notifier {
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    static func notify(title: String, body: String) {
        guard UIApplication.shared.applicationState != .active else { return }
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = UNNotificationSound(named: UNNotificationSoundName("nearsend_hop.caf"))
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    /// Someone nearby sent SOS: shown even with the app open (see AppDelegate), vibrates, and opens the SOS tab when tapped.
    static func alarm(title: String, body: String) {
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body; c.sound = UNNotificationSound(named: UNNotificationSoundName("nearsend_sos.caf"))
        c.userInfo = ["tab": 3]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "sos-" + title, content: c, trigger: nil))
    }

    /// A new message with the app open, like WhatsApp: in the chat that is open, a soft "pop" (conversation tone) and a
    /// light tap; anywhere else in the app, Nearsend's "hop" sound and a tap. In the background the notification plays
    /// the sound instead. All sounds follow the ring/silent switch.
    static func incoming(inOpenChat: Bool, tones: Bool) {
        guard UIApplication.shared.applicationState == .active else { return }
        if inOpenChat {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if tones, let id = inSound { AudioServicesPlaySystemSound(id) }
        } else {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if let id = hopSound { AudioServicesPlaySystemSound(id) }
        }
    }
    /// Our own message leaves the open chat: a short soft "whoosh" (conversation tone).
    static func sent(tones: Bool) {
        guard tones, UIApplication.shared.applicationState == .active, let id = outSound else { return }
        AudioServicesPlaySystemSound(id)
    }
    private static let inSound = sound("nearsend_in")
    private static let outSound = sound("nearsend_out")
    private static func sound(_ name: String) -> SystemSoundID? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "caf") else { return nil }
        var id: SystemSoundID = 0
        return AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr ? id : nil
    }
    /// Nearsend's own sounds (Resources): "hop" for messages, a faster, longer version for SOS alarms.
    private static let hopSound: SystemSoundID? = {
        guard let url = Bundle.main.url(forResource: "nearsend_hop", withExtension: "caf") else { return nil }
        var id: SystemSoundID = 0
        return AudioServicesCreateSystemSoundID(url as CFURL, &id) == noErr ? id : nil
    }()
    static func peerHaptic() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
}

/// Location for SOS, location pins and Find my friend. Updates arrive on the main thread.
final class LocationFeed: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    var onUpdate: ((CLLocation) -> Void)?
    var onStatus: ((CLAuthorizationStatus) -> Void)?
    var onHeading: ((Double) -> Void)?       // degrees from north, for the Find my friend compass

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var status: CLAuthorizationStatus { manager.authorizationStatus }
    func request() { manager.requestWhenInUseAuthorization() }
    func start() { manager.startUpdatingLocation() }
    func stop() { manager.stopUpdatingLocation() }

    /// The compass: only while the Find my friend screen is open.
    func startHeading() { guard CLLocationManager.headingAvailable() else { return }; manager.headingFilter = 2; manager.startUpdatingHeading() }
    func stopHeading() { manager.stopUpdatingHeading() }

    /// While you share your live location the position keeps coming with the app in the background, and iOS shows its
    /// blue location indicator so you always know (needs the "location" background mode; When In Use is enough).
    func keepInBackground(_ on: Bool) {
        manager.allowsBackgroundLocationUpdates = on
        manager.showsBackgroundLocationIndicator = on
        manager.pausesLocationUpdatesAutomatically = !on
        // While sharing: the finest position iOS gives (GPS with the motion sensors, about 5 m outdoors).
        manager.desiredAccuracy = on ? kCLLocationAccuracyBestForNavigation : kCLLocationAccuracyBest
        manager.activityType = on ? .otherNavigation : .other
    }

    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        onHeading?(h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading)
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) { if let l = locations.last { onUpdate?(l) } }
    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) { onStatus?(m.authorizationStatus) }
}

/// Shows iOS's own Bluetooth alert again on request ("Turn on Bluetooth" buttons): a short-lived manager that asks for it.
/// Its Settings button is the only way into Settings › Bluetooth: apps cannot open that page or switch Bluetooth on.
enum BluetoothPowerAlert {
    private static var manager: CBCentralManager?
    static func show() {
        manager = CBCentralManager(delegate: nil, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: true])
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { manager = nil }
    }
}

/// iOS's own "Turn On Location Services" alert, shown on request: asking for a position while Location Services is off
/// makes iOS show it, and its Settings button leads to Settings › Privacy & Security › Location Services.
enum LocationServicesAlert {
    private static var manager: CLLocationManager?
    static func show() {
        let m = CLLocationManager()
        manager = m
        m.startUpdatingLocation()
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { m.stopUpdatingLocation(); manager = nil }
    }
}

enum SystemSettings {
    static func open() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}
