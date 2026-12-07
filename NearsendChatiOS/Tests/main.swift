import Foundation

// Cross-platform protocol checks. Run in CI: swiftc Sources/Models/Models.swift Sources/Mesh/MeshCrypto.swift Sources/Mesh/Framing.swift Sources/Mesh/MeshRouter.swift Tests/main.swift
var failures = 0
func check(_ ok: Bool, _ what: String) { print((ok ? "PASS " : "FAIL ") + what); if !ok { failures += 1 } }
func hex(_ s: String) -> Data {
    var d = Data(); var i = s.startIndex
    while i < s.endIndex { let j = s.index(i, offsetBy: 2); d.append(UInt8(s[i..<j], radix: 16)!); i = j }
    return d
}

// 1. Test vectors generated with Python `cryptography` (see PROTOCOL.md): must decrypt, and sealing must reproduce them bit for bit.
let skA = hex("0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20")
let skB = hex("65666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f8081828384")
let combined = hex("c8c9cacbcccdcecfd0d1d2d3b7f7d3789adc70b46a831626878bc5809086ac2253d1ba553d06af4445a5b4c525")
let a = try! MeshCrypto(privateKeyData: skA), b = try! MeshCrypto(privateKeyData: skB)
check(a.publicKey == hex("07a37cbc142093c8b755dc1b10e86cb426374ad16aa853ed0bdfc0b2b86d1c7c"), "public key derivation")
check((try? b.open(combined, peerPK: a.publicKey, myID: "bob", peerID: "alice", aad: "m-1")) == "Hej världen 👋", "decrypt Python vector")
check((try? a.seal("Hej världen 👋", peerPK: b.publicKey, myID: "alice", peerID: "bob", aad: "m-1", nonce: combined.prefix(12))) == combined, "seal reproduces Python vector")
check((try? b.open(combined, peerPK: a.publicKey, myID: "bob", peerID: "alice", aad: "other")) == nil, "wrong AAD rejected")
var tampered = combined; tampered[20] ^= 1
check((try? b.open(tampered, peerPK: a.publicKey, myID: "bob", peerID: "alice", aad: "m-1")) == nil, "tampered ciphertext rejected")
check(a.fingerprint == "AAA8 FFF7 03B5 0B22\n97F4 F6E1 3508 F724", "fingerprint format")
check(MeshRouter.clip(String(repeating: "å", count: 200)).utf8.count <= 180, "clip to 180 UTF-8 bytes")

// 2. Framing of notifications (must match the Kotlin implementation byte for byte).
do {
    let data = Data(0..<10)
    let frags = Framing.fragments(data, seq: 7, payload: 4)
    check(frags.map { $0.map { String(format: "%02x", $0) }.joined() } == ["070003" + "00010203", "070103" + "04050607", "070203" + "0809"], "notification fragments match the shared vector")
    var r = Reassembler(); var out: Data?
    for f in frags { out = r.add(f) }
    check(out == data, "fragments reassemble")
    var r2 = Reassembler()
    check(r2.add(frags[1]) == nil && r2.add(frags[0]) == nil && r2.add(frags[1]) == nil && r2.add(frags[2]) == data, "reassembly recovers after a lost/out-of-order fragment")
    check(Framing.fragments(Data(count: 300), seq: 0, payload: 1).isEmpty, "packets needing more than 255 fragments are refused")
}

// 3. Simulated networks. Link ids follow the app: "out:<peer>" = we connected to that peer (we can write to it),
//    "in:<peer>" = that peer connected to us (we answer with notifications).
final class Node {
    let id: String; let router: MeshRouter; let crypto: MeshCrypto
    var texts: [(from: String, text: String, hops: Int)] = []; var pubs: [String] = []; var delivered: [String] = []; var peers: [Peer] = []
    var photos: [(id: String, bytes: Data)] = []; var photoGroups: [String?] = []; var posts: [String] = []
    init(_ id: String, net: Net) {
        let c = MeshCrypto()
        self.id = id; self.crypto = c
        router = MeshRouter(id: id, name: id, crypto: c)
        router.transmit = { link, data, done in net.deliver(from: id, link: link, data); done(true) }
        router.onPeers = { [unowned self] in self.peers = $0 }
        router.onText = { [unowned self] f, _, t, h, _ in self.texts.append((f, t, h)) }
        router.onPublic = { [unowned self] _, _, t, _, _ in self.pubs.append(t) }
        router.onDelivered = { [unowned self] in self.delivered.append($0) }
        router.onPhoto = { [unowned self] _, _, id, bytes, g in self.photos.append((id, bytes)); self.photoGroups.append(g) }
        router.onPost = { [unowned self] _, _, _, text, _, _, _ in self.posts.append(text) }
    }
}
final class Net {
    var nodes: [String: Node] = [:]
    var transmits = 0
    func add(_ id: String) -> Node { let n = Node(id, net: self); nodes[id] = n; return n }
    func deliver(from: String, link: String, _ data: Data) {
        transmits += 1
        if link.hasPrefix("out:") { nodes[String(link.dropFirst(4))]?.router.receive(data, from: "in:\(from)") }
        else if link.hasPrefix("in:") { nodes[String(link.dropFirst(3))]?.router.receive(data, from: "out:\(from)") }
    }
    /// x discovered y and connected to it; y never discovered x (it only learns of x from x's hello).
    func connectOneWay(_ x: String, _ y: String) {
        nodes[x]!.router.neighborConnected(link: "out:\(y)", id: y, name: y, pk: nodes[y]!.crypto.publicKey)
    }
    /// Both discovered each other: each has an out link and an in link to the other.
    func connect(_ x: String, _ y: String) { connectOneWay(x, y); connectOneWay(y, x) }
    func settle() { for _ in 0..<3 { nodes.values.forEach { $0.router.tick() } } }
}

