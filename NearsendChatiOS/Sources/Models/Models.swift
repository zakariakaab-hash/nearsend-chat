import Foundation

struct Peer: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var hops: Int          // 1 = direct BLE link, >1 = relayed through other phones
    var rssi: Int          // dBm, used for radar distance
    var verified: Bool = false
    var fingerprint: String = ""
    var via: String? = nil      // relayed peers: the neighbour their announcement came through (network view)
    var avatar: String? = nil   // the emoji and colour they chose, see Avatars
    /// Their name and picture came in an announcement signed with the signing key we already had for them. Unsigned
    /// ones (older apps, or someone copying their public key) never rename a saved contact.
    var nameConfirmed: Bool? = nil

    /// What to draw: their own picture, else a stable one made from their id. Groups and the Nearby channel keep their letter.
    var shownAvatar: String? {
        if avatar != nil || id.hasPrefix("g:") || id == publicChannelID { return avatar }
        return Avatars.fallback(for: id)
    }
}

/// Profile "pictures" are an emoji plus one of a few colours, written "<emoji>|<colour index>" (PROTOCOL.md section 10).
/// Same list, same order as the Android app. Anything that is not exactly one of ours is ignored on receipt.
enum Avatars {
    static let emojis: [String] = [
        "\u{1F600}", "\u{1F60E}", "\u{1F920}", "\u{1F973}", "\u{1F63A}", "\u{1F436}",
        "\u{1F98A}", "\u{1F43C}", "\u{1F438}", "\u{1F984}", "\u{1F419}", "\u{1F98B}",
        "\u{1F335}", "\u{1F33B}", "\u{1F340}", "\u{2B50}", "\u{1F525}", "\u{26A1}",
        "\u{1F308}", "\u{1F355}", "\u{1F3B8}", "\u{26BD}", "\u{1F680}", "\u{1F9ED}",
        "\u{26FA}", "\u{1F3A7}", "\u{1F4F7}", "\u{1F3C4}", "\u{1F6B2}", "\u{1F30A}",
    ]
    static let colors = 8

    static func encode(_ emoji: String, _ color: Int) -> String { "\(emoji)|\(color)" }

    /// (emoji, colour) when `s` is exactly one of our emojis and a known colour, else nil.
    static func parse(_ s: String?) -> (emoji: String, color: Int)? {
        guard let s, let bar = s.lastIndex(of: "|") else { return nil }
        let emoji = String(s[s.startIndex..<bar])
        guard !emoji.isEmpty, let color = Int(String(s[s.index(after: bar)...])),
              emojis.contains(emoji), (0..<colors).contains(color) else { return nil }
        return (emoji, color)
    }

    /// `s` itself when it is a valid avatar, otherwise nil.
    static func valid(_ s: String?) -> String? { parse(s) != nil ? s : nil }

    /// A stable picture for someone who sent none (older versions): the same id always gets the same emoji and colour,
    /// and different ids are spread over all 240 combinations. Only shown here, never sent.
    static func fallback(for id: String) -> String {
        var h: UInt64 = 0xcbf29ce484222325                       // FNV-1a, stable across launches (unlike hashValue)
        for b in id.utf8 { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        return encode(emojis[Int(h % UInt64(emojis.count))], Int((h / UInt64(emojis.count)) % UInt64(colors)))
    }

    /// A random picture for a new user, avoiding the emojis already used by people around when possible.
    static func random(avoiding used: Set<String>) -> String {
        let taken = Set(used.compactMap { parse($0)?.emoji })
        let free = emojis.filter { !taken.contains($0) }
        return encode((free.isEmpty ? emojis : free).randomElement()!, Int.random(in: 0..<colors))
    }
}

enum DeliveryState: String, Codable { case sending, sent, relayed, delivered, read, failed }

struct Message: Identifiable, Hashable, Codable {
    var id: String = UUID().uuidString
    var text: String
    var date: Date
    var mine: Bool
    var state: DeliveryState = .delivered
    var hops: Int = 1
    var sender: String? = nil      // shown on public-channel and group messages
    var photo: String? = nil       // id of a photo kept on this phone (the message shows the picture, text is empty)
    var senderID: String? = nil    // who sent a public-channel or group message, so they can be blocked
    var deliveredAt: Date? = nil   // our messages: when the delivery receipt arrived (shown under Info)
    var readAt: Date? = nil        // our messages: when the read receipt arrived
    var readSent: Bool? = nil      // their messages: we already told them we read it
    var voice: Bool? = nil         // `photo` holds a voice note (AAC in .m4a), not a picture; it travels the same way
    var file: String? = nil        // `photo` holds a document with this name (wrapped by `DocumentFile`), not a picture
    var signed: Bool? = nil        // Nearby channel: the sender's signature checked out (PROTOCOL.md section 12)
    var isVoice: Bool { voice == true }
    var isDocument: Bool { file != nil }
}

/// Documents travel like photos (PROTOCOL.md section 11.2), wrapped so the receiver knows the name:
/// "NSDOC1", one byte with the name's UTF-8 length, the name, then the file. Up to `maxBytes`, so the sealed copy fits
/// the photo limit (90 chunks of 700 bytes).
enum DocumentFile {
    static let magic = Data("NSDOC1".utf8)
    static let maxBytes = 62_000

