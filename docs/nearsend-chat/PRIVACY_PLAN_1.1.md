# Privacy plan for 1.1: a changing Bluetooth id, a secure handshake and forward secrecy

Version 2, written 5 Dec 2026 (version 1: 29 Nov). Status: **plan, waiting for approval. Nothing is built.**
Applies to both apps (iPhone and Android) and changes the protocol to v3. Ships as its own release, 1.1, after 1.0.3.

## Already done since version 1

- Public messages, announcements and SOS are signed (Ed25519), so a fake SOS under a verified name shows (`PROTOCOL.md` 12).
- Private packets no longer carry the nickname (`n`), since 1.0.2.
- New installs show "Nearsend user" to strangers by default, since 1.0.2.

## The three problems left

1. **A phone can be followed.** iPhone and Android change their Bluetooth address every few minutes, but Nearsend sends
   the same device id (in `src` on every packet) and the same public key (in every `ann`) for the life of the install.
   A scanner at a station and one at a café can tell it is the same phone, every day.
2. **Anyone in range sees who is linked to whom.** Phones read each other's identity before any encryption, and every
   private packet says who it is for (`dst`). A relay or a scanner learns who writes to whom.
3. **No forward secrecy.** Every private message is sealed with the same long-term keys. If a phone is taken and its
   key extracted, every message ever recorded off the air for that phone can be opened.

## The plan

### 1. A Bluetooth id that changes

- Each phone uses a new random 16-byte mesh id every 15 minutes and at every launch. Packets carry only that id.
- The permanent device id and the long-term public key are never sent in the clear again.
- Bluetooth links and announcements change with the id, so two sightings more than 15 minutes apart cannot be linked.

### 2. A secure handshake between neighbours

- When two phones connect, they run a **Noise XX** handshake (X25519, ChaCha20-Poly1305, SHA-256): fresh keys first,
  then each side's long-term key inside the encryption.
- Only after it do phones show each other their key, nickname and picture, and only to contacts, or to anyone if the
  user chose to be visible to strangers.
- Everything on that link is then encrypted for the link as well: a passive scanner sees random ids and random bytes.
- Friends recognise each other by their key inside the handshake, so chats, verified contacts, receipts and the
  "friend nearby" alert keep working.

### 3. Forward secrecy for messages

**Recommended: keys that change every day.**

- Each phone makes a new "today key" (X25519) every 24 hours, signs it with its long-term key, and gives it to contacts
  during the handshake. It is also carried in announcements to contacts only.
- A private message is sealed with a fresh one-time key from the sender and the friend's today key. The sender deletes
  the one-time key at once, and each phone deletes its today keys after 48 hours (messages are carried for at most 24).
- Result: a phone taken today cannot open messages recorded more than 2 days ago.
- If the friend's today key is unknown (never met since the change), the message falls back to the long-term key, and
  the app says so in Message info.

**Alternative: a full Double Ratchet (as in Signal).** A new key for every message, and it also heals after a stolen key.
It is much harder over a mesh, where messages arrive late, twice or out of order, and for groups. About 2 more weeks.
It can come later on top of the recommended design.

### 4. Hiding who a private message is for

- `dst` is replaced by a **mailbox tag**: a short value made from the two friends' shared key and the current
  15-minute period. Only the receiver recognises it; relays and scanners see a different random value every period.
- Cost: relays can no longer aim a private message at the path the receiver was heard on (the crowd rule in
  `PROTOCOL.md` 14), so private messages are flooded again, within the existing fair-share limits. In big crowds this
  means more Bluetooth traffic.
- Applies to `msg`, `gm`, `img`, `ack`, `vfy` and live location (`loc`).

### 5. Old and new versions side by side

- Packets get `v: 3`. Version 1.1 still reads and sends v2 for one release, only to phones that announce v2, so nobody
  on 1.0.x is cut off at once.
- The release after 1.1 drops v2 and shows "Update Nearsend Chat to chat with this person" for old phones.
- Android must ship v3 in the same release window, or iPhone and Android stop talking privately.

## Decisions for you

| Question | Recommended | Other choice |
|---|---|---|
| Forward secrecy | Keys that change every day (about 2 days of exposure) | Full Double Ratchet, 2 more weeks |
| Who a message is for | Mailbox tags, private messages flooded again | Keep aiming in crowds, but relays then see a stable link between two phones |
| How long the id stays | 15 minutes | 5 minutes (more private, more reconnects, more battery) |
| Old versions | Read v2 for one release | Cut off at once (simpler, but strands 1.0.x users) |

## Work and time

| Part | Time |
|---|---|
| Final design, Noise parameters, shared test vectors | 2 to 3 days |
| iPhone: rotating id, handshake, today keys, mailbox tags, v2 compatibility | 6 to 8 days |
| Android: the same | 6 to 8 days |
| Tests: shared vectors, simulated meshes, then 2 to 3 real phones, iPhone and Android, old and new versions | 4 to 5 days |
| **Total** | **about 3½ to 4½ weeks** |

The code can be written fast; testing on real phones is the real limit, since the simulator has no Bluetooth. This is the
riskiest change so far: if it is wrong, phones stop finding each other. It needs a TestFlight round with several people
before release.

## Done when

- A scanner left in a room for an hour cannot link two sightings of the same phone more than 15 minutes apart.
- A scanner cannot tell who writes to whom.
- With a phone's keys taken today, messages recorded off the air 3 days ago cannot be opened.
- Two friends still see each other, chat, verify and get receipts; a friend 3 hops away still gets private messages,
  photos and live location.
- iPhone and Android, and v2 and v3, pass the real-phone test plan.
- The privacy page, the security page and App Review notes describe the new behaviour.