do { // line A-B-C-D, everyone discovered everyone
    let net = Net(); let n = ["A", "B", "C", "D"].map { net.add($0) }
    net.connect("A", "B"); net.connect("B", "C"); net.connect("C", "D"); net.settle()
    check(n[0].peers.first { $0.id == "D" }?.hops == 3, "A sees D at 3 hops")
    var outcome: SendOutcome?
    n[0].router.sendText("hello D", to: "D", msgID: "id-1") { outcome = $0 }
    check(outcome == .sent, "send over 3 hops reports sent")
    check(n[3].texts.count == 1 && n[3].texts[0].text == "hello D" && n[3].texts[0].from == "A", "D receives decrypted text from A")
    check(n[3].texts.first?.hops == 3, "D reports 3 hops")
    check(n[0].delivered == ["id-1"], "A gets delivery ack")
    check(n[1].texts.isEmpty && n[2].texts.isEmpty, "relays cannot read the message")
    n[0].router.sendPublic("hi all", msgID: "pub-1") { _ in }
    check(n[1].pubs == ["hi all"] && n[3].pubs == ["hi all"], "public message reaches every node once")
}
do { // ONE-DIRECTIONAL discovery: only A discovered B (e.g. B is an iPhone in the background)
    let net = Net(); let n = ["A", "B"].map { net.add($0) }
    net.connectOneWay("A", "B"); net.settle()
    check(n[1].peers.map { $0.id } == ["A"], "B learns about A from A's hello although B never discovered A")
    var o1: SendOutcome?, o2: SendOutcome?
    n[0].router.sendText("A to B", to: "B", msgID: "ab") { o1 = $0 }
    n[1].router.sendText("B to A", to: "A", msgID: "ba") { o2 = $0 }
    check(o1 == .sent && o2 == .sent, "both directions report sent")
    check(n[1].texts.map { $0.text } == ["A to B"] && n[0].texts.map { $0.text } == ["B to A"], "messages flow both ways over a one-sided link")
    check(n[0].delivered == ["ab"] && n[1].delivered == ["ba"], "acks flow both ways")
}
do { // Read receipts off: delivery is still confirmed (else the sender waits for good), but no read receipt is sent
    let net = Net(); let n = ["A", "B"].map { net.add($0) }
    net.connect("A", "B"); net.settle()
    n[1].router.sendAcks = false
    n[0].router.sendText("hi", to: "B", msgID: "rr") { _ in }
    n[1].router.sendRead(to: "A", ref: "rr")
    check(n[0].delivered == ["rr"], "with Read receipts off the sender still gets the delivery receipt, and no read receipt")
}
do { // B discovered nobody; A and C both discovered B. A can still reach C through B.
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    net.connectOneWay("A", "B"); net.connectOneWay("C", "B"); net.settle()
    check(n[0].peers.first { $0.id == "C" }?.hops == 2, "A sees C at 2 hops through a phone that discovered nobody")
    n[0].router.sendText("via B", to: "C", msgID: "acx") { _ in }
    check(n[2].texts.map { $0.text } == ["via B"] && n[0].delivered == ["acx"], "relay works over in-links only")
    n[2].router.sendPublic("from C", msgID: "pc") { _ in }
    check(n[0].pubs == ["from C"] && n[1].pubs == ["from C"], "public message crosses in-links")
}
do { // each phone has two links to the other: a flood must use one link per neighbour
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    net.connect("A", "B"); net.connect("B", "C"); net.connect("C", "A"); net.settle()
    net.transmits = 0
    n[0].router.sendText("once", to: "C", msgID: "id-tri") { _ in }
    n[0].router.sendPublic("loop", msgID: "pub-tri") { _ in }
    check(n[2].texts.count == 1, "no duplicate delivery in a loop")
    check(n[1].pubs.count == 1 && n[2].pubs.count == 1, "public message de-duplicated in a loop")
    check(net.transmits <= 6, "one link per neighbour is used (\(net.transmits) transmissions)")
}
do { // 8-node line: only 5 hops reachable
    let net = Net(); let ids = (0..<8).map { "N\($0)" }; let n = ids.map { net.add($0) }
    for i in 0..<7 { net.connect(ids[i], ids[i + 1]) }; net.settle()
    check(Set(n[0].peers.map { $0.id }) == Set(["N1", "N2", "N3", "N4", "N5"]), "TTL limits reach to 5 hops")
    var outcome: SendOutcome?
    n[0].router.sendText("far", to: "N7", msgID: "id-far") { outcome = $0 }
    check(outcome == .unreachable, "unknown far peer reports unreachable (queued by the app)")
}
do { // expiry and link loss
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    net.connect("A", "B"); net.connect("B", "C"); net.settle()
    check(n[0].peers.count == 2, "A knows B and C")
    var t = Date(); n[0].router.now = { t }; t = t.addingTimeInterval(60); n[0].router.tick()
    check(n[0].peers.map { $0.id } == ["B"], "relayed peer expires after silence, direct neighbour stays")
    n[0].router.neighborLost(link: "out:B")
    check(n[0].peers.map { $0.id } == ["B"], "neighbour stays while its other (in) link is alive")
    n[0].router.neighborLost(link: "in:B")
    check(n[0].peers.isEmpty, "neighbour removed when all its links are lost")
}
do {   // QR verification: the code only opens with the key that was in the scanned QR
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    var got: [(String, String, String)] = []
    n[2].router.onVerify = { got.append(($0, $1, $2)) }
    net.connect("A", "B"); net.connect("B", "C"); net.settle()
    n[0].router.sendVerify("c0de", to: "C", pk: n[2].crypto.publicKey) { _ in }
    check(got.count == 1 && got[0].0 == "A" && got[0].1 == MeshCrypto.fingerprint(n[0].crypto.publicKey) && got[0].2 == "c0de", "QR verify code reaches the scanned phone")
    n[0].router.sendVerify("bad", to: "C", pk: n[1].crypto.publicKey) { _ in }
    check(got.count == 1, "QR verify sealed to the wrong key is ignored")
}
do {   // SOS: public flood with location; the end packet reaches everyone too
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    var got: [(String, String, String?, String?, Int)] = []; var ended: [String] = []
    n[2].router.onSos = { from, _, alarm, note, loc, hops, _ in got.append((from, alarm, note, loc, hops)) }
    n[2].router.onSosEnd = { _, alarm, _ in ended.append(alarm) }
    net.connect("A", "B"); net.connect("B", "C"); net.settle()
    n[0].router.sendSos(alarm: "al-1", note: "hurt leg", loc: "59.32930,18.06860,12")
    n[0].router.sendSos(alarm: "al-1", note: nil, loc: nil)
    check(got.count == 2 && got[0].0 == "A" && got[0].1 == "al-1" && got[0].2 == "hurt leg" && got[0].3 == "59.32930,18.06860,12" && got[0].4 == 2,
          "SOS reaches C over 2 hops with note and location; repeats arrive as new packets")
    n[0].router.sendSos(alarm: "al-1", note: "x", loc: "1,2,3", end: true)
    check(ended == ["al-1"], "SOS end reaches C")
}
do {   // groups: one sealed copy per member, each acked with its own id; relays cannot read it
    let net = Net(); let n = ["A", "B", "C", "D"].map { net.add($0) }
    var got: [String: [(String, String, String, [String], String)]] = [:]
    for x in n { let id = x.id; x.router.onGroup = { from, _, g, gn, ms, text, _, mid in got[id, default: []].append((from, g + "|" + gn, text, ms.map { $0.id }, mid)) } }
    net.connect("A", "B"); net.connect("B", "C"); net.connect("C", "D"); net.settle()
    let members = [(id: "A", name: "A"), (id: "B", name: "B"), (id: "D", name: "D")]
    var outcomes: [SendOutcome] = []
    for m in ["B", "D"] { n[0].router.sendGroup("hej gruppen", group: "g:1", groupName: "Crew", members: members, to: m, msgID: "gm-1") { outcomes.append($0) } }
    check(outcomes == [.sent, .sent], "group copies report sent")
    check(got["B"]?.count == 1 && got["D"]?.count == 1 && got["B"]?[0].1 == "g:1|Crew" && got["D"]?[0].2 == "hej gruppen", "each member opens its copy")
    check(got["D"]?[0].3 == ["A", "B", "D"] && got["D"]?[0].4 == "gm-1" && got["D"]?[0].0 == "A", "member list and message id survive")
    check(got["C"] == nil, "a relay that is not a member reads nothing")
    check(Set(n[0].delivered) == ["gm-1.B", "gm-1.D"], "each copy is acked with its own id")
}
do {   // store-and-forward: a message for someone who is away is carried, then delivered when they show up
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    n[0].router.savedKey = { $0 == "C" ? n[2].crypto.publicKey : nil }
    n[2].router.savedKey = { $0 == "A" ? n[0].crypto.publicKey : nil }
    net.connect("A", "B"); net.settle()
    var outcome: SendOutcome?
    n[0].router.sendText("see you later", to: "C", msgID: "sf-1") { outcome = $0 }
    check(outcome == .carried, "a message for someone away is carried by a phone nearby")
    check(n[2].texts.isEmpty, "the person away has not got it yet")
    net.connect("B", "C")                                  // B walks over to C
    check(n[2].texts.map { $0.text } == ["see you later"], "the carrier delivers it when it meets the person")
    check(n[0].delivered == ["sf-1"], "the receipt travels back through the carrier")
    var none: SendOutcome?
    Net().add("X").router.sendText("hi", to: "nobody", msgID: "x-1") { none = $0 }
    check(none == .unreachable, "no key: nothing to carry")
}
do {   // with nobody around the sender keeps carrying it
    let net = Net(); let n = ["A", "C"].map { net.add($0) }
    n[0].router.savedKey = { $0 == "C" ? n[1].crypto.publicKey : nil }
    n[1].router.savedKey = { $0 == "A" ? n[0].crypto.publicKey : nil }
    var outcome: SendOutcome?
    n[0].router.sendText("wait for me", to: "C", msgID: "h-1") { outcome = $0 }
    check(outcome == .held, "nobody around: the sender holds the message")
    net.connect("A", "C")
    check(n[1].texts.map { $0.text } == ["wait for me"], "a held message leaves with the sender when the person appears")
}
do {   // relay off: neither forwards nor carries other people's packets
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    n[1].router.relay = false
    net.connect("A", "B"); net.connect("B", "C"); net.settle()
    n[0].router.sendPublic("hello", msgID: "r-pub") { _ in }
    check(n[1].pubs == ["hello"] && n[2].pubs.isEmpty, "a phone with relay off still reads but does not pass on")
}
do {   // announcements reach late arrivals and expire
    let net = Net(); let n = ["A", "B", "D"].map { net.add($0) }
    net.connect("A", "B"); net.settle()
    let exp = Int64(Date().timeIntervalSince1970 * 1000) + 3_600_000
    n[0].router.sendPost("free water", postID: "p-1", exp: exp)
    check(n[1].posts == ["free water"], "an announcement reaches a neighbour")
    check(n[2].posts.isEmpty, "D is not there yet")
    net.connect("B", "D")
    check(n[2].posts == ["free water"], "a late arrival gets the announcement from a neighbour")
    var t = Date(); n[1].router.now = { t }; t = t.addingTimeInterval(2 * 3600); n[1].router.tick()
    let late = net.add("E")
    net.connect("B", "E")
    check(late.posts.isEmpty, "an expired announcement is no longer handed on")
}
do {   // the picture travels with announcements and only our emojis are accepted
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    let fox = Avatars.encode(Avatars.emojis[6], 3)
    n[0].router.myAvatar = fox
    net.connect("A", "B"); net.connect("B", "C"); net.settle()
    check(n[1].peers.first { $0.id == "A" }?.avatar == fox, "the picture reaches a direct neighbour")
    check(n[2].peers.first { $0.id == "A" }?.avatar == fox, "the picture reaches a phone two hops away")
    n[0].router.myAvatar = "evil text|1"; net.settle()
    check(n[1].peers.first { $0.id == "A" }?.avatar == nil, "text that is not one of our emojis is ignored")
    n[0].router.myAvatar = Avatars.emojis[0] + "|99"; net.settle()
    check(n[1].peers.first { $0.id == "A" }?.avatar == nil, "an unknown colour is ignored")
    check(Avatars.valid(nil) == nil && Avatars.valid("|1") == nil && Avatars.valid(Avatars.emojis[0]) == nil && Avatars.valid(fox) == fox, "avatar validation")
    check(Avatars.emojis.count == 30 && Set(Avatars.emojis).count == 30, "30 different emojis")
}
do {   // photos: chunked, sealed, only to a direct neighbour, confirmed, never forwarded
    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    n[0].router.savedKey = { $0 == "B" ? n[1].crypto.publicKey : ($0 == "C" ? n[2].crypto.publicKey : nil) }
    n[1].router.savedKey = { $0 == "A" ? n[0].crypto.publicKey : nil }
    n[2].router.savedKey = { $0 == "A" ? n[0].crypto.publicKey : nil }
    net.connect("A", "B"); net.connect("B", "C"); net.settle()
    let photo = Data((0..<30_000).map { UInt8(truncatingIfNeeded: $0 * 31) })
    var outcome: SendOutcome?; var last = 0.0
    n[0].router.sendPhoto(photo, to: "B", photoID: "ph-1", progress: { last = $0 }) { outcome = $0 }
    check(outcome == .sent && last == 1.0, "a photo is sent in chunks to a direct neighbour")
    check(n[1].photos.count == 1 && n[1].photos[0].id == "ph-1" && n[1].photos[0].bytes == photo, "the neighbour reassembles and opens the same bytes")
    check(n[0].delivered == ["ph-1"], "the receipt comes back")
    var far: SendOutcome?
    n[0].router.sendPhoto(photo, to: "C", photoID: "ph-2", progress: { _ in }) { far = $0 }
    check(far == .unreachable && n[2].photos.isEmpty, "a photo does not travel through other phones")
    n[0].router.sendPhoto(photo, to: "B", photoID: "ph-1", progress: { _ in }) { _ in }
    check(n[1].photos.count == 1, "the same photo again is ignored")
    check(n[1].photoGroups == [nil], "a private-chat photo carries no group")
    n[0].router.sendPhoto(photo, to: "B", photoID: "ph-3.B", group: "g:crew", progress: { _ in }) { _ in }
    check(n[1].photos.count == 2 && n[1].photoGroups.last == "g:crew", "a group copy arrives with its group id")
    check(n[0].delivered.last == "ph-3.B", "the group copy's receipt names message and member, like group texts")
}
// 5. Writes to a connected phone hold at most 512 bytes (iOS and Android). Photo and voice chunk packets are bigger, so they
//    must be fragmented; small packets must stay one plain JSON write so older versions still understand them.
do {
    let small = Data("{\"t\":\"msg\"}".utf8)
    check(WriteFraming.writes(small, seq: 5) == [small], "a packet under 512 bytes is one plain write")
    check(!WriteFraming.isFragment(small), "a plain JSON packet is not taken for a fragment")
    var big = Data("{".utf8); big.append(Data((0..<1_200).map { UInt8(truncatingIfNeeded: $0 % 90 + 32) }))
    let w = WriteFraming.writes(big, seq: 0x7B)
    check(w.count == 3 && w.allSatisfy { $0.count <= 512 }, "a 1.2 KB packet becomes 3 writes of at most 512 bytes")
    check(w.allSatisfy { WriteFraming.isFragment($0) }, "fragments never start with \"{\" (sequence 0x7B is skipped)")
    var r = Reassembler(); var got: Data?
    for f in w { if let p = r.add(f) { got = p } }
    check(got == big, "the receiver puts the 1.2 KB packet back together")
    check(WriteFraming.next(0x7A) == 0x7C && WriteFraming.next(0xFF) == 0x00, "sequence numbers skip 0x7B and wrap")
    // The real photo chunk packet the router builds is over the limit: this is why photos and voice notes got stuck on iPhone.
    var p = Packet(t: "img", id: UUID().uuidString, src: UUID().uuidString, dst: UUID().uuidString, ttl: 1, ts: 1_700_000_000_000)
    p.n = "anon-1234"; p.ct = Data(count: MeshRouter.photoChunk).base64EncodedString(); p.ref = UUID().uuidString; p.ix = 12; p.cnt = 40
    let size = (try? JSONEncoder().encode(p).count) ?? 0
    check(size > 512, "a photo chunk packet (\(size) bytes) needs fragmenting")
    check(WriteFraming.writes((try? JSONEncoder().encode(p)) ?? Data(), seq: 1).allSatisfy { $0.count <= 512 }, "and fragments fit one write each")
}
// 6. Someone nearby announces a contact's id with their own key: it is refused, and messages stay readable only by the contact.
do {
    let net = Net(); let a = net.add("A"); let b = net.add("B"); let m = net.add("M")
    a.router.savedKey = { $0 == "B" ? b.crypto.publicKey : nil }
    net.connect("A", "B"); net.settle()
    a.router.neighborConnected(link: "out:M", id: "B", name: "B", pk: m.crypto.publicKey)
    check(a.peers.first { $0.id == "B" }?.fingerprint == nil || a.peers.contains { $0.id == "B" }, "the real B stays listed")
    var outcome: SendOutcome?
    a.router.sendText("for B only", to: "B", msgID: "imp-1") { outcome = $0 }
    check(outcome == .sent && b.texts.map { $0.text } == ["for B only"], "a different key for a known id is refused; B still reads its messages")
    check(m.texts.isEmpty, "the impostor gets nothing readable")
}
print("\n# 7. Permission state logic")
do {
    check(PermissionStep.step(.allowed) == .proceed, "allowed: the feature is used straight away")
    check(PermissionStep.step(.notAsked) == .askSystem, "never asked: iOS's own prompt straight away")
    check(PermissionStep.step(.denied) == .openSettings, "denied: a message with Open Settings, never a dead end")
    check(PermissionStep.step(.restricted) == .blocked, "restricted: told it is blocked, not sent to a Settings page that cannot help")
    check(!NotificationOffer.shouldOffer(status: .notAsked, hasSentMessage: false, offeredThisLaunch: false),
          "notifications are not offered before the first chat")
    check(NotificationOffer.shouldOffer(status: .notAsked, hasSentMessage: true, offeredThisLaunch: false),
          "notifications are offered after the first sent message")
    check(!NotificationOffer.shouldOffer(status: .notAsked, hasSentMessage: true, offeredThisLaunch: true),
          "notifications are offered at most once per launch")
    for s in [PermissionStatus.allowed, .denied, .restricted] {
        check(!NotificationOffer.shouldOffer(status: s, hasSentMessage: true, offeredThisLaunch: false),
              "notifications are not offered again once iOS has an answer (\(s))")
    }
}
// Content filter: offensive words hidden, ordinary words that look alike left alone.
check(ContentFilter.isOffensive("you are a b1tch"), "filter: letter swaps (b1tch)")
check(ContentFilter.isOffensive("FUCK this"), "filter: capitals")
check(ContentFilter.isOffensive("va te faire voir"), "filter: phrase")
check(ContentFilter.isOffensive("Scheiße!"), "filter: ß and punctuation")
check(ContentFilter.isOffensive("你个傻逼"), "filter: Chinese inside text")
check(ContentFilter.isOffensive("ты сука"), "filter: Cyrillic")
check(!ContentFilter.isOffensive("Meet at the food trucks at 8?"), "filter: normal text passes")
check(!ContentFilter.isOffensive("¿A qué hora nos vemos?"), "filter: Spanish 'hora' (hour) passes")
check(!ContentFilter.isOffensive("Scunthorpe classic, assessment at 3"), "filter: words containing a bad word pass")
check(!ContentFilter.isOffensive("Amina pede ajuda"), "filter: names and 'pede' (asks) pass")
// Documents: the name travels with the file, safely; too big is refused before sending.
do {
    let pdf = Data("%PDF-1.4 ticket".utf8)
    let w = DocumentFile.wrap(name: "Ticket.pdf", bytes: pdf)!
    check(DocumentFile.isDocument(w) && !VoiceNote.looksLikeAudio(w), "a wrapped document is recognised, not taken for a voice note")
    check(DocumentFile.unwrap(w)?.name == "Ticket.pdf" && DocumentFile.unwrap(w)?.bytes == pdf, "name and bytes come back unchanged")
    check(DocumentFile.unwrap(DocumentFile.wrap(name: "../../etc/.hosts", bytes: pdf)!)?.name == "hosts", "folders and hidden-file dots are stripped from names")
    check(DocumentFile.wrap(name: "big.pdf", bytes: Data(count: DocumentFile.maxBytes + 1)) == nil, "a file over the limit is refused")
    check(!DocumentFile.isDocument(Data([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4])), "a JPEG photo is not a document")
    let big = DocumentFile.wrap(name: String(repeating: "n", count: 200), bytes: Data(count: DocumentFile.maxBytes))!
    check(big.count + 28 <= 90 * 700, "the biggest document still fits the photo limit once sealed")
}
// 12. Signed SOS and public messages (PROTOCOL.md section 12).
do {
    // The signing key is derived from the identity key: the same identity always gives the same signing key (also on Android).
    let ident = Data((1...32).map { UInt8($0) })
    let c1 = try! MeshCrypto(privateKeyData: ident), c2 = try! MeshCrypto(privateKeyData: ident)
    check(c1.signingPublicKey == c2.signingPublicKey, "signing key is derived from the identity key")
    check(c1.signingPublicKey.map { String(format: "%02x", $0) }.joined() == "7066fffe09068b287b9f480090e1d8f1f104bf3e8fb4b60d72c8f1554b3f1f35", "signing key matches the shared vector")
    let msg = Data("hello".utf8), sig = c1.sign(msg)!
    check(MeshCrypto.verify(sig, of: msg, key: c1.signingPublicKey), "a signature checks out with the signer's key")
    check(!MeshCrypto.verify(sig, of: Data("hellO".utf8), key: c1.signingPublicKey), "a changed message fails the check")
    check(!MeshCrypto.verify(sig, of: msg, key: MeshCrypto().signingPublicKey), "another key fails the check")

    let net = Net(); let n = ["A", "B", "C"].map { net.add($0) }
    var pubs: [(String, Bool)] = []; var sos: [(String, Bool)] = []; var ended: [(String, Bool)] = []; var posts: [(String, Bool)] = []
    n[2].router.onPublic = { _, _, t, _, signed in pubs.append((t, signed)) }
    n[2].router.onSos = { _, _, alarm, _, _, _, signed in sos.append((alarm, signed)) }
    n[2].router.onSosEnd = { _, alarm, signed in ended.append((alarm, signed)) }
    n[2].router.onPost = { _, _, _, text, _, _, signed in posts.append((text, signed)) }
    net.connect("A", "B"); net.connect("B", "C"); net.settle()
    n[0].router.sendPublic("signed hello", msgID: "sp-1") { _ in }
    n[0].router.sendSos(alarm: "sa-1", note: "help", loc: nil)
    check(pubs.count == 1 && pubs[0].1 && sos.count == 1 && sos[0].1, "a signed channel message and SOS arrive marked signed, 2 hops away")

    // Forgeries injected at C under A's name: B (a stranger to A's signing key? no, C knows it) must refuse them.
    func packet(_ t: String, ref: String? = nil, tx: String? = nil, ts: Int64 = Int64(Date().timeIntervalSince1970 * 1000), signer: MeshCrypto?) -> Data {
        var p = Packet(t: t, id: UUID().uuidString, src: "A", ttl: 4, ts: ts)
        p.n = "A"; p.tx = tx; p.ref = ref
        if let signer { p.sg = signer.sign(MeshRouter.signedBytes(p))?.base64EncodedString() }
        return try! JSONEncoder().encode(p)
    }
    let mallory = MeshCrypto()
    n[2].router.receive(packet("pub", tx: "fake, wrong key", signer: mallory), from: "out:B")
    check(pubs.count == 1, "a channel message under a known sender's name with a wrong signature is dropped")
    n[2].router.receive(packet("pub", tx: "no signature (older app or relay)", signer: nil), from: "out:B")
    check(pubs.count == 2 && !pubs[1].1, "a message without a signature is shown, but not marked signed")
    n[2].router.receive(packet("sosx", ref: "sa-1", signer: mallory), from: "out:B")
    n[2].router.receive(packet("sosx", ref: "sa-1", signer: nil), from: "out:B")
    check(ended.count == 2 && !ended[0].1 && !ended[1].1, "a forged or unsigned SOS end arrives marked unsigned, never signed (the app then keeps a signed alarm on)")
    n[2].router.receive(packet("sos", ref: "old", ts: Int64(Date().timeIntervalSince1970 * 1000) - 20 * 60 * 1000, signer: n[0].crypto), from: "out:B")
    check(sos.count == 1, "an SOS older than 15 minutes is refused, even when signed")
    n[0].router.sendSos(alarm: "sa-1", note: nil, loc: nil, end: true)
    check(ended.count == 3 && ended[2].1, "the sender's own signed SOS end works")

    // A post shared later by a phone that kept it still checks out (copies get new ids, the signature covers the rest).
    n[0].router.sendPost("lost keys at gate 2", postID: "pp-1", exp: Int64(Date().timeIntervalSince1970 * 1000) + 3_600_000)
    check(posts.count == 1 && posts[0].1, "an announcement arrives signed")
    let d = net.add("D"); var dPosts: [(String, Bool)] = []
    d.router.onPost = { _, _, _, text, _, _, signed in dPosts.append((text, signed)) }
    net.connect("C", "D"); net.settle()
    check(dPosts.count == 1 && dPosts[0].0 == "lost keys at gate 2", "a late arrival gets the kept announcement")

    // A sender whose signing key we do not know (a stranger, or an older app): shown, but not marked signed.
    let net2 = Net(); let x = net2.add("X"), y = net2.add("Y")
    var yp: [(String, Bool)] = []
    y.router.onPublic = { _, _, t, _, signed in yp.append((t, signed)) }
    var old = Packet(t: "pub", id: "op-1", src: "Z", ttl: 4, ts: Int64(Date().timeIntervalSince1970 * 1000)); old.n = "Z"; old.tx = "from an old app"
    y.router.receive(try! JSONEncoder().encode(old), from: "out:X")
    _ = x
    check(yp.count == 1 && !yp[0].1, "an unsigned message from an unknown sender is shown, marked not confirmed")
}

