# Nearsend Chat protocol v2

Implemented identically by `NearsendChatiOS` (Swift) and `NearsendChatAndroid` (Kotlin). Both are tested against the
vectors below and against the same relay scenarios (`NearsendChatiOS/Tests/main.swift`,
`NearsendChatAndroid/app/src/test/.../ProtocolTest.kt`; both run in CI).
Not related to the Bitchat protocol.

## 1. Link layer (Bluetooth LE)

Every phone is both a **GATT server** (advertises the service) and a **GATT client** (scans, connects to everyone it finds). No pairing.

Discovery can be **one-sided**: for example an iPhone app in the background advertises its service UUID in the "overflow area",
which Android scan filters cannot see, so only the iPhone discovers the Android phone. A phone must therefore be able to answer over a
connection the *other* phone opened. There are two kinds of link, named by prefix:

- `out:<id>` — **we** connected to that phone's server. We send by *writing* to its packet characteristic and we receive what it *notifies*.
- `in:<id>` — **that phone** connected to *our* server and subscribed to our notify characteristic. We send by *notifying* it and receive what it writes.

A client first subscribes to the server's notify characteristic, then reads its identity, and only then counts the server as a neighbour.
Right after that it writes a `hi` packet (section 2), which is how the server learns who the subscriber is and can start sending to it.
A pair of phones that discovered each other has both an `out` and an `in` link to each other; sends use `out` and fall back to `in`,
and floods use **one link per neighbouring phone**.

| | UUID | Access |
|---|---|---|
| Service | `7A3C5E10-9D2B-4F6A-8C1E-4E4541525345` | advertised |
| Identity characteristic | `7A3C5E11-9D2B-4F6A-8C1E-4E4541525345` | read |
| Packet characteristic | `7A3C5E12-9D2B-4F6A-8C1E-4E4541525345` | write (with response) |
| Notify characteristic | `7A3C5E13-9D2B-4F6A-8C1E-4E4541525345` | notify (with the standard CCCD descriptor) |

Identity value (JSON): `{"id": "<device id>", "name": "<nickname>", "pk": "<base64 X25519 public key, 32 bytes>"}`.
A phone is a *neighbour* once its identity has been read. Signal strength (RSSI) of the link is polled every few seconds
(iPhone: every 6 s, every 30 s while saving battery). One write carries at most 512 bytes and one notification at most MTU−3 bytes,
so bigger packets are fragmented in both directions (below).

**Connection timeout (iPhone).** A link that has not become a neighbour within 20 s is closed, so a phone that walked away
mid-connect, or a device without our service, can be found and tried again.

**Battery saving (iPhone).** With Battery saver on, Low Power Mode on, or the battery at 20 % or less and not charging, the
phone scans 3 s out of every 9 s while it has at least one neighbour; with no neighbour it scans all the time. Advertising never stops.

## 2. Packets

JSON object, optional fields omitted when absent.

| field | meaning |
|---|---|
| `v` | protocol version, `2` |
| `t` | `hi` (link hello, never forwarded: `ttl` 1, carries `n` and `pk`) · `ann` (announce) · `msg` (direct message) · `pub` (public channel) · `ack` (delivery receipt) · `vfy` (QR verification proof, section 4) · `gm` (group message, section 5) · `sos` / `sosx` (SOS alarm on / off, section 6) · `post` (announcement, section 8) |
| `id` | unique packet id (for `msg`: the message id) |
| `src` | sender device id |
| `dst` | destination device id (`msg`, `ack`, `vfy`, `gm`); absent for broadcasts |
| `ttl` | remaining hops; the sender starts at **5** |
| `ts` | sender clock, ms since epoch (informational) |
| `n` | sender nickname: in `hi`, `ann`, `pub`, `post`, `sos`, `sosx` only. From build 22 (iPhone) and the matching Android version, `msg`, `gm`, `img` and `vfy` no longer carry it: receivers use the name from the sender's announcement, the group's member list or their saved chat. Older apps already fall back the same way. |
| `pk` | `ann`: base64 public key |
| `ct` | `msg`: base64 sealed text · `vfy`: base64 sealed one-time code (section 4) · `gm`: base64 sealed group JSON (section 5) |
| `tx` | `pub`, `post`: plain text · `sos`: optional plain note |
| `ref` | `ack`: id of the acknowledged packet · `sos`/`sosx`: alarm id (the same on every repeat) · `post`: announcement id |
| `ix`, `cnt` | `img`: index of this chunk and number of chunks in the photo (section 11) |
| `av` | `ann`: the sender's picture, `"<emoji>|<colour index 0-7>"` (section 10); absent = show the initial |
| `loc` | `sos`: `"lat,lon,accuracyMetres"` (decimal degrees, WGS84) when the sender shares a position; absent otherwise |
| `exp` | `post`: expiry, ms since epoch; receivers cap it at their own clock + 24 h |

