# Privacy plan for 1.1: a Bluetooth identity that changes over time

Written 29 Nov 2026. Status: **plan, not started.** Applies to both apps (iOS and Android) and changes the protocol to v3.

## The problem

iPhone and Android already change their Bluetooth hardware address every few minutes, so the radio alone cannot be
followed. Nearsend Chat undoes that protection, because every phone sends three things that never change, in the clear:

- the **device id** (a random UUID made once at install), in the identity characteristic and in `src` on every packet;
- the **public key**, in the identity characteristic and every `ann`;
- the **nickname and picture**, in `ann` and in `n` on packets (unless "Hide me from strangers" is on).

Anyone with a Bluetooth scanner can record them and see that the same phone was at the station at 8:02 and at the café at
9:15, every day. For an app that promises privacy, this is the most important gap (`PROTOCOL.md` section 7).

## The fix

1. **Rotating mesh id.** Each phone uses a new random 16-byte id every 15 minutes and on every launch. Packets carry only
   that id in `src` and `dst`. The permanent device id is never sent in the clear.
2. **Identity only inside an encrypted handshake.** When two phones connect they run a Noise XX handshake (ephemeral
   X25519, then each side's long-term key inside the encryption). Only after it do they show each other their permanent
   key, nickname and picture. A passive scanner sees random ids and ephemeral keys only. (An active attacker who connects
   can still learn the identity of a phone that talks to strangers; "Hide me from strangers" then sends "Nearsend user".)
3. **Friends recognise each other.** After the handshake each phone maps "this mesh id is Maja (key K)". Chats, verified
   contacts, receipts and the friend-nearby alert keep working. The mapping is kept in memory and dropped when the id
   rotates.
4. **Friends further away.** A private message to someone several hops away is sent with no `dst`: each phone tries to
   open it with its own key and only the right one can. Relays no longer learn who writes to whom. Cost: one failed
   decryption per carried message per phone, which is cheap for the 200-message store.
5. **Announcements.** `ann` carries the mesh id, an ephemeral key and "Nearsend user" by default; the nickname and picture
   go only to people who completed the handshake. The Nearby radar still shows how many phones are near.
6. **Public messages and SOS** keep the sender's chosen name but are **signed** with the long-term key (Ed25519 derived
   keys), so a fake SOS under someone else's name is detected. The signature does not reveal the key to strangers.
7. **Packets stop repeating the nickname.** `n` is dropped from `msg`, `gm`, `img`, `ack` and `vfy`.
8. **Versions side by side.** Packets get `v: 3`. New apps read v2 for one release so people on 1.0 are not cut off, and
   show "Update Nearsend Chat to chat with this person" for v2-only phones after that.

## Work and time

| Part | Time |
|---|---|
| Final design, Noise parameters, test vectors (Python) | 1–2 days |
| iOS: rotating id, handshake, trial decryption, signed public packets, v2 compatibility | 4–6 days |
| Android: the same | 4–6 days |
| Tests: shared vectors, simulated meshes, then 2–3 real phones, iPhone ↔ Android, old ↔ new versions | 3–5 days |
| **Total** | **about 2½–3½ weeks** |

The code can be written quickly; testing on physical phones is the real limit (the simulator has no Bluetooth). It is the
riskiest change so far: if it is wrong, phones stop finding each other. Ship it as its own release (1.1), not inside 1.0.1.

## Small step that can ship earlier (about a day)

- Stop sending the nickname in every packet (`n`); keep it only in `ann`.
- Turn "Hide me from strangers" on by default.

This does not stop tracking by id, but it stops the name from leaking in every packet.

## Done when

- A scanner left in a room for an hour cannot link two sightings of the same phone more than 15 minutes apart.
- Two friends still see each other, chat, verify and get receipts; a friend 3 hops away still gets private messages.
- A fake SOS under another person's name shows as unverified.
- iPhone ↔ Android and v2 ↔ v3 pass the real-phone test plan.
