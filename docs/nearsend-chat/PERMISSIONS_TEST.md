# Permissions: what the app asks, and how to test it on a real iPhone

Updated 29 Nov 2026 for 1.0.1 build 20; still true for build 23 (no permission changes since). Nearsend Chat uses **Bluetooth only** to reach phones nearby. It does **not** use Local Network,
Bonjour or MultipeerConnectivity, and it never saves to the photo library, so `NSLocalNetworkUsageDescription`,
`NSBonjourServices` and `NSPhotoLibraryUsageDescription` are deliberately absent (adding them would show a needless prompt
or fail review). Photos are picked with the system photo picker, which needs no permission.

## The rule

Every permission goes through one rule (`PermissionStep` in `Sources/Models/Models.swift`, tested in `Tests/main.swift`):

| State | What the app does |
|---|---|
| Not asked yet | iOS's own prompt straight away, at the moment the feature is used (no extra dialog of ours) |
| Allowed | Uses the feature straight away |
| Denied | An alert drawn like iOS's own prompts (stacked buttons of one style): it's off, **Open Settings** / Not now |
| Restricted (Screen Time, profile) | The same kind of alert saying it's blocked on this iPhone, **OK** only (the app's Settings page can't change it) |

## When each one is asked

| Permission | Asked when | Explained first | Denied / off |
|---|---|---|---|
| Bluetooth | End of onboarding (Continue on the name page) | By the onboarding pages | "Bluetooth is not allowed" → Open Settings. Bluetooth switched off: iOS's own alert ("would like to use Bluetooth for new connections", Settings / Close); "Turn on Bluetooth" on Nearby and You → Bluetooth shows it again |
| Location (while using) | Attach my location in SOS, or Location in a chat (the pin is sent once allowed) | No | Refused → Open Settings; the SOS switch turns itself off. Location Services off → Turn on Location Services |
| Camera | Take a photo in a chat, or Scan a QR code | No | Open Settings |
| Microphone | First hold of the voice button | No (then hold again) | Open Settings |
| Photos (add only) | First Save on a picture in a chat | Yes, the picture is saved after Allow | "Couldn't save the picture" → Open Settings |
| Notifications | After you send your first message in a chat | No | You → Notifications shows "Notifications are off" with Open Settings |
| Face ID | Turning on App lock, or opening a locked chat | The switch itself | Falls back to the passcode |

## Reset so the prompts show again
- Quickest: delete Nearsend Chat and install it again from TestFlight (resets every prompt for this app).
- Or Settings › General › Transfer or Reset iPhone › Reset › **Reset Location & Privacy** (resets every app).
- The simulator can't test Bluetooth or a phone-wide Location Services switch: everything below needs a **real iPhone**.

## Checklist (real iPhone, fresh install)

| # | Do | Expect |
|---|---|---|
| 1 | Open the app the first time | No iOS prompt at all during the first onboarding pages |
| 2 | Name page → Continue | iOS's Bluetooth prompt straight away (no dialog of ours). Tap Allow. The page shows the community rules line |
| 3 | Look at Nearby | No notifications prompt yet; Bluetooth shows On |
| 4 | Turn Bluetooth off in Control Center, reopen the app | iOS's own alert (Settings / Close). Settings opens Bluetooth; switch it on and the other phone reappears. Nearby → Turn on Bluetooth shows the alert again |
| 5 | Settings › Nearsend Chat › Bluetooth off, reopen | "Bluetooth is not allowed" → Open Settings opens the app's page |
| 6 | Open a chat, send a message | About a second later: iOS's notification prompt |
| 7 | Send another message | No second notifications dialog |
| 8 | Tap + › Camera in a chat | iOS prompt → Allow → camera opens |
| 9 | Settings: camera off, tap + › Camera again | "Camera is off for Nearsend Chat" → Open Settings. No black screen |
| 10 | You › My code area › Scan (or Chats › + › Add contact › Scan) with camera off | Same "Camera is off" dialog; the Scan button never disappears |
| 11 | Hold the voice button the first time | iOS prompt → Allow → hold again records |
| 12 | Settings: microphone off, hold the button | "Microphone is off" → Open Settings; nothing records, nothing freezes |
| 13 | SOS › Attach my location on | iOS prompt with the map. Also: chat › + › Location → Allow → the pin is sent without tapping again |
| 14 | Tap Don't Allow in iOS's prompt | The switch turns back off |
| 15 | Settings › Privacy & Security › Location Services off, then the switch on | "Location Services is off" → Turn on Location Services → iOS alert → Settings |
| 16 | Screen Time › Content & Privacy › Camera (or Location) not allowed, then use it | "Blocked on this iPhone" → OK only |
| 17 | Settings › Nearsend Chat › Notifications off, open You › Notifications | "Notifications are off" with Open Settings |
| 18 | You › Privacy › App lock on, background, reopen | Face ID; cancel → Unlock button; passcode works too |