Text in one packet is limited to **180 UTF-8 bytes** (cut on a character boundary). Private and group messages up to
2,000 characters are sent as several such packets (section 16); `pub`, `post` and `sos` texts stay at 180 bytes.

### Notification fragments
Each notification is `[seq][index][count][chunk…]` (one byte each; `seq` increments per packet per subscriber; chunk size is
MTU−3−3, using the central's maximum update length on iOS and the negotiated MTU on Android). The receiver appends chunks while
`seq` is unchanged and `index` is the next expected one; a mismatch drops the packet; the last chunk (`index = count−1`) completes it.
At most 255 fragments. Shared test vector: the bytes `00 01 … 09` with `seq` 7 and 4-byte chunks give
`07 00 03 00010203`, `07 01 03 04050607`, `07 02 03 0809`.

### Write fragments (iPhone, build 10 and later)
A write on an `out:` link is at most 512 bytes. Packets that fit are written whole, exactly as before, so older versions and the
Android app keep working for texts. Bigger packets (photo and voice chunks are about 1,200 bytes) are cut with the same
`[seq][index][count][chunk…]` framing, chunk size = the peripheral's maximum write length − 3. `seq` is never `0x7B`: a whole
packet is JSON and starts with `{` (`0x7B`), so the receiver tells a fragment from a whole packet by its first byte, and
reassembles fragments per sending phone. **Android does not reassemble write fragments yet**, so photos and voice notes from a
new iPhone to Android over an `out:` link fail until it does.

From 1.0.3 the message characteristic also allows writes without response. When the other phone's characteristic has that
property and a packet needs fragments, the iPhone sends the fragments without response (cut to the maximum write length
without response, paced by `canSendWriteWithoutResponse`), several per connection event instead of one reply per write.
Single-write packets (texts, receipts, announcements) still wait for a reply. A lost fragment drops that packet; photos and
voice notes are sent again when no receipt comes.

## 3. Relaying

- Every phone sends an `ann` (ttl 5) to its neighbours when a neighbour connects and then every **8 s**.
- A receiver ignores packets it has seen (`id` cache of the last 1500) or that it sent itself.
- `hops = 6 - ttl` as received (a direct neighbour's packet arrives with ttl 5, so hops = 1).
- Otherwise it handles the packet and, if `ttl > 1`, forwards it with `ttl - 1` to all neighbours except the one it came from.
  Packets with a `dst` that is a direct neighbour go only to that neighbour.
- `ann` creates/refreshes a peer entry (name, key, hops). Relayed peers not heard from for **40 s** are dropped; direct
  neighbours are dropped when the link is lost. Reach is therefore at most **5 hops**.
- `msg` for me: decrypt, show, reply with an `ack`. `pub`: show. `ack` for me: mark the message delivered.
  `vfy` for me: handled as in section 4 (no `ack`). `gm` for me: section 5 (with `ack`). `sos`/`sosx`: section 6.
  `msg`, `ack`, `vfy` and `gm` for someone else are forwarded like any packet (and carried, below). Unknown types are ignored
  (not forwarded). `post`: section 8.
- Messages to a peer whose key we do not have stay queued in the app and are sent when the peer appears (give up after 10 min).

### Store-and-forward (carrying messages to people who are away)
- A sender can encrypt to someone who is not in range if it has their key from earlier (a contact, a QR scan, or a group
  member it has heard from). It keeps a copy and also hands the packet to its neighbours. The app shows "relayed" if a
  neighbour took it, otherwise "sending".
- Every phone **holds** `msg`, `gm`, `ack` and `vfy` packets addressed to someone it does not currently know: at most **200**,
  each until `min(ts, now) + 24 h`; the oldest is dropped first. Held copies live in memory only (lost when the app restarts).
- When a neighbour connects, a phone sends it (a) the held packets addressed to that neighbour, then (b) all other held
  packets with `ttl` 5, so the neighbour carries them on. When an `ann` from a previously unknown id arrives, held packets
  for that id are sent towards it.
- A copy is dropped once it was sent over a direct link to its destination, when an `ack` for it passes through, or when it expires.
  Duplicates are harmless: receivers drop ids they have seen.

### Settings that change relaying
- **Pass on messages for others** off: the phone neither forwards nor holds other people's packets (it still sends,
  receives and carries its own). Other phones cannot tell.
- **Delivery receipts** are always sent (iOS from 1.0.3, Android from its next version). Before, a "Delivery receipts" switch
  could turn off the `ack` for `msg` and `gm`; senders then waited for good and carriers never dropped their copies. Phones
  on older versions with that switch off still send none. The switch is now called **Read receipts** and covers only the
  read receipts below.
- **Read receipts** (iOS from 1.0 build 2): when a private chat is open and unlocked on screen, the phone sends an `ack` whose
  `ref` is `r:` followed by the message id, once per received `msg`. It is an ordinary `ack`, so every phone carries and
  forwards it; a phone without read receipts finds no message with id `r:…` and ignores it. On receipt the sender shows the
  message as read. Not sent for groups, the public channel, or when Read receipts are off.

## 4. Direct-message encryption

```
shared = X25519(my private key, peer public key)
key    = HKDF-SHA256(ikm = shared, salt = "nearsend-chat-v2", info = sorted([myId, peerId]).join("|"), 32 bytes)
sealed = nonce(12 random bytes) || ChaCha20-Poly1305(key, nonce, plaintext = UTF-8 text, aad = message id) || tag(16)
```
`ct` is `base64(sealed)`. The message id is authenticated, so a ciphertext cannot be replayed under another id.

**Key pinning.** A phone keeps the first public key it learns for a device id (from a link, an announcement, a contact code or
a saved chat). An `ann` or a link that offers a **different** key for a known id is refused and logged as a possible
impersonation, so a nearby phone cannot take over a contact's id and receive their messages. Erasing everything on a phone
gives it a new id, not a new key for the old id.

**Fingerprint** = first 16 bytes of `SHA-256(public key)`, shown as 8 groups of 4 hex digits in two lines
(`AAA8 FFF7 03B5 0B22` / `97F4 F6E1 3508 F724`). People compare fingerprints in person and tap "Mark as verified",
or scan each other's QR code (below).

### QR verification (`vfy`)

The QR code is the JSON `{"nearsend":1,"id":<device id>,"n":<nickname>,"pk":<base64 public key>,"c":<one-time code>}`.
`c` is 8 random bytes as 16 hex digits, freshly made each time the QR is shown and kept in memory only (forgotten on restart).

1. **B scans A's QR.** B marks the fingerprint of the `pk` *from the QR* as verified (it saw it in person). If B already
   knows a different key for that id, B shows a warning instead.
2. B sends A a `vfy` packet: `dst` = A, `ct` = `base64(seal(c))` using the normal sealing above with **the key from the QR**
   and the `vfy` packet id as aad. If A is not reachable yet, B keeps it queued until A appears.
3. **A** opens it with the key it already knows for B (from `ann`/`hi`). A accepts only if it decrypts *and* `c` is one of
   the codes A itself showed; then A marks B's fingerprint as verified. One scan therefore verifies both directions.

A `vfy` sealed to any other key does not open at A and is dropped, so a relay or an impostor cannot fake it.

### Contact codes sent as text

"Share as text" sends the same JSON **without `c`**. Pasting it only adds an **unverified** contact (a name and id to
write to; encryption still uses the key learned over Bluetooth). Any `c` in pasted text is ignored, because text can be
forwarded and must never verify anyone.

### Test vector (generated with Python `cryptography`)

```
private key A  0102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f20
private key B  65666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f8081828384
public key A   07a37cbc142093c8b755dc1b10e86cb426374ad16aa853ed0bdfc0b2b86d1c7c
public key B   5714769d116bf76436ae74bc793d2c30ad1903c59ac5273805c7e2698b410c36
ids            alice (A), bob (B)         message id (aad)  m-1
derived key    ed8ca2aba1397ffeb4c22c4c2eeb86de13003eb87640dc3749cdd1bc58b4d756
nonce          c8c9cacbcccdcecfd0d1d2d3
sealed         c8c9cacbcccdcecfd0d1d2d3b7f7d3789adc70b46a831626878bc5809086ac2253d1ba553d06af4445a5b4c525
plaintext      "Hej världen 👋"
fingerprint A  AAA8 FFF7 03B5 0B22 / 97F4 F6E1 3508 F724
```

## 5. Groups (`gm`)

A group is an id (`g:` + UUID), a name and a member list chosen by whoever created it. There is no group key: every group
message is **sealed separately for each member**, exactly like a direct message (section 4), and sent as its own `gm` packet:

- `dst` = the member, `id` = `<message id>.<member id>` (unique per copy; the aad), `ct` = `base64(seal(json))` where
  `json` = `{"g":<group id>,"gn":<group name>,"m":[{"id":<device id>,"n":<name>}, ...all members incl. sender],"tx":<text>}`.
- The receiver opens it with the sender's known key, creates the group if it is new (taking the name and member list from
  the message), shows the text under the sender's name and answers with a normal `ack` whose `ref` is the packet id.