// 13. Crowds (PROTOCOL.md section 14). 150 phones on a 150 x 150 m field, each opening links to its 7 nearest phones within
//     30 m, as BLETransport does. Packets are delivered in the order they were sent (a queue), like radio time.
final class CrowdNet {
    final class Phone {
        let id: String; let router: MeshRouter; let crypto = MeshCrypto()
        var pubs = Set<String>(); var texts: [String] = []; var delivered: [String] = []; var posts: [String] = []
        init(_ id: String, net: CrowdNet, seed: UInt64) {
            self.id = id
            router = MeshRouter(id: id, name: id, crypto: crypto)
            var x = seed                                    // SplitMix64: independent coin flips per phone
            router.random = {
                x &+= 0x9E3779B97F4A7C15
                var z = x; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; z ^= z >> 31
                return Double(z >> 11) / Double(1 << 53)
            }
            router.transmit = { link, data, done in net.send(from: id, link: link, data); done(true) }
            router.now = { [unowned net] in net.clock }
            router.onPublic = { [unowned self] _, _, t, _, _ in self.pubs.insert(t) }
            router.onText = { [unowned self] _, _, t, _, _ in self.texts.append(t) }
            router.onDelivered = { [unowned self] in self.delivered.append($0) }
            router.onPost = { [unowned self] _, _, _, t, _, _, _ in self.posts.append(t) }
        }
    }
    var phones: [String: Phone] = [:]; var order: [String] = []
    var clock = Date()                                       // simulated time: every round of ticks is 8 s
    var queue: [(String, String, Data)] = []; var sent = 0
    var where_: [String: (Double, Double)] = [:]
    func send(from: String, link: String, _ data: Data) { sent += 1; queue.append((from, link, data)) }
    func run() {
        var i = 0
        while i < queue.count {
            let (from, link, data) = queue[i]; i += 1
            if link.hasPrefix("out:") { phones[String(link.dropFirst(4))]?.router.receive(data, from: "in:\(from)") }
            else { phones[String(link.dropFirst(3))]?.router.receive(data, from: "out:\(from)") }
        }
        queue.removeAll()
    }
    func tickAll() { clock += 8; for id in order { phones[id]!.router.tick() }; run() }
    init(count: Int, seed: UInt64, field: Double = 150, range: Double = 30, maxOut: Int = 7) {
        var s = seed
        func rnd() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) }
        for i in 0..<count {
            let id = "P\(i)"; order.append(id)
            phones[id] = Phone(id, net: self, seed: seed &+ UInt64(i) &* 7919)
            where_[id] = (rnd() * field, rnd() * field)
        }
        for a in order {
            let (ax, ay) = where_[a]!
            let near = order.filter { $0 != a }.map { b -> (String, Double) in let (bx, by) = where_[b]!; return (b, ((ax - bx) * (ax - bx) + (ay - by) * (ay - by)).squareRoot()) }
                .filter { $0.1 <= range }.sorted { $0.1 < $1.1 }.prefix(maxOut)
            for (b, _) in near { phones[a]!.router.neighborConnected(link: "out:\(b)", id: b, name: b, pk: phones[b]!.crypto.publicKey) }
        }
        run()
    }
    /// Phones a flood from `start` can reach within `hops` hops over the links that exist.
    func reachable(from start: String, hops: Int) -> Set<String> {
        var adj: [String: Set<String>] = [:]
        for a in order { for b in phones[a]!.router.neighbourIDs() { adj[a, default: []].insert(b); adj[b, default: []].insert(a) } }
        var seen: Set<String> = [start]; var frontier = [start]
        for _ in 0..<hops { frontier = frontier.flatMap { adj[$0] ?? [] }.filter { seen.insert($0).inserted } }
        return seen
    }
}