    static func wrap(name: String, bytes: Data) -> Data? {
        guard !bytes.isEmpty, bytes.count <= maxBytes else { return nil }
        var n = Data(clean(name).utf8)
        while n.count > 120 { n = Data(String(decoding: n.dropLast(), as: UTF8.self).utf8) }
        var out = magic; out.append(UInt8(n.count)); out.append(n); out.append(bytes)
        return out
    }

    static func isDocument(_ d: Data) -> Bool { d.count > magic.count + 1 && d.prefix(magic.count) == magic }

    static func unwrap(_ d: Data) -> (name: String, bytes: Data)? {
        guard isDocument(d) else { return nil }
        let len = Int(d[d.startIndex + magic.count]), start = d.startIndex + magic.count + 1
        guard start + len <= d.endIndex else { return nil }
        let name = clean(String(decoding: d[start..<(start + len)], as: UTF8.self))
        return (name.isEmpty ? "Document" : name, Data(d[(start + len)...]))
    }

    /// A name that is safe as a file name: no folders, no hidden files, no control characters.
    static func clean(_ name: String) -> String {
        let last = name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        let kept = last.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }
        var s = String(String.UnicodeScalarView(kept)).trimmingCharacters(in: .whitespaces)
        while s.hasPrefix(".") { s.removeFirst() }
        return s
    }
}

/// Voice notes are sent like photos (PROTOCOL.md section 11): the receiver tells them apart by the MPEG-4 "ftyp" box.
enum VoiceNote {
    static let maxSeconds: TimeInterval = 12
    static func looksLikeAudio(_ d: Data) -> Bool { d.count > 12 && d.subdata(in: 4..<8) == Data("ftyp".utf8) }

    /// Drops the empty "free" padding Apple's writer puts before the audio (about 23 KB, more than the sound itself) and moves
    /// the sample offsets ("stco") back by the same amount. Returns the input unchanged when the layout is not the expected one.
    static func stripPadding(_ d: Data) -> Data {
        let b = [UInt8](d)
        func u32(_ i: Int) -> Int { i + 4 <= b.count ? Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3]) : 0 }
        func type(_ i: Int) -> String { i + 8 <= b.count ? String(bytes: b[(i + 4)..<(i + 8)], encoding: .ascii) ?? "" : "" }
        var atoms: [(type: String, start: Int, size: Int)] = []
        var i = 0
        while i + 8 <= b.count { let n = u32(i); guard n >= 8, i + n <= b.count else { return d }; atoms.append((type(i), i, n)); i += n }
        guard let free = atoms.first(where: { $0.type == "free" }), let mdat = atoms.first(where: { $0.type == "mdat" }),
              let moov = atoms.first(where: { $0.type == "moov" }), free.start < mdat.start, moov.start < free.start else { return d }
        var out = b
        // Every stco inside moov: version/flags (4), count (4), then 32-bit offsets.
        var j = moov.start + 8
        var patched = 0
        while j + 8 <= moov.start + moov.size {
            if type(j) == "stco" {
                let count = u32(j + 12)
                for k in 0..<count {
                    let at = j + 16 + k * 4
                    let v = u32(at) - free.size
                    guard v >= 0 else { return d }
                    out[at] = UInt8(v >> 24 & 0xFF); out[at + 1] = UInt8(v >> 16 & 0xFF); out[at + 2] = UInt8(v >> 8 & 0xFF); out[at + 3] = UInt8(v & 0xFF)
                }
                patched += 1
            }
            if type(j) == "co64" { return d }
            j += 1
        }
        guard patched > 0 else { return d }
        out.removeSubrange(free.start..<(free.start + free.size))
        return Data(out)
    }
}

/// A public announcement, kept by phones nearby until `exp`.
struct Post: Identifiable, Hashable {
    var id: String
    var from: String
    var name: String
    var text: String
    var exp: Date
    var mine: Bool
    var hops: Int = 1
    var signed = false             // the sender's signature checked out
}

/// Someone in a group (the creator included).
struct Member: Codable, Hashable { var id: String; var name: String }