- Replies go to every member in `m` except yourself. Copies for members out of range stay queued (10 min, like direct messages).
- Leaving a group is local: the phone forgets it and ignores later `gm` packets for that group id.

## 6. SOS (`sos`, `sosx`)

An SOS alarm is a **public, unencrypted broadcast**, flooded like `pub` (ttl 5) so it reaches every phone around, including
phones that are not contacts.

- `sos`: `ref` = alarm id (random, fixed for the whole alarm), optional `tx` note (clipped to 180 bytes), optional `loc`.
- While the alarm is on, the sender repeats `sos` every **15 s** with a fresh packet `id` (so it passes the id cache and
  reaches phones that arrive later) and the latest position.
- `sosx`: same `ref`, sent once when the sender taps "I'm safe". Receivers mark that alarm as ended.
- Receivers group repeats by (`src`, `ref`), notify only on the first packet of an alarm, and show distance and compass
  direction from their own position when both phones have one.
- `loc` must be exactly three finite numbers, latitude -90…90, longitude -180…180, accuracy 0…100000 m, at most 80 bytes.
  An `sos` with any other `loc` is dropped: not shown, not passed on (iPhone 1.0.4). A missing `loc` is fine.
- Receivers keep at most 3 active alarms per sender and 30 in all (ended ones are removed first, then unconfirmed ones; a
  confirmed active alarm is never pushed out). An ended alarm stays ended: a repeat or replay of it does not ring again.