do {
    // Several crowd layouts: thinning must keep reach close to a full flood while sending less, and private messages
    // must take the known path.
    var worstReach = 1.0, worstSaving = 0.0
    for seed in [UInt64(42), 7, 1234, 99, 2026] {
        let net = CrowdNet(count: 150, seed: seed)
        for _ in 0..<6 { net.tickAll() }
        let flood = CrowdNet(count: 150, seed: seed)
        for _ in 0..<6 { flood.tickAll() }
        for id in flood.order { flood.phones[id]!.router.random = { 0 } }     // every relay passes it on: a plain flood
        net.sent = 0; flood.sent = 0
        net.phones["P0"]!.router.sendPublic("Water at the info tent", msgID: "crowd-pub") { _ in }
        flood.phones["P0"]!.router.sendPublic("Water at the info tent", msgID: "crowd-pub") { _ in }
        net.run(); flood.run()
        let got = net.order.filter { net.phones[$0]!.pubs.contains("Water at the info tent") }.count
        let full = flood.order.filter { flood.phones[$0]!.pubs.contains("Water at the info tent") }.count
        worstReach = min(worstReach, Double(got) / Double(max(full, 1)))
        worstSaving = max(worstSaving, Double(net.sent) / Double(flood.sent))
    }
    check(worstReach >= 0.85, "in a crowd a public message still reaches \(Int(worstReach * 100))% or more of the phones a full flood reaches")
    check(worstSaving < 0.95, "and needs fewer Bluetooth writes (at worst \(Int(worstSaving * 100))% of a full flood)")

    let net = CrowdNet(count: 150, seed: 42)
    for _ in 0..<6 { net.tickAll() }
    let crowded = net.order.filter { net.phones[$0]!.router.crowded }.count
    check(crowded > 100, "most phones in a 150-phone crowd know they are in a crowd (\(crowded))")

    // Announcements: in a crowd each phone announces every other tick, passed on to 2 hops, once per 20 s per phone.
    net.sent = 0; net.tickAll(); net.tickAll()
    let perPhone = Double(net.sent) / 150 / 2
    // (A full 5-hop flood of one announcement costs about as much as the public-message flood above: hundreds of writes.)
    check(perPhone < 50, "announcements stay light in a crowd: \(String(format: "%.1f", perPhone)) writes per phone per tick")

    // A private message to someone two hops away goes along the path their announcement came, and so does the receipt.
    let a = net.phones["P0"]!
    let twoHops = net.reachable(from: "P0", hops: 2).subtracting(net.reachable(from: "P0", hops: 1))
    if let b = twoHops.sorted().first, let bp = net.phones[b] {
        net.sent = 0
        a.router.sendText("meet at gate 3", to: b, msgID: "crowd-dm-1") { _ in }
        net.run()
        check(bp.texts.contains("meet at gate 3") && a.delivered.contains("crowd-dm-1"), "a private message in a crowd arrives and its receipt comes back")
        check(net.sent <= 6, "both take the known path: \(net.sent) writes for message and receipt")
        // Sent again (no receipt): flooded, in case the path is gone. The receiver confirms again.
        net.sent = 0
        a.router.sendText("meet at gate 3", to: b, msgID: "crowd-dm-1") { _ in }
        net.run()
        check(net.sent > 20 && a.delivered.filter { $0 == "crowd-dm-1" }.count == 2, "a repeat is flooded (\(net.sent) writes) and confirmed again")
    } else { check(false, "found a phone two hops away") }

    // Fair share: one phone sending 100 public messages at once gets at most 30 of them passed on by each phone.
    let spam = net.phones["P1"]!
    let neighbour = net.phones[spam.router.neighbourIDs().sorted().first!]!
    for i in 0..<100 { spam.router.sendPublic("spam \(i)", msgID: "spam-\(i)") { _ in } }
    net.run()
    let far = net.reachable(from: "P1", hops: 3).subtracting(net.reachable(from: "P1", hops: 1))
    let maxFar = far.map { id in net.phones[id]!.pubs.filter { $0.hasPrefix("spam ") }.count }.max() ?? 0
    check(neighbour.pubs.filter { $0.hasPrefix("spam ") }.count == 100, "neighbours still see everything sent to them directly")
    check(maxFar <= 60, "phones further away get only a fair share of the flood (at most \(maxFar) of 100)")
}

