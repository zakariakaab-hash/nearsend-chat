# AI tester report: iPhone app 1.0.3, 7 December 2026

20 AI testers, each playing a different user, tested the iPhone app (version 1.0.3, build 28 source). They used 25 simulator
screenshots (demo data, light and dark, largest text size, Arabic, German, Russian, Japanese) and read the code behind
each screen. The most serious claims were then checked in the code by the main session and by the protocol-reviewer
agent. Severity: **Critical** = harms users or crashes; **Major** = blocks or misleads a type of user; **Minor** = polish.

**Limits of this test:** no real Bluetooth (simulator), no taps by the testers (screenshots + code), and nothing was run
on a real phone. "Confirmed" means a person or the reviewer agent found it in the code.

**Security:** 10 security findings (2 Critical, 5 Major, 3 Minor) are kept out of this public repository until they are
fixed: see `plans/SECURITY_FINDINGS_2026-12-07.md` on the Mac (the `plans/` folder is ignored by git). They include a
remote crash that one nearby phone can trigger, so they should be fixed before anything else.

## Verdicts by tester

| Tester | Would keep using it? |
|---|---|
| First-time user | Gets through onboarding, leaves if no friend has it |
| Festival-goer | Yes for texts; voice notes and failed messages are rough |
| 71-year-old, largest text | No: onboarding text is cut off |
| Blind VoiceOver user | Only with help |
| Arabic speaker | Yes |
| Japanese / Russian / German | Yes |
| Privacy-focused journalist | For coordination, not for protecting sources |
| Parent | Maybe, after changing settings |
| Hiker using SOS | Half-trustworthy: no sign anyone heard the SOS |
| Hiker saving battery | Not as-is |
| Dark-mode user | Mostly yes |
| Chaos gremlin | No crashes from user input; silent text cuts |
| School-trip organizer | No, for 25 kids |
| Apple App Review | Not an outright reject, but likely questions |
| iOS designer | Yes, wants fixes |
| Colour-blind user | Yes |
| WhatsApp switcher | Yes for no-signal places; misses search and swipe-to-reply |
| Security tester | No, until the security items are fixed |
| Stability engineer | Will freeze in big crowds |
| Copy editor | Yes |

## Fix first (confirmed, ranked)

1. **Security items** in `plans/SECURITY_FINDINGS_2026-12-07.md` (remote SOS crash first).
2. **Contact code silently replaces a friend's saved key** (MeshService.swift:473-474). A pasted or scanned code for an
   id we already know overwrites the key with no warning, and scanning marks it verified. Confirmed by main session and reviewer.
3. **Whole chat history rewritten on the main thread on every change, and no history cap** (MeshService.swift:1321-1330,
   655-664). In a crowd the Nearby channel grows without limit and each save gets slower: stutter, then memory kills.
   Confirmed (save on main). Fix: snapshot and write off the main thread; cap the channel (e.g. 500) and chats.
4. **Retry does nothing in the Nearby channel** (MeshService.swift:549-556, 578: `flushOutbox` skips the public channel).
   Confirmed.
5. **App lock doesn't hide the app switcher** (NearsendChatApp.swift:40 locks only on `.background`). Confirmed.
6. **Erase everything leaves message notifications** in Notification Center (no `removeAllDeliveredNotifications`
   anywhere). Confirmed.
7. **Largest text size: onboarding cut off ("CHAT WITHOU…"), SOS button pushed off screen, tab bar covers rows**
   (OnboardingView.swift:27-45, SosView.swift:60-62). Confirmed in screenshots 23 and 24.
8. **"You" tab shows the wrong word in French, Japanese, Russian, Chinese** (あなた / Vous / Вы / 你 instead of 自分 /
   Moi / Профиль / 我的): two rows share the English key "You" (`tab_you` line 4, `lbl_you` line 128). Confirmed in
   screenshot 15. Also duplicated: "Every phone is a relay", "End-to-end encrypted", "{n} min left". Add a duplicate-key
   check to `i18n/generate.py`.
9. **SOS gives no sign that anyone received it or that nobody is in range** (SosView.swift:73-77,
   MeshService.swift:1162-1181), the 15 s repeat is a plain Timer that likely stops when the phone locks
   (MeshService.swift:1167, needs a real-phone test), "I'm safe" is sent once and received alarms never expire.
10. **Stranger photos are shown in full**, even in a message request, above the Accept/Block bar (ThreadView.swift:550-551,
    MeshService.swift:996-1004). Fix: blur photos from people who aren't contacts until tapped.

## Major, by area

**Safety and moderation (App Review 1.2)**
- Help says "long-press a message › Report", but the message menu has no Report or Block (IdentityView.swift:365 vs
  ThreadView.swift:572-585).
- Report is a pre-filled email with only name and id, never the message; nothing happens without a Mail account
  (FeatureViews.swift:23-64).