## 7. What this does **not** protect against (read before relying on it)

- **Not audited.** Custom protocol built from standard primitives; no third-party review.
- **Announcements are mostly unauthenticated.** Anyone can claim any id/name/key. A person in the middle could substitute a key
  until the two people compare fingerprints in person. Unverified chats are encrypted but not authenticated. Since iPhone
  1.0.4 `hi`/`ann` are signed (section 12), but the signature only counts for a contact whose code was scanned in person;
  other announcements cannot rename a saved contact.
- **No forward secrecy:** keys are long-lived; stealing a phone's key exposes recorded traffic to/from it.
- **Metadata is visible** to anyone in range and to relays: sender id/nickname, destination id, packet sizes and timing.
- **Public channel** messages are plain text. Since section 12 they are signed; unsigned ones (strangers, older apps) can still be spoofed.
- **QR codes can be photographed.** Someone who films your QR (with its one-time code) and gets their `vfy` to you before
  your friend does could be marked verified. Show the QR only to the person in front of you; codes die when the app restarts.
- No replay protection beyond the id cache; no rate limiting or spam control; relays can drop or delay packets.
- Bluetooth advertising reveals that a phone runs Nearsend Chat.
- **Phones can be followed.** The device id, public key and nickname never change and are sent in the clear (identity
  characteristic, `ann`, and `src` and `n` on packets), so a scanner can recognise the same phone over days even though
  iOS rotates the Bluetooth hardware address. Planned fix: `PRIVACY_PLAN_1.1.md`.
- **SOS alarms are public.** Anyone nearby can read the note and position. Since section 12 a fake alarm under a known
  person's name is shown as unconfirmed (never with a check), and an unconfirmed "SOS ended" cannot end a confirmed alarm.
  Anyone can still send unconfirmed alarms; the caps in section 6 limit how many. The alarm only reaches phones within 5 hops; it does not contact emergency services.
- **Group membership is not authenticated.** Any member can send a member list; there is no admin. Messages from someone
  who is not in the member list of a group we already have are dropped (iPhone 1.0.4). Members learn each
  other's device ids and names. Each copy is end-to-end encrypted, but a group of N people costs N packets per message.
- **Carried messages stay readable as metadata.** Phones that carry a message see who it is from and to and when, for up to
  24 h. They cannot read the text. Anyone can fill the 200-slot store with junk and push real messages out.
- **Internet relays see metadata.** With "Internet" on, the relay operators learn your IP address, when you send or fetch,
  the size of each packet and the topic of the receiver (a hash of their key; the same topic every time). They cannot read
  the packet or see who sent it. Anyone who knows a person's public key can compute their topic and send them junk or
  count how many packets they receive. Relays may drop or delay events.
- **Announcements are public, unauthenticated and stored.** Phones keep them until they expire and show them to people who
  arrive later; anyone can post under any name.