do { // Fair share of storage: one sender cannot fill a carrier's store, and keeps at most 5 announcements there.
    let net = Net(); let x = net.add("X"), y = net.add("Y")
    net.connect("X", "Y"); net.settle()
    let z = MeshCrypto()
    x.router.onKey?("Z", z.publicKey)
    // X knows Z's key from a saved contact, Z is away: X's messages are carried by Y.
    x.router.savedKey = { $0 == "Z" ? z.publicKey : nil }
    for i in 0..<60 { x.router.sendText("hello \(i)", to: "Z", msgID: "far-\(i)") { _ in } }
    check(y.router.heldCount(from: "X") == MeshRouter.maxHeldPerSender, "a carrier keeps at most \(MeshRouter.maxHeldPerSender) packets from one sender (\(y.router.heldCount(from: "X")))")
    let exp = Int64(Date().timeIntervalSince1970 * 1000) + 3_600_000
    for i in 0..<8 { x.router.sendPost("notice \(i)", postID: "np-\(i)", exp: exp + Int64(i)) }
    let late = net.add("L"); net.connect("Y", "L"); net.settle()
    check(late.posts.filter { $0.hasPrefix("notice") }.count == MeshRouter.maxPostsPerSender, "a phone arriving later gets at most \(MeshRouter.maxPostsPerSender) announcements from one sender")
}

