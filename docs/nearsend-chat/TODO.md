# Nearsend Chat: to-do list

Started 30 Nov 2026. Shipping steps for each release live in `IOS_LAUNCH.md`; this file keeps the work that waits for later.
**Who:** ME = Claude can do it, YOU = needs you (accounts, phones, decisions).

## Now: 1.0.1 (build 23) submitted for review on 30 Nov 2026

- [x] App Review approved 1.0.1: "Ready for Distribution" in App Store Connect on 30 Nov 2026 (released automatically).
- [x] YOU: tested build 23 on two iPhones, works (30 Nov 2026). Still to do: a third phone for relaying and "Crowds".
- [x] Radar centring fix and Keychain safety fixes are in build 23.
- [ ] ME: fix whatever the real-phone test finds, in the next version.
- [x] Version 1.0.1 created with build 23, new name "Nearsend: Offline Messenger", subtitle, keywords, description,
      promotional text, What's New, and the 16 pictures from `screenshots/upload-1.0.1/`. Submitted 30 Nov 2026.
- [ ] YOU: if you want "Zakab" as the developer name: register the company, get a D-U-N-S number, ask Apple to convert
      the account to an organization. Individual accounts always show the legal name.

## Later: privacy

- [x] **Quick step** merged into `ios-app` for 1.0.2 (30 Nov 2026). Website privacy page to republish with the release.
- [ ] ~~Quick step~~ (kept below for reference; branch `privacy-quick-step`, commit 8fbf0a1). Private packets
      (`msg`, `gm`, `img`, `vfy`) stop carrying the sender's name, on iPhone and Android; receivers use the name they know.
      "Hide me from strangers" is on by default for new installs. 133 protocol checks pass.
      Before merging: look at a fresh install in the simulator (Privacy switch on; Nearby and the channel show
      "Nearsend user" for people who have not swapped codes) and decide; then merge into `ios-app`, republish the website's
      privacy page (`PRIVACY.md` already describes it), and say it in the next "What's New".
      Also change the onboarding name page: it says "People nearby see this name", untrue with the switch on.
- [ ] **Privacy 1.1: a Bluetooth ID that changes over time** (about 2½–3½ weeks, its own release). Plan in
      `PRIVACY_PLAN_1.1.md`: rotating mesh id every 15 minutes, identity only inside an encrypted handshake (Noise XX),
      trial decryption for private messages, protocol v3 with one release of v2 compatibility. iPhone and Android, then
      tests with 2–3 real phones, iPhone ↔ Android and old ↔ new versions.

## Later: crowds, part 2 (needs real phones)

- [ ] Move Bluetooth work off the main thread (its own queue), so screens stay smooth with many phones.
- [ ] Faster writes: write without response with flow control (photos and documents about 2–3 times faster).
- [ ] Android: the crowd rules of `PROTOCOL.md` section 14 (link cap and rotation, quieter announcements, aimed private
      messages, thinned public messages, fair share).

## Next version (after 1.0.1)

- [x] Build 24 (1.0.2) uploaded to App Store Connect, 30 Nov 2026.
- [x] New App Store pictures in "brand blue" (style A, 4 Dec 2026): 8 for iPhone (6.9 and 6.3 inch) and 8 for iPad
      (13 inch), from real screens (`screenshots/compose4.py`). Uploaded to the 1.0.2 draft; live when 1.0.2 is approved.
- [ ] Later: captions in other languages (the pictures are English in every country today); an iPad layout that uses the
      space, so iPad pictures look less empty.
- [x] Screenshots: the live iPhone page showed the old 1.0 set because the 1.0.1 pictures went into the 6.3-inch slot
      only and the 6.9-inch slot kept the old ones. Version 1.0.2 created 4 Dec 2026; its 6.9-inch slot now holds the
      8 new pictures (`screenshots/upload-1.0.2/iphone-6.9/`, 1320x2868). Goes live when 1.0.2 is approved.