## 8. Announcements (`post`)

A public, unencrypted notice that stays around for a while (like a note on a board).

- Fields: `ref` = announcement id, `tx` (clipped to 180 bytes), `n`, `exp`. Flooded like `pub` (ttl 5).
- Every phone keeps up to **50** unexpired announcements (dropping the one that expires first) in memory and, when a
  neighbour connects, sends it a copy of each with a fresh packet `id` and `ttl` 1, so people who arrive later see them.
  With "Pass on messages for others" off, a phone only shares its own.
- Receivers group by `ref`, show each announcement once, and hide it after `exp` (capped at their clock + 24 h).
  The app offers 1, 6 or 24 h.

## 9. Internet relays (optional, Android; off by default)

When the user switches on "Internet", private packets (`msg`, `gm`, `ack`, `vfy`) for a contact who is **not** a Bluetooth
neighbour also go to public Nostr relays (NIP-01). Nothing else uses the internet: no `ann`, `pub`, `post`, `sos` and no
forwarding for others, and nobody appears "nearby" because of it.

- **Relays** (WebSocket): `wss://relay.damus.io`, `wss://nos.lol`, `wss://relay.primal.net`, `wss://offchain.pub`. A phone
  keeps a connection to each, retrying after 15 s, 30 s, … at most 5 min.
- **Topic** of a phone: `hex(SHA-256("nearsend-inet-v1" || public key))`, 64 characters. Not its device id.
- **Envelope.** The whole packet JSON (the same bytes as over Bluetooth, already end-to-end sealed) is sealed again to the
  receiver's public key: `ephemeralPk(32) || nonce(12) || ChaCha20-Poly1305(packet, aad = topic) || tag(16)`, key =
  HKDF-SHA256(X25519(ephemeral secret, receiver key), salt `nearsend-inet-v1`, info = `ephemeralPk || receiverPk`, 32 bytes).
  The relays therefore see neither the sender, the packet type nor the text.
- **Event** (kind **4243**, content = base64 of the envelope, tags `["t", topic]` and `["expiration", now + 24 h]`),
  signed with a **fresh throwaway** BIP-340 key per event, so events cannot be linked to a sender. A relay answers with `OK`;
  the app counts the packet as stored (shown as "relayed") when at least one relay says so.
- **Listening:** `["REQ","ns",{"kinds":[4243],"#t":[<own topic>],"since":<last connected − 15 min, at most 24 h ago>}]`.
  Events that fail to open (not for us, changed) are dropped. An opened packet goes to the normal receive path, but only
  `msg`/`gm`/`ack`/`vfy` addressed to this phone are accepted, and nothing is passed on into the Bluetooth mesh.
- **When it is used:** a packet whose destination is not a neighbour is held as in section 3 *and* published; packets still
  waiting are published again when the first relay connects. Contacts must already have exchanged keys (section 3).
- Limits: content at most 16,000 characters; the id cache (section 3) drops duplicates that arrive both ways.

## 10. Profile pictures (`av`)

A person's picture is an **emoji and a colour**, not an image: `"<emoji>|<colour index>"`, for example `"🦊|1"`. It is carried in the
`av` field of every `ann` (and forwarded with it), so it reaches everyone who learns about the person.

- Emojis come from a fixed list of 30 (Android `Avatars.EMOJIS`, in this order: 😀 😎 🤠 🥳 😺 🐶 🦊 🐼 🐸 🦄 🐙 🦋 🌵 🌻 🍀 ⭐ 🔥 ⚡ 🌈 🍕 🎸 ⚽ 🚀 🧭 ⛺ 🎧 📷 🏄 🚲 🌊);
  colour index 0 to 7 picks a gradient the app defines.
- A receiver accepts `av` only if it is exactly one of those emojis, `|`, and a colour 0 to 7. Anything else is ignored
  (the person is shown with their initial), so a sender cannot put arbitrary text or images on other people's screens.
- Phones that do not know `av` ignore it. Absent `av` means "no picture".
- **Hide me from strangers (iPhone).** With this switch on, `ann`, `hi` and the identity characteristic carry the name
  `Nearsend user` and no `av`. Receivers that already have a chat with that id keep showing the name and picture they saved.
  On by default for new installs from build 22; people who already used the app keep their setting.
  A contact code still carries the real name.


## 11. Photos (`img`)

Photos go **only to one direct Bluetooth neighbour**, end-to-end encrypted, in small chunks. They are never flooded, carried or sent
over the internet relays.

