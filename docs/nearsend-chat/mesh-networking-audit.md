# Mesh networking audit (iPhone)

Written 4 Dec 2026 from the code on `ios-app` (version 1.0.2, build 24). Every number below is a constant in
`NearsendChatiOS/Sources/Mesh/MeshRouter.swift` or `BLETransport.swift`. The wire format is in `PROTOCOL.md`.

## How a message travels

1. **Discovery.** Each phone advertises one Bluetooth LE service and scans for it (`BLETransport`). It is both a
   central (connects out) and a peripheral (accepts connections). At most 7 outgoing links (`maxOut`); every 90 s the
   weakest link that is not a contact may be swapped for a new phone, so people in a crowd get a turn.
2. **Hello.** On a new link the phones swap a `hi` packet: device id, nickname (or "Nearsend user" when Hide me is on),
   X25519 public key and Ed25519 signing key.
3. **Announcements.** Each phone announces itself regularly; announcements are passed on so phones learn who is reachable
   through whom. A person is forgotten after 40 s without news (75 s in a crowd).
4. **Sending.** Private text is sealed for the recipient (see `security-architecture.md`) and sent:
   - recipient known (direct or a fresh path learnt in the last 60 s): aimed along that path;
   - recipient unknown: handed to the phones in range, which carry it.
5. **Relaying.** Every packet starts with 5 hops (`startTTL`). Each phone that passes it on lowers the count.
6. **Store and carry.** A phone keeps up to 200 packets for others (at most 40 from one sender) for up to 24 hours
   (`holdTime`) and hands them over when the recipient shows up.
7. **Confirmation.** The recipient's phone sends an `ack` back. Only that ack turns a message into Delivered.

## Checked behaviour

| Area | What the code does | Verdict |
|---|---|---|
| Duplicate prevention | Each packet id is remembered (last 1,500 ids, in memory). A repeat is dropped, except a sender's retry, which is let through once to try another path. Conversations also refuse a message id they already hold. | Good. The id list is not saved, so after a restart an old packet could be relayed once more; the chat still shows it once. |
| Expiry | Carried packets and announcements expire after 24 h. Our own unsent message turns Failed after 10 minutes if nobody nearby took it, or after 24 h once a phone carries it. | Good |
| Offline queue | Unsent messages stay in the chat and are retried when the person appears (`flushOutbox`), and when the app opens. | Good |
| Reconnection | Lost links are dropped and scanning restarts; a refresh restarts the scan when the link list is full. | Good, untested on many phones |
| Concurrent links | 7 out-links plus any number of incoming ones. | Untested beyond 2 phones |
| Crowds | Quieter announcements, aimed private messages, thinned public messages, fair share per sender (PROTOCOL.md section 14). 133 protocol checks include a crowd simulation. | Simulated only |
| Network split | Two groups that never meet only exchange messages through someone who walks between them, within 24 h. | As designed |
| Photos and files | Sent in 700-byte chunks, at most 90 chunks (about 60 KB), only to people in direct range. | Works, slow |
| Message length | 180 bytes: about 180 letters in English, 90 in Arabic or Russian, 60 in Chinese or Japanese. | Known limit |

## Message statuses in the app

| Status | When it shows | Meaning |
|---|---|---|
| Waiting (clock) | Nobody to give it to yet | Still on your phone |
| Sent | Written over Bluetooth toward the recipient: to them directly, or to the next phone on a known path | Left your phone. Not proof of delivery |
| Carried by a phone nearby | The recipient is unknown, a nearby phone took it | Someone is carrying it for up to 24 h |
| Delivered | The recipient's phone sent its confirmation | Confirmed, end to end |
| Read | They opened the chat (only if both have Delivery receipts on) | Confirmed |
| Failed | Nobody took it in 10 min, or nobody delivered it in 24 h | Tap to retry |

Delivered is never shown without a confirmation from the other phone. Version 1.0.2 adds a line to Message info:
"Sent means it left your phone over Bluetooth. Delivered means their phone confirmed it."

## Known weaknesses (not fixed in 1.0.2)

1. Bluetooth runs on the main thread (`queue: .main`). With many phones around, Bluetooth events and screen drawing
   compete. Moving it to its own queue is planned for 1.1, with real-phone tests before and after.
2. Writes wait for a response, so photos are slow. Write without response with flow control is planned.
3. Only tested between 2 iPhones (30 Nov 2026). Relaying through a third phone, crowds and iPhone to Android are not
   tested on real hardware.

## Protocol changes

None in 1.0.2 apart from the privacy quick step (private packets no longer carry the sender's name; receivers use the
name they know). Older versions still read the packets; a stranger's first message may show "?" as the name on 1.0 or
1.0.1 until the two add each other.