struct Conversation: Identifiable, Codable {
    let id: String
    var peer: Peer
    var messages: [Message]
    var unread: Int = 0
    var members: [Member]? = nil   // groups only (ids start with "g:")
    // Local settings for this chat, never sent. Optional so chats saved by older versions still decode.
    var pinnedAt: Date? = nil          // pinned to the top of the list (newest pin first)
    var muted: Bool? = nil             // no notifications
    var locked: Bool? = nil            // Face ID / passcode to open, text hidden in the list and in notifications
    var favorite: Bool? = nil          // shown under the Favourites filter
    var pinnedMessage: String? = nil   // id of the message shown at the top of the chat
    var request: Bool? = nil           // a stranger wrote first ("Messages from strangers: Ask me"): accept or block
    var last: Message? { messages.last }
    var isGroup: Bool { members != nil }
    var isPinned: Bool { pinnedAt != nil }
    var isMuted: Bool { muted == true }
    var isLocked: Bool { locked == true }
    var isFavorite: Bool { favorite == true }
    var isRequest: Bool { request == true }
}

/// Replies are sent as plain text with a first line "↪ name: quoted text", so every version (and Android) shows them;
/// this app draws that first line as a quote.
enum Reply {
    static let mark = "\u{21AA} "
    static func compose(quoting m: Message, from name: String, text: String) -> String {
        let q = (m.photo != nil ? (m.isVoice ? "\u{1F3A4}" : "\u{1F4F7}") : m.text.replacingOccurrences(of: "\n", with: " "))
        let short = q.count > 60 ? String(q.prefix(60)) + "\u{2026}" : q
        return mark + name + ": " + short + "\n" + text
    }
    /// (quote line, rest) when `text` starts with a reply line.
    static func split(_ text: String) -> (quote: String, body: String)? {
        guard text.hasPrefix(mark), let nl = text.firstIndex(of: "\n") else { return nil }
        return (String(text[text.index(text.startIndex, offsetBy: mark.count)..<nl]), String(text[text.index(after: nl)...]))
    }
}

/// "Send location" travels as "📍 <openstreetmap.org link>", which any phone (and the Android app) can open.
/// This app draws such a message as a map card that opens Apple Maps.
enum SharedLocation {
    static let prefix = "\u{1F4CD} https://www.openstreetmap.org/?"
    static func parse(_ text: String) -> (lat: Double, lon: Double)? {
        guard text.hasPrefix(prefix), !text.contains("\n"),
              let q = URLComponents(string: String(text.dropFirst(2)))?.queryItems,
              let lat = q.first(where: { $0.name == "mlat" })?.value.flatMap(Double.init),
              let lon = q.first(where: { $0.name == "mlon" })?.value.flatMap(Double.init),
              (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        return (lat, lon)
    }
}

/// An SOS alarm heard from someone nearby. Repeats of one alarm update the same entry.
/// Who sent a public message or SOS (PROTOCOL.md section 12): a verified contact whose signature checked out, or a sender
/// that could not be confirmed (unknown signing key, or an older app).
enum SenderCheck { case verified, unconfirmed }

struct SosAlert: Identifiable, Hashable {
    var alarm: String
    var from: String
    var name: String
    var note: String?
    var lat: Double?
    var lon: Double?
    var accuracy: Int?
    var hops: Int
    var date: Date
    var active = true
    var signed = false             // the sender's signature checked out; then only a signed "SOS ended" can end it
    var id: String { from + "|" + alarm }
}

/// The public "everyone nearby" channel lives in a conversation with this id.
let publicChannelID = "public"

// MARK: - Permissions

/// Where a permission stands, the same four states for every kind (Bluetooth, location, camera, microphone,
/// notifications). App code maps each framework's own status onto this, so one rule decides what to show.
enum PermissionStatus: Equatable { case notAsked, allowed, denied, restricted }

/// What to do before using a feature that needs a permission.
enum PermissionStep: Equatable {
    case proceed          // allowed: use it
    case askSystem        // never asked: iOS's own prompt straight away
    case openSettings     // refused: say so and offer the app's page in Settings
    case blocked          // restricted (Screen Time or a device profile): say so; the app's Settings page cannot change it