- **Compression.** The sender resizes the picture and encodes it as lossy WebP (Android: long side at most 800 px, at most about
  40 KB) or JPEG (iPhone: long side 640 px or less, at most about 14 KB, about 20 chunks). Receivers decode whatever the platform can read (both read JPEG and WebP).
  Re-encoding drops the camera metadata (GPS position included).
- **Sealing.** The WebP bytes are sealed like a message (section 4) with the photo id as `aad`: `nonce(12) || ciphertext || tag(16)`.
- **Chunks.** The sealed bytes are cut into pieces of 700 bytes. Each piece is an `img` packet with `ttl` 1, `dst` = the receiver,
  `ref` = photo id (the message id), `ix` = piece number, `cnt` = number of pieces (at most 90) and `ct` = base64 of the piece.
  The sender writes them one after another to the neighbour.
- **Photo ids.** A `ref` becomes a file name, so receivers accept only 1–128 ASCII letters, digits, `-`, `_` and `.`,
  without `..` (iPhone 1.0.4; Android must add the same check). A group copy's `ref` is `<message id>.<member id>`,
  73 characters with two UUIDs, so the limit must allow at least that.
- **Receiving.** A phone collects pieces by `ref` (at most 4 photos at once, dropped after 2 minutes without news) and accepts
  them only from someone whose key it has. When all pieces are there it opens the photo; if opening fails it throws everything away.
  `img` packets for someone else are ignored, never forwarded.
- **Receipt and retry.** On success the receiver sends an `ack` with `ref` = the photo id, **even when "Delivery receipts" is off**
  (without it the sender cannot tell a lost piece from success). If no receipt comes within 30 seconds the sender sends the
  whole photo again (new packet ids, same `ref` and `ix`; receivers ignore a photo id they already completed). After 4 tries it
  shows "failed" and the user can tap to try again.
- A photo waits (shown as "sending") until the person is in direct range, for at most 24 hours.
- Group chats and the public channel do not support photos.

### 11.0 Group photos and voice notes

In a group chat the sender seals one copy per member and sends it to that member when they are a direct neighbour,
exactly like a private photo. Each copy's `ref` is `<message id>.<member id>`, so the receipt counts toward "delivered"
the same way group text copies do, and the packet carries the optional field `g` (the group id, `g:...`). A receiver that
knows the group and has the sender as a member shows it in the group; otherwise it shows it in the private chat with the
sender (older versions and Android ignore `g` and do exactly that). `g` is not sealed: it is a random id, but it does reveal
that two phones share a group.

### 11.2 Documents

A document travels exactly like a photo (same sealing, chunks, receipts and group copies). Its plaintext is wrapped as
`"NSDOC1"`, one byte with the length of the file name in UTF-8 (at most 120), the name, then the file bytes, at most
62,000 bytes so the sealed copy stays within 90 chunks of 700 bytes. The receiver recognises the `NSDOC1` prefix, strips
folders and leading dots from the name and opens it in the system preview. Versions without document support show it as
a photo that cannot be displayed.

### 11.1 Voice notes

A voice note travels exactly like a photo (`img` chunks, sealed, to one direct neighbour, same receipt). The plain bytes
are an MPEG-4 audio file (`.m4a`: AAC, mono, 16 kHz, 12 kbit/s, at most 12 seconds, about 18 KB) instead of
an image. Receivers tell the two apart by the first box: bytes 4 to 7 are `ftyp` for audio, while JPEG starts with
`FF D8` and WebP with `RIFF`. Senders strip the empty `free` padding box Apple's writer adds before `mdat` and shift the
`stco` offsets back to match. Versions that do not know voice notes treat the bytes as a photo they cannot open.

## 12. Signed SOS and public messages (`sk`, `sg`)

Added 30 Nov 2026 (iOS 1.0.1 build 21; Android passes the fields on and must add checking). Stops anyone sending an SOS,
"SOS ended", a Nearby-channel message or an announcement under someone else's name.

**Signing key.** Each phone derives an Ed25519 key from its identity key, so it needs no storage and moves with the
transfer file: `seed = HKDF-SHA256(ikm = identity X25519 private key (32 bytes), salt = "nearsend-sign-v1", info = "ed25519",
length 32)`, Ed25519 private key = `seed` (RFC 8032). Vector: identity `0x01 02 … 20` → seed
`656da5f3fb672b7ab2c6e7b398634503e9b71d4ee5d36a3d91027a090a8408e1`, public key
`7066fffe09068b287b9f480090e1d8f1f104bf3e8fb4b60d72c8f1554b3f1f35` (checked by CryptoKit and an independent Python
implementation).