- SOS notes from strangers have no Report/Block and skip the word filter (SosView.swift:240-258).
- Leaving a group request doesn't block the inviter, who can re-add with a new group (ThreadView.swift:334-340).
- Public channel is on by default; "Nearsend user" senders can't be told apart; Block/Report only by tapping a name.
- No age or parent information; check which privacy policy the app links (repo `PRIVACY_POLICY.md` is still bitchat's).
- One-device reviewer sees an empty app; screenshots show demo data and the "Demo data" label (use `-storeScreenshots YES`).

**Privacy**
- Forwarding a private message to the Nearby channel is one tap with no warning (ThreadView.swift:480-483).
- "Hide text in notifications" still shows the sender's name and is off by default (MeshService.swift:98, 991, 1006).
- Erase is three screens deep; the shortest auto-delete is 1 day.

**Messages and composer**
- Nearby channel counter counts bytes but says "characters"; Send stays enabled over the limit and the end is silently
  cut; a reply quote can eat the reply (ThreadView.swift:280-308, MeshService.swift:525, Models.swift:198-204).
- Long private messages are cut silently at 50 pieces (MeshRouter.swift:46-48, 148-162).
- Voice notes: holding past 12 s or drifting back while cancelling starts a second recording; slide-to-cancel is
  impossible in Arabic (right-to-left); backgrounding mid-recording can send it anyway (ThreadView.swift:864-1034).
- Failed messages look quiet (white triangle, no red, no haptic, no badge) (ThreadView.swift:560-620).
- Timestamps and "Delivered" are small 85 % white text on a light sky: hard to read outdoors (ThreadView.swift:567).
  Raised by 5 testers.

**Groups**
- No per-member delivery ("17 of 24 got it"); acks only in memory (ThreadView.swift:737-748, MeshService.swift:679-686).
- No add, remove or rename after creation; leaving is silent and the leaver stays in everyone's list.
- Members see nothing until the first message; no "N of M nearby"; full member list in every copy (heavy for 25).

**Accessibility**
- VoiceOver: incoming messages, status changes and new SOS alarms are never announced; a bubble is 3–5 separate stops;
  photos unlabelled; reply/copy/delete/retry not available as VoiceOver actions; SOS sends on one double-tap while the
  hint says "hold 2 seconds"; full-screen photo has no way to close.
- Fixed icon sizes and headings capped at small sizes; 30×30 and 32×32 targets (FeatureViews.swift:192, IdentityView.swift:179).
- Green "online" dot vanishes on green avatars for colour-blind users (Theme.swift:209-211).
- Dark mode: red and amber warning text has no dark variant (SosView.swift:4, IdentityView.swift:433, GroupViews.swift:102);
  the bottom of the dark sky is bright enough to glare (Theme.swift:48).

**Battery**
- Auto-saving at 20 % slows Bluetooth but not the 30 fps radar or the announce timer (PowerMode.swift:11,
  MeshService.swift:299-304); with nobody in range the scan runs 100 % even with Battery saver (BLETransport.swift:115-123).
- Low-battery card shows once per launch, only on Nearby; no notification.

**Performance**
- Every signal-strength update re-renders open chats; photo files read and decoded while drawing bubbles; Bluetooth on
  the main queue (partly known: "Crowds, part 2").

**Words and onboarding**
- Nothing early says "your friend needs the app too"; Add contact hidden in the "+" menu; Chats has no empty state.
- Fingerprint hint says "digits on their You tab", but they're in My code (IdentityView.swift:657).
- "Relay", "Mesh", "hops", "dBm" unexplained; "relay" has 4 Arabic translations (one means deportation).
- Absolute claims ("Only they can read it", "nobody is impersonating them", "Private by design") for an unaudited app.
- Hold time contradicts itself: "up to 10 minutes" (`story3_body`) vs "up to 24 h" (`carry_hint`).
- "Read receipts are not available yet" vs a hint explaining read receipts.
- No plural handling ("1 members", Arabic "2 أشخاص"); SOS distance hard-coded "m"/"km" (SosView.swift:270).
- "anon-4289" default name and an "Account" row right under "No account".

**Design**
- Tab bar inverts the selected/unselected icon style (NearsendChatApp.swift:50-63).
- Three different ways to close sheets; contact info's Close is off-screen (ThreadView.swift:707).
- Public channel title looks disabled (`.disabled(isPublic)`, ThreadView.swift:137).
- No search in chats; no swipe-to-reply; mute has no duration (raised by the WhatsApp switcher and the designer).

## What testers liked
Honest labels ("Rings show signal strength, not direction", "Public · anyone in range can read this", "does not call
emergency services"); safe stranger defaults (Ask me, Hide me); hold-to-send SOS; shape-not-colour radar legend; a real
dark theme; all 12 languages complete with natural Arabic; no crashes from user input; bounded relay caches.

## Raw material
Per-tester summaries and screenshots are in the session scratchpad (not kept). Re-run with `/team` after fixes:
ios-tester for tests, protocol-reviewer for the security fixes.