    static func step(_ s: PermissionStatus) -> PermissionStep {
        switch s {
        case .allowed: .proceed
        case .notAsked: .askSystem
        case .denied: .openSettings
        case .restricted: .blocked
        }
    }
}

// MARK: - Content filter

/// Hides offensive words in messages from other people until the reader taps to show them (App Store guideline 1.2).
/// Runs on this phone only: nothing is sent anywhere. Whole words after folding case, accents and common letter swaps
/// (sh1t, $hit), plus a few phrases; Chinese and Japanese entries match inside text, which has no spaces.
enum ContentFilter {
    private static let words: Set<String> = [
        // English
        "fuck", "fucking", "fucked", "fucker", "fuckers", "motherfucker", "fck", "fuk", "shit", "shitty", "bullshit", "bitch",
        "bitches", "bastard", "cunt", "cunts", "dick", "dickhead", "cock", "pussy", "asshole", "arsehole", "whore", "slut",
        "fag", "fags", "faggot", "nigger", "niggers", "nigga", "niggas", "retard", "retarded", "kike", "spic", "chink",
        "wetback", "tranny", "rape", "raped", "rapist", "kys", "twat", "wanker",
        // Swedish
        "fitta", "kuk", "horunge", "javla", "knulla", "neger", "mongo", "jakla",
        // Spanish
        "puta", "puto", "putas", "mierda", "cabron", "pendejo", "joder", "maricon", "gilipollas", "zorra", "hijueputa",
        // French
        "putain", "merde", "connard", "connasse", "salope", "encule", "pute", "nique", "batard", "negro",
        // German
        "scheisse", "fotze", "hurensohn", "wichser", "arschloch", "schlampe", "missgeburt", "spast",
        // Portuguese
        "porra", "caralho", "merda", "foda", "fodase", "viado", "buceta", "arrombado",
        // Italian
        "cazzo", "vaffanculo", "stronzo", "puttana", "troia", "frocio", "coglione",
        // Turkish
        "amk", "orospu", "siktir", "yarrak", "pezevenk", "kahpe",
        // Russian
        "блять", "бля", "сука", "хуй", "пизда", "ебать", "пидор", "пидорас", "мудак", "нахуй", "уебок",
        // Arabic
        "كس", "شرموطة", "عاهرة", "زب", "منيوك", "قحبة", "خول",
    ]
    private static let phrases = ["kill yourself", "go die", "kill urself", "va te faire", "hijo de puta", "filho da puta",
                                  "figlio di puttana", "fils de pute", "ta mere", "du bist behindert"]
    private static let inside = ["操你", "傻逼", "妈的", "贱人", "婊子", "他妈", "死ね", "くたばれ", "ちんこ", "まんこ", "売春婦", "クソ野郎"]
    private static let swaps: [Character: Character] = ["0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s"]

    static func isOffensive(_ text: String) -> Bool {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ß", with: "ss")
        let swapped = String(folded.map { swaps[$0] ?? $0 })
        let tokens = swapped.split(whereSeparator: { !$0.isLetter }).map(String.init)
        if tokens.contains(where: words.contains) { return true }
        let spaced = " " + tokens.joined(separator: " ") + " "
        if phrases.contains(where: { spaced.contains(" " + $0 + " ") }) { return true }
        return inside.contains(where: { folded.contains($0) })
    }
}

/// Notifications are offered once the person has chatted (after their first sent message), never on first launch,
/// at most once per launch, and only while iOS has not asked yet.
enum NotificationOffer {
    static func shouldOffer(status: PermissionStatus, hasSentMessage: Bool, offeredThisLaunch: Bool) -> Bool {
        status == .notAsked && hasSentMessage && !offeredThisLaunch
    }
}

/// "Find my friend": a live position shared with one contact for a limited time (PROTOCOL.md section 15).
/// Sealed for that contact like a private message; the payload is "v1;lat;lon;accuracy;until" or "v1;stop".
struct LiveLocation: Equatable {
    var lat: Double, lon: Double, accuracy: Double
    var until: Date                         // when the sharing ends; the receiver forgets it then
    static let stop = "v1;stop"

    var payload: String {
        String(format: "v1;%.6f;%.6f;%.0f;%.0f", locale: Locale(identifier: "en_US_POSIX"), lat, lon, accuracy, until.timeIntervalSince1970)
    }

    /// nil for a stop, a damaged payload or impossible values. Sharing is capped at 2 hours from `now`.
    static func parse(_ s: String, now: Date = Date()) -> LiveLocation? {
        let f = s.split(separator: ";").map(String.init)
        guard f.count == 5, f[0] == "v1", let lat = Double(f[1]), let lon = Double(f[2]), let acc = Double(f[3]),
              let t = Double(f[4]), (-90...90).contains(lat), (-180...180).contains(lon), acc >= 0, acc < 10_000 else { return nil }
        let until = min(Date(timeIntervalSince1970: t), now.addingTimeInterval(2 * 3600))
        guard until > now else { return nil }
        return LiveLocation(lat: lat, lon: lon, accuracy: acc, until: until)
    }

    /// Metres between two points (haversine), and the direction from the first to the second in degrees from north.
    static func distanceAndBearing(fromLat a: Double, fromLon b: Double, toLat c: Double, toLon d: Double) -> (metres: Double, bearing: Double) {
        let r = 6_371_000.0, p1 = a * .pi / 180, p2 = c * .pi / 180, dp = (c - a) * .pi / 180, dl = (d - b) * .pi / 180
        let h = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        let dist = 2 * r * atan2(sqrt(h), sqrt(1 - h))
        let brg = (atan2(sin(dl) * cos(p2), cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
        return (dist, brg)
    }
}