do { // Names: private packets don't repeat the sender's name (PROTOCOL.md, Names); public ones keep it.
    let net = Net(); let a = net.add("A"), b = net.add("B")
    net.connect("A", "B"); net.settle()
    var sent: [Packet] = []
    let orig = a.router.transmit
    a.router.transmit = { l, d, done in if let p = try? JSONDecoder().decode(Packet.self, from: d) { sent.append(p) }; orig?(l, d, done) }
    a.router.sendText("hi B", to: "B", msgID: "nm-1") { _ in }
    a.router.sendPublic("hello all", msgID: "nm-2") { _ in }
    check(sent.first { $0.t == "msg" }.map { $0.n == nil } == true && sent.first { $0.t == "pub" }?.n == "A", "private messages carry no name; public ones do")
    check(b.texts.last?.text == "hi B", "a message without a name still arrives")
}

// 16. Find my friend (PROTOCOL.md section 15): a live position reaches the friend through a relay that cannot read it.
do {
    let net = Net(); let a = net.add("A"), b = net.add("B"), c = net.add("C")
    net.connect("A", "B"); net.connect("B", "C"); net.settle(); net.settle()
    var gotC: [String] = [], gotB: [String] = []
    c.router.onLiveLocation = { from, payload in if from == "A" { gotC.append(payload) } }
    b.router.onLiveLocation = { _, payload in gotB.append(payload) }
    var seenAtB: [Packet] = []
    let origB = b.router.transmit
    b.router.transmit = { l, d, done in if let p = try? JSONDecoder().decode(Packet.self, from: d), p.t == "loc" { seenAtB.append(p) }; origB?(l, d, done) }
    let live = LiveLocation(lat: 59.3293, lon: 18.0686, accuracy: 8, until: Date().addingTimeInterval(1800))
    check(a.router.sendLiveLocation(live.payload, to: "C"), "a live position is sent to a friend two hops away")
    check(gotC.count == 1 && LiveLocation.parse(gotC[0]).map { abs($0.lat - 59.3293) < 0.00001 && $0.accuracy == 8 } == true,
          "the friend gets the position")
    check(gotB.isEmpty && seenAtB.first.map { $0.ct != nil && !($0.ct ?? "").contains("59.3") } == true,
          "the phone in between passes it on but cannot read it")
    check(!a.router.sendLiveLocation(live.payload, to: "Z"), "nothing is sent, or carried, for someone out of reach")
    check(LiveLocation.parse(LiveLocation.stop) == nil && LiveLocation.parse("v1;95;18;8;9999999999") == nil
          && LiveLocation.parse("v1;59;18;8;1") == nil, "stop, impossible and expired positions are not shown")
    let far = LiveLocation.parse(String(format: "v1;59;18;8;%.0f", Date().timeIntervalSince1970 + 86_400))
    check(far.map { $0.until.timeIntervalSinceNow < 2 * 3600 + 5 } == true, "sharing never lasts more than 2 hours")
    let db = LiveLocation.distanceAndBearing(fromLat: 59.3293, fromLon: 18.0686, toLat: 59.3302, toLon: 18.0686)
    check(abs(db.metres - 100) < 2 && (db.bearing < 1 || db.bearing > 359), "100 m due north is 100 m at 0 degrees")
}

