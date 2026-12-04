# Security architecture (iPhone)

Written 4 Dec 2026 from `MeshCrypto.swift`, `MeshRouter.swift`, `Platform.swift` (KeyStore) and `MeshService.swift`.
Nearsend has **not** been independently audited. The design is ours; the cryptography comes from Apple's CryptoKit.
Nearsend does **not** use the Noise protocol today; a Noise XX handshake is planned (`PRIVACY_PLAN_1.1.md`).

## Keys and identity

| Item | How it is made | Where it is kept |
|---|---|---|
| Identity key | X25519 private key, random, made on first launch | Keychain, `AfterFirstUnlockThisDeviceOnly`, never synced, never in backups |
| Signing key | Ed25519, derived from the identity key with HKDF-SHA256 (salt `nearsend-sign-v1`) | Not stored; derived when needed |
| Device id | Random UUID | App settings on the phone |
| Contacts' public keys | Learnt from their hello packet or QR code | In the chat file on the phone |
| Fingerprint | First 128 bits of SHA-256 of the public key, shown as 8 groups of 4 hex digits | Shown on the profile and My code |

Keychain writes add or update (never delete then add), every OSStatus is checked, and when the phone is still locked
after a restart the app waits for the Keychain instead of making a new identity.

**Move to another phone** writes a file encrypted with a password (PBKDF2, random salt checked with
`SecRandomCopyBytes`). Without the password the file is useless.

## Private messages, photos, voice notes and files

- Key: X25519 shared secret between the two identity keys, then HKDF-SHA256 (salt `nearsend-chat-v2`, info = both
  device ids, sorted), 32 bytes.
- Cipher: ChaCha20-Poly1305 with a random 12-byte nonce for every message, so a reused nonce is not a practical risk.
- Associated data: the message id, so a sealed message cannot be moved under another id.
- Phones that relay a message see only the sealed bytes.
- Group messages are sealed separately for each member with the same scheme.

## Public channel, announcements and SOS

These are **not encrypted**: everyone nearby can read them. They are **signed** with Ed25519. A message that claims to
come from someone you have verified but carries a wrong signature is dropped; one from a verified sender shows a check.

## Integrity and replay

- Poly1305 tag on every sealed message; Ed25519 signature on public ones.
- Packet ids are remembered (last 1,500, in memory) to stop loops and repeats; a chat never shows the same id twice.
  The list is not saved, so after a restart a recorded packet could be relayed once more, but it would still show once.

## What nearby phones can see

- That your phone runs Nearsend, your device id, your public keys.
- Your nickname and picture, unless Hide me from strangers is on (on by default for new installs since 1.0.2): then
  "Nearsend user".
- For each private packet: sender and recipient device ids, packet type, hop count, size and time. Not the content.
- Your device id does not change today, so a scanner could notice the same phone at different places.

## Known limitations

1. **No forward secrecy.** Each pair of people uses one fixed key. If a phone and its identity key are stolen, recorded
   radio traffic between that person and their contacts could be decrypted. Planned for Privacy 1.1.
2. **Fixed device id**, see above. Rotating ids every 15 minutes are planned for Privacy 1.1.
3. **First contact trusts the first key it sees** (trust on first use). Verify in person with the QR code to be sure.
4. **The chat file** on the phone relies on iOS data protection (`completeUntilFirstUserAuthentication`); it has no
   extra encryption of its own. App lock and locked chats use Face ID to hide the screens, not to encrypt the file.
5. **Not audited.** We say so in the App Store text and in the app.

## Logs

The app keeps the last 500 log lines in memory and writes them to the system log at info level. Lines carry shortened
ids (6 characters) and events, never message text, names or keys.

## SOS

Sent over Bluetooth to every phone nearby and passed on like other packets, signed but not encrypted, with your
position only if you switch it on. It works without internet. If no phone with Nearsend is near, nobody receives it.
It does not call emergency services, and the app says so on the SOS screen.