**Announcing it.** `ann` and `hi` carry `sk` = base64 of the 32-byte public key. Like the X25519 key, the first `sk` seen
for an id (or saved for a contact) is kept; a different one later is refused. The iPhone contact code (`nearsend:c:`,
base64url JSON `{i, k, n, s}`) also carries it as `s`; scanning that code **in person pins** the key, replacing one learned
over the air.

**Signed announcements** (iPhone 1.0.4). `hi` and `ann` carry `sg` over
`"nearsend-ann-v1" US t US src US ts US n US pk US sk US av` (same encoding as below). For a **pinned** key: valid → the
name and picture are confirmed and may update a saved contact; missing or wrong → dropped. For any other id the signature
is ignored (the key may have been planted), the announcement is used for routing, and it cannot rename a saved contact.

**Signing.** `pub`, `post`, `sos` and `sosx` carry `sg` = base64 of the 64-byte Ed25519 signature over the UTF-8 bytes of
`"nearsend-sig-v1" US t US src US ts US n US tx US ref US loc US exp`, where `US` is U+001F, missing fields are empty and
`ts`/`exp` are decimal. The packet id, `ttl` and `dst` are not signed (relays change them; kept announcements are re-sent
with new ids). Relays must pass `sk` and `sg` on unchanged.

**Checking** (receiver):
- Signing key known and `sg` valid → **signed**. A verified contact whose signing key was pinned in person gets a check.
- Signing key known and `sg` wrong → **forged**: `pub` and `post` are not shown, not passed on. `sos` and `sosx` are
  shown and passed on as **unconfirmed** (the key may have been planted before we heard the real phone; an SOS is never lost).
- No signing key known, or no `sg` (a stranger, an older app, or relayed by one that drops the field) → **unconfirmed**:
  shown (an SOS is never lost); SOS cards say "Couldn't confirm who sent this".
- A **signed** SOS can only be ended by a **signed** `sosx` from the same phone.
- `pub`, `sos` and `sosx` older than 15 minutes or more than 5 minutes in the future are dropped. Posts claiming to last
  longer than a day (plus 5 minutes) are dropped.

**Limits.** A signing key learned over the air is only "first seen". Comparing fingerprints proves the encryption key, not
the signing key: only scanning a contact code that contains `s` in person proves it. Contacts verified before 1.0.4 must
scan a new code to get the check on their SOS. Signatures link a phone's public messages to one key; the 1.1 privacy plan sends `sk` only inside
the encrypted handshake (`PRIVACY_PLAN_1.1.md`).

## 12a. Local rules that change nothing on the wire (iPhone)

- **Messages from strangers.** A stranger is a device id with no chat on this phone. Setting *Ask me* (default): their first
  `msg`, `img` or new group is kept as a request, shown without its text in notifications, and **no read receipt** is sent
  until the person taps Accept (delivery receipts still go out, as the router sends them). *Block*: such packets are dropped.
  *Allow*: they arrive like any other.
- **Friend nearby.** When a person with a private chat (not muted, not a request) becomes reachable after 30 minutes or more
  out of range, the phone shows a local notification, at most every 2 hours per person. Last-seen times are kept on the phone
  for 7 days.

## 13. Transfer file ("Move to another phone", iPhone)

A file the user makes and moves themselves (AirDrop, Files). Nothing is uploaded.

```
file   = "NSXFER1" || salt (16 random bytes) || rounds (UInt32, big-endian, 600000) || sealed
key    = PBKDF2-HMAC-SHA256(password UTF-8, salt, rounds, 32 bytes)
sealed = ChaCha20-Poly1305 combined box (nonce 12 || ciphertext || tag 16), aad = "nearsend-transfer-v1"
plain  = JSON {v: 1, deviceID, nickname, avatar?, key: base64 private key, state?: base64 chat file, photos: {id: base64}}
```

Restoring replaces the Keychain key, the device id, the name, the chat file and the photos, then restarts Bluetooth as that
identity. Readers refuse a file whose `rounds` is outside 100,000 to 5,000,000. Passwords must be at least 10 characters.
The same identity must not run on two phones at once (both would answer as the same id).

## 14. Crowds (iPhone, build 21 and later)

Nothing in this section changes a packet. It only changes how much each phone sends, so phones without it keep working with
phones that have it. Measured in the simulated crowd test (`Tests/main.swift`, section 13: 150 phones on a 150 m field, each
opening links to its 7 nearest phones within 30 m).