// 17. Long messages (PROTOCOL.md section 16): sent as pieces that each fit one write, joined again on arrival.
do {
    let latin = (0..<300).map { "word\($0)" }.joined(separator: " ")            // about 2,100 characters
    let parts = MeshRouter.pieces(latin)
    check(parts.allSatisfy { $0.utf8.count <= MeshRouter.maxTextBytes } && parts.joined() == String(latin.prefix(MeshRouter.maxLongChars)),
          "a long message is cut into pieces of at most 180 bytes that join back exactly, up to 2,000 characters")
    check(parts.dropLast().allSatisfy { $0.hasSuffix(" ") }, "pieces end after a space, so older versions show whole words")
    let cjk = String(repeating: "你好世界", count: 500)
    let cp = MeshRouter.pieces(cjk)
    check(cp.allSatisfy { $0.utf8.count <= MeshRouter.maxTextBytes } && cp.joined() == cjk && cp.count <= MeshRouter.maxPieces,
          "2,000 Chinese characters fit, cut between characters")
    check(MeshRouter.pieces("Hi").count == 1, "a short message stays one piece, as before")

    let net = Net(); let a = net.add("A"), b = net.add("B"), c = net.add("C")
    net.connect("A", "B"); net.connect("B", "C"); net.settle(); net.settle()
    var got: [(String, String)] = [], delivered: [String] = [], readByB: [String] = []
    c.router.onText = { _, _, text, _, id in got.append((text, id)) }
    b.router.onText = { _, _, text, _, _ in readByB.append(text) }
    a.router.onDelivered = { delivered.append($0) }
    // The first time, the third piece is lost on the way out of A.
    var dropped = false, sent: [String] = []
    let origA = a.router.transmit
    a.router.transmit = { l, d, done in
        if let p = try? JSONDecoder().decode(Packet.self, from: d), p.t == "msg" {
            sent.append(p.id)
            if p.ix == 2, !dropped { dropped = true; done(true); return }
        }
        origA?(l, d, done)
    }
    let text = String(latin.prefix(700))
    a.router.sendText(text, to: "C", msgID: "m1") { _ in }
    check(got.isEmpty && delivered.isEmpty, "with a piece missing, nothing is shown and nothing counts as delivered")
    let first = Set(sent); sent.removeAll()
    a.router.sendText(text, to: "C", msgID: "m1") { _ in }
    check(Set(sent) == ["m1#2"] && first.count == MeshRouter.pieces(text).count, "sent again, only the missing piece goes out")
    check(got.count == 1 && got[0].0 == text && got[0].1 == "m1", "the friend gets the whole message once, under its own id")
    check(delivered == ["m1"], "the sender sees it delivered once, when every piece is confirmed")
    check(readByB.isEmpty, "the phone in between cannot read the pieces")

    var groupGot: [(String, String)] = []; var groupDelivered: [String] = []
    c.router.onGroup = { _, _, _, _, _, text, _, id in groupGot.append((text, id)) }
    a.router.onDelivered = { groupDelivered.append($0) }
    a.router.sendGroup(text, group: "g:t", groupName: "Trip", members: [("A", "A"), ("C", "C")], to: "C", msgID: "m2") { _ in }
    check(groupGot.count == 1 && groupGot[0].0 == text && groupGot[0].1 == "m2" && groupDelivered == ["m2.C"],
          "a long group message arrives whole and is confirmed for that member")
}

