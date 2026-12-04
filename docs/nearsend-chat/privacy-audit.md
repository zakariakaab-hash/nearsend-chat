# Privacy and App Store compliance audit (iPhone)

Written 4 Dec 2026 against `ios-app` (1.0.2, build 24) and the live 1.0.1 listing.

## Permissions

| Permission | When it is asked | Text shown by iOS (English) | Used for | If refused |
|---|---|---|---|---|
| Bluetooth | First Continue in onboarding | "Nearsend Chat uses Bluetooth to find and message people near you without internet." | Everything | Card on Nearby with Open Settings |
| Notifications | Right after you send your first message | (system text) | New messages, SOS, closed-app notice (so that notice only works once notifications are allowed) | Card in You › Notifications with Open Settings |
| Location, when in use | First Location share or SOS location switch | "Only used when you share your location in a chat or send an SOS…" | Location pin, SOS position and distance | "Location is off" with Open Settings |
| Camera | First photo taken or QR scan | "Used when you take a photo to send in a chat or scan a friend's QR code. Nothing is uploaded to a server." | Photos, QR codes | Message with Open Settings |
| Microphone | First hold of the voice button | "Only used while you hold the microphone button to record a voice message." | Voice notes | "Microphone is off" with Open Settings |
| Photos, add only | First Save on a picture | "Only used when you save a picture from a chat to your Photos." | Save | "Couldn't save the picture" with Open Settings |
| Face ID | Turning on App lock or locking a chat | "Nearsend Chat uses Face ID to open the app or chats you have locked." | App lock | Passcode fallback |

No permission is asked at first launch except Bluetooth, which the app cannot work without. All texts exist in the
12 languages (`InfoPlist.strings`). The photo picker needs no permission.

## Data

| Question | Answer | Evidence |
|---|---|---|
| Data collected by the developer | None | No servers, no analytics, no third-party SDKs (no packages in `project.yml`) |
| Tracking | No | `NSPrivacyTracking` false, no tracking domains, no ATT prompt |
| Privacy manifest | UserDefaults with reason CA92.1 (app's own settings) | `PrivacyInfo.xcprivacy`; no file-timestamp, boot-time or disk-space API is used |
| App Store privacy label | "Data Not Collected" | Matches the above |
| Where chats live | Only on the phone, excluded from iCloud backups | `excludeFromBackup` on the chat file and photos folder |
| Deleting data | You › Account › Erase everything (also a triple-tap panic wipe): chats, keys, settings, new identity | `wipeAll()`, `KeyStore.wipe()` |
| Privacy policy | https://chat.nearsend.app/privacy/ (also linked in the app) | Republished 30 Nov 2026 with the Photos permission |
| Terms | Community rules shown before the name page; Apple's standard licence | Onboarding |
| User-generated content (guideline 1.2) | Rules accepted in onboarding, offensive words hidden by default, message requests from strangers, block and report on every profile, reports to support@nearsend.app | In the app |

## Findings

1. **Privacy policy page needs one more update after 1.0.2 ships**: it should mention the "Nearsend is closed"
   notification (local only, nothing sent anywhere). Low risk; needs your OK to publish.
2. **The nickname is visible to strangers when Hide me is off.** The app and the policy say so. Fixed device id: see
   `security-architecture.md`.
3. **SOS is not encrypted** (it has to reach everyone). Said on the SOS screen and in the policy.
4. No issues found that would block App Review. Not checked: the China mainland security assessment and AIGC
   declaration that App Store Connect asks for by 31 Jan 2027 (in `TODO.md`).