- [x] Build 25 (1.0.2) uploaded 4 Dec 2026: adds Sent/Delivered explanation, 3 missing translations, SOS pulse
      respects Reduce Motion. Use build 25 for 1.0.2.
- [ ] YOU: install build 24 from TestFlight on 2 phones: picture menu, Invite your crew, connection check, closed-app
      notice (swipe the app away with notifications on), Hide me on a fresh install.
- [x] Version 1.0.2 prepared in App Store Connect (5 Dec 2026): build 25 attached; 12 languages (English, Swedish,
      Spanish, French, German, Portuguese, Italian, Arabic, Turkish, Russian, Chinese, Japanese) with name, subtitle,
      promotional text, description, keywords and What's New from `metadata/all-1.0.2.json`, each checked after a reload;
      privacy link copied to every language; brand blue pictures for iPhone and iPad.
- [ ] YOU: test build 25 on TestFlight, then give the go-ahead to submit 1.0.2 (Add for Review).
- [ ] With the release: republish the website privacy page (closed-app notice) and SECURITY.md.

- [x] Picture menu in chats: Reply, Reply privately (groups and the Nearby channel), Forward, Copy, Save to Photos
      (add only permission). Done on iPhone, 30 Nov 2026, not in a build yet.
- [x] Settings › Notifications: "Nearby channel" switch. Off: the channel is hidden in Chats, keeps no new messages
      and gives no notifications; the phone still passes channel messages on. Done on iPhone, not in a build yet.
- [x] Website: privacy page republished with the Photos add only permission (30 Nov 2026).
- [ ] Android: the same picture menu and the Nearby channel switch.
- [ ] Android idea: "Share the app" offline. The app sends its own APK to a nearby Android phone (Quick Share or
      Wi-Fi Direct; plain Bluetooth is too slow for a file this size). Not possible on iPhone: apps install only from
      the App Store.

- [x] 1.0.2: page titles and the Language row fit at the largest text sizes.
- [x] 1.0.2: rating prompt after the 3rd and 25th message that reaches a friend (iOS decides if it shows).
- [x] 1.0.2: "Invite your crew" card under the radar when nobody is in range (design A), opens the QR and Share link.
- [ ] Crashes: check Xcode Organizer after each release (no in-app reporting, no servers).
- [x] 1.0.2 (from competitor reviews): Connection check sheet ("Not finding anyone?") with a live checklist and tips.
- [x] 1.0.2 (from competitor reviews): "Nearsend is closed" notification when the app is swiped away (best effort;
      iOS does not always give the app that moment). YOU: check it on a real phone with notifications on.
- [ ] 1.1: Find my friend compass (most requested feature in competitor reviews); needs an outdoor test with 2 phones.
- [ ] Store text: say plainly what competitors are criticised for and Nearsend avoids: no account, no ads, messages
      kept 24 hours until delivered, Save pictures.

## Later: Android

- [ ] Signed SOS and public messages (`PROTOCOL.md` section 12): signing and checking, like iPhone.
- [ ] Test with iPhones (text, photos, voice, SOS), then the Google Play listing; the website says "Coming soon".

## Later: other

- [ ] YOU: create a GitHub organization; ME: move the repository there and update remotes and links.
- [ ] YOU: China mainland in App Store Connect: a security assessment and an AI-content declaration by 31 Jan 2027, or
      remove China mainland in Pricing and Availability.
- [ ] Before April 2027: builds must use the iOS 27 SDK (Xcode 27); Apple's warning ITMS-90725 on build 21.
- [ ] Website (optional): videos for the other 5 scenes (Higgsfield, 35 credits each, 175 in all).
- [ ] Website: ask Google to index `/blog/bluetooth-mesh-messaging/` (the daily request limit was reached on 30 Nov).
- [ ] Support page: when 1.0.1 is live, add a question about crowds ("Why do I see fewer people in a big crowd?") to
      `SUPPORT.md` and rebuild the website.