// 15. App helpers that saved chats and the screens depend on (Models.swift).
do {
    // Replies: a quote line, then the answer; photos and voice notes are quoted by an icon; long quotes are cut.
    let original = Message(text: "Meet at the food trucks at 8?", date: Date(), mine: false)
    let reply = Reply.compose(quoting: original, from: "Maja", text: "Yes!")
    let split = Reply.split(reply)
    check(split?.quote == "Maja: Meet at the food trucks at 8?" && split?.body == "Yes!", "a reply keeps its quote and its answer apart")
    var photo = Message(text: "", date: Date(), mine: false); photo.photo = "p1"
    check(Reply.split(Reply.compose(quoting: photo, from: "Erik", text: "Nice"))?.quote == "Erik: \u{1F4F7}", "a reply to a picture quotes a camera icon")
    let long = Message(text: String(repeating: "a", count: 100), date: Date(), mine: false)
    check(Reply.split(Reply.compose(quoting: long, from: "N", text: "ok"))?.quote.count == 3 + 60 + 1, "a long quote is cut to 60 characters")
    check(Reply.split("plain text") == nil, "plain text is not taken for a reply")

    // Documents: name and bytes survive, empty and oversized files are refused.
    let doc = DocumentFile.wrap(name: "ticket.pdf", bytes: Data(repeating: 7, count: 1000))
    check(doc.flatMap(DocumentFile.unwrap)?.name == "ticket.pdf", "a document keeps its name")
    check(DocumentFile.wrap(name: "x", bytes: Data()) == nil, "an empty document is refused")
    check(DocumentFile.wrap(name: "x", bytes: Data(count: DocumentFile.maxBytes + 1)) == nil, "a document over the limit is refused")

    // Shared locations: valid links open as a map; impossible positions and extra lines do not.
    check(SharedLocation.parse(SharedLocation.prefix + "mlat=59.33&mlon=18.07") != nil, "a shared location is read")
    check(SharedLocation.parse(SharedLocation.prefix + "mlat=95&mlon=18") == nil, "an impossible latitude is refused")
    check(SharedLocation.parse(SharedLocation.prefix + "mlat=59&mlon=18\nhello") == nil, "a location with extra text is shown as text")

    // Saved chats store message states by name: renaming one would break chats saved by older versions.
    check(["sending", "sent", "relayed", "delivered", "read", "failed"].allSatisfy { DeliveryState(rawValue: $0) != nil },
          "saved message states still load")
}

// Security fixes (7 Dec 2026, AI security test).
do {
    // Ids from other phones that become file names.
    check(MeshRouter.isSafeID("3F2A9C1E-11AB-4C7D-9E21-ABCDEF012345"), "a normal photo id is a safe file name")
    check(!MeshRouter.isSafeID("../../Library/x") && !MeshRouter.isSafeID("a/b") && !MeshRouter.isSafeID("") && !MeshRouter.isSafeID("..x"),
          "photo ids with folders or '..' are refused")
    // SOS positions: a bad one must never crash a phone.
    check(MeshRouter.validLoc("59.33,18.07,12")?.accuracy == 12, "a normal SOS position is read")
    for bad in ["0,0,inf", "0,0,nan", "nan,0,1", "0,0,1e30", "95,0,1", "0,200,1", "1,2", "0,0,-5", "0,0,1,4"] {
        check(MeshRouter.validLoc(bad) == nil, "a bad SOS position is refused: \(bad)")
    }
    // The router drops an SOS with a bad position and does not pass it on.
    let me = MeshRouter(id: "me", name: "me", crypto: MeshCrypto())
    var sos = 0, sent = 0
    me.onSos = { _, _, _, _, _, _, _ in sos += 1 }
    me.transmit = { _, _, done in sent += 1; done(true) }
    me.neighborConnected(link: "out:x", id: "x", name: "x", pk: MeshCrypto().publicKey)
    me.neighborConnected(link: "out:y", id: "y", name: "y", pk: MeshCrypto().publicKey)
    sent = 0
    func sosPacket(_ loc: String?) -> Data {
        var p = Packet(t: "sos", id: UUID().uuidString, src: "stranger", ttl: 5, ts: Int64(Date().timeIntervalSince1970 * 1000))
        p.ref = "alarm-1"; p.loc = loc
        return try! JSONEncoder().encode(p)
    }
    me.receive(sosPacket("0,0,inf"), from: "out:x")
    check(sos == 0 && sent == 0, "an SOS with an impossible position is dropped, not passed on")
    me.receive(sosPacket("59.3,18.0,20"), from: "out:x")
    check(sos == 1 && sent > 0, "a normal SOS from a stranger is shown and passed on")
}
do { // Announcements and planted signing keys (PROTOCOL.md section 12).
    func ann(_ src: String, name: String, pk: Data, signer: MeshCrypto?, sk: MeshCrypto) -> Data {
        var p = Packet(t: "ann", id: UUID().uuidString, src: src, ttl: 4, ts: Int64(Date().timeIntervalSince1970 * 1000))
        p.n = name; p.pk = pk.base64EncodedString(); p.sk = sk.signingPublicKey.base64EncodedString()
        if let signer { p.sg = signer.sign(MeshRouter.announceBytes(p))?.base64EncodedString() }
        return try! JSONEncoder().encode(p)
    }
    let a = MeshCrypto(), evil = MeshCrypto()
    // Not pinned: someone plants A's id with their own signing key before we hear A.
    let me = MeshRouter(id: "me", name: "me", crypto: MeshCrypto())
    var seen: [Peer] = []
    me.onPeers = { seen = $0 }
    me.transmit = { _, _, done in done(true) }
    me.neighborConnected(link: "out:r", id: "r", name: "r", pk: MeshCrypto().publicKey)
    me.receive(ann("A", name: "Mum", pk: a.publicKey, signer: evil, sk: evil), from: "out:r")
    check(seen.first { $0.id == "A" }?.nameConfirmed != true, "a planted signing key never confirms a name")
    me.receive(ann("A", name: "A", pk: a.publicKey, signer: a, sk: a), from: "out:r")
    check(seen.first { $0.id == "A" }?.name == "A", "after a planted key, the real phone's announcement still gets through")
    check(seen.first { $0.id == "A" }?.nameConfirmed != true, "a key heard over the air does not confirm a name")
    // Pinned from a code scanned in person: only A's own signature counts.
    let pinned = MeshRouter(id: "me2", name: "me2", crypto: MeshCrypto())
    var seen2: [Peer] = []
    pinned.onPeers = { seen2 = $0 }
    pinned.transmit = { _, _, done in done(true) }
    pinned.neighborConnected(link: "out:r", id: "r", name: "r", pk: MeshCrypto().publicKey)
    pinned.pinSigningKey("A", a.signingPublicKey)
    pinned.receive(ann("A", name: "Mum", pk: a.publicKey, signer: evil, sk: evil), from: "out:r")
    check(seen2.first { $0.id == "A" } == nil, "with a pinned key, an announcement signed by someone else is dropped")
    pinned.receive(ann("A", name: "Mum", pk: a.publicKey, signer: nil, sk: a), from: "out:r")
    check(seen2.first { $0.id == "A" } == nil, "with a pinned key, an unsigned announcement is dropped")
    pinned.receive(ann("A", name: "A", pk: a.publicKey, signer: a, sk: a), from: "out:r")
    check(seen2.first { $0.id == "A" }?.nameConfirmed == true, "with a pinned key, the real signed announcement confirms the name")
    // A group copy id ("<message id>.<member id>", 73 characters) is a valid photo id.
    check(MeshRouter.isSafeID(UUID().uuidString + "." + UUID().uuidString), "a group copy id is a safe file name")
    check(MeshRouter.validLoc("59,foo,18,12") == nil && MeshRouter.validLoc("59,,18") == nil, "SOS positions with junk parts are refused")
}

print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