- **Crowd.** A phone counts as in a crowd with 6 or more phones in direct range, or 25 or more people known.
- **Links.** Each phone opens at most 7 Bluetooth links itself (other phones still connect to it), preferring strong signals.
  When full, every 90 s it swaps its weakest link for a phone it has not linked to in the last 10 minutes, or for one at least
  6 dB stronger. Links to contacts are never swapped out; a link to a phone that is also connected the other way goes first.
  While full, the scan restarts every 30 s so phones around are heard again.
- **Announcements (`ann`).** In a crowd a phone announces every other tick (about every 16 s instead of 8 s), passes other
  phones' announcements on only to 2 hops, and passes on each phone's announcement at most once per 20 s. People known only
  through others are forgotten after 75 s instead of 40 s. In the test this is about 35 writes per phone per tick, where a
  full 5-hop flood of each announcement costs hundreds. Consequence: in a crowd, the Nearby list shows people up to 2 hops
  away; contacts stay reachable further, because their keys are saved.
- **Public messages (`pub`, `post`).** A phone with 8 or more neighbours passes on a public message that did not come
  straight from its sender with a chance of max(0.75, 6.5 / neighbours). The sender's own neighbours always pass it on.
  `sos`, `sosx` and `ack` are always passed on. In the test this reaches at least 93% of the phones a full flood reaches
  with 12–23% fewer writes.
- **Private packets (`msg`, `gm`, `ack`, `vfy`).** A packet for someone not in direct range, but heard in the last 60 s,
  goes only to the neighbour their latest announcement came through. A packet the app sends again (same id: no receipt
  yet) is flooded as before, in case that path is gone. In the test a message two hops away and its receipt take 4 writes
  instead of about 250. A repeat of a message that arrives as several copies is confirmed once per 10 s.
- **Fair share.** Each phone passes on at most 30 packets at once from any one sender, refilled at one every 2 s; alarms,
  receipts and announcements are not counted. Of the 200 carried packets, at most 40 come from one sender, and of the 50
  kept announcements, at most 5.

Not done yet: Bluetooth work still runs on the main thread, and writes still wait for a response. Both need tests on real
phones. Android has the same packets but not yet these rules.

## 15. Live location, "Find my friend" (`loc`, iPhone 1.0.3 and later)

A private chat only. The sender chooses 15, 30 or 60 minutes; the receiver gets a notice with "Find" and a compass sheet
(arrow, distance, compass point, how old the position is).

- **Packet.** `t = "loc"`, `dst` = the friend, `ct` = the payload sealed exactly like `msg` (X25519, HKDF-SHA256,
  ChaCha20-Poly1305, `aad` = packet id). Relays see only that a `loc` packet goes to that id, like any `msg`.
- **Payload.** `v1;lat;lon;accuracy_m;until_unix` with 6 decimals for the position, or `v1;stop` when sharing ends early.
  The receiver drops anything with the wrong field count, an impossible position, accuracy of 10 km or more, or an `until`
  in the past; `until` is capped at 2 hours from now.
- **When.** Sent only while the friend is in reach (direct or through phones heard recently). It is never kept for later,
  never sent again and never acknowledged: an old position has no value. While sharing, the phone sends when it has moved
  5 m and 10 s have passed, and at least every 30 s.
- **Receiver.** Accepted only from a contact with a private chat who is not blocked. The position is kept in memory only,
  never saved, and forgotten when it expires, on "stop", or on Erase everything.
- **Older versions.** They do not know `loc` and do not pass it on, so live location needs phones on 1.0.3 or later
  along the whole path.

Tests: `Tests/main.swift`, section 16 (7 checks).

## 16. Long messages (`msg`, `gm` with `ix` / `cnt`, iPhone 1.0.3 and later)

A private or group message of up to 2,000 characters is cut into pieces of at most 180 UTF-8 bytes (preferably after a
space or line break in the last quarter of the piece). A message that fits in one piece is sent exactly as before.

- **Pieces.** Each piece is an ordinary `msg` or `gm` packet, sealed on its own, with `ref` = the message id, `ix` = its
  index from 0 and `cnt` = the number of pieces (2 to 50). Its id is `<message id>#<ix>` (group copy:
  `<message id>#<ix>.<member>`), and `aad` is that id, as for any packet.
- **Receiver.** Keeps pieces per sender and message id (in memory, for up to 24 hours), acknowledges each piece as usual and
  shows the message once, under the message id, when all pieces are there. A piece whose id does not match its `ref` and
  `ix` is ignored.
- **Sender.** The message counts as delivered when every piece has a receipt. When it sends the message again, only the
  pieces without a receipt go out.
- **Older versions** show each piece as its own message, in order, with whole words. They relay pieces like any `msg`.

Tests: `Tests/main.swift`, section 17 (11 checks).

