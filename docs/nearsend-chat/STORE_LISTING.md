# Nearsend Chat — store listing drafts

Draft text for Google Play and the App Store, written from a pre-launch ASO audit (17 November 2026). Limits: Play title 30,
short description 80, full description 4000; App Store name 30, subtitle 30, keywords 100, promotional text 170.
Review every claim against the real app before you publish. Nothing has been tested between real phones yet.

## Google Play

**Title (27):** `Nearsend: Offline Mesh Chat`

**Short description (80):** `Chat with people nearby over Bluetooth. No internet, no account, no phone number`

**Full description:**

```
No signal? No problem.

Nearsend Chat sends messages phone to phone over Bluetooth. Other phones nearby pass your message along, up to 5 hops, until it arrives. No internet, no cell signal, no account and no phone number.

WHAT YOU CAN DO
• Private chats, end-to-end encrypted. Phones that pass a message along cannot read it.
• Out of range? Your message waits and is carried by phones nearby for up to 24 hours, then handed over when the person shows up.
• Optional Internet switch: reach contacts who are far away through public relay servers. Off by default, still encrypted.
• A public Nearby channel for everyone in range (clearly labelled: not encrypted).
• Group chats, announcements that stay visible for a few hours, and small photos and voice notes to a contact in range.
• SOS: hold a button to alert every phone nearby, with your position if you choose. It does NOT call emergency services.
• Emoji and colour profile pictures, a radar view and a network view of who is nearby and how they connect.
• Verify a contact by scanning their QR code or comparing fingerprints in person.
• Privacy switches: stop passing on others' messages, turn off delivery receipts, hide message text in notifications, delete messages automatically.
• Battery saver with a pure black screen. "Erase everything" wipes the phone in one tap.
• 12 languages: English, Svenska, Español, Français, Deutsch, Português, Italiano, العربية, Türkçe, Русский, 简体中文, 日本語.

NO TRACKING
No accounts, no ads, no analytics, no servers of our own. Messages and keys stay on your phone. The app is open source (GPL-3.0).

GOOD TO KNOW
• Both phones need the app open or running in the background, and Bluetooth on.
• Range depends on your phone and the surroundings; every extra phone helps.
• It has not been security audited yet, so do not rely on it where your safety depends on it.
• SOS alerts only reach phones that run Nearsend Chat nearby. In an emergency call your local emergency number.

Questions or feedback: support@nearsend.app
```

## App Store (iPhone)

Rewritten 21 Nov 2026 against the iOS code, updated 29 Nov 2026 for 1.0.1 (build 19). The iPhone app has **no** Internet switch
or network view, so they are left out. Character counts checked.

| Field | Text |
|---|---|
| Name (13 of 30) | `Nearsend Chat` |
| Subtitle (29 of 30) | `Bluetooth chat with no signal` |
| Keywords (95 of 100) | `offline,mesh,nearby,private,encrypted,messenger,festival,hiking,camping,sos,group,walkie talkie` |
| Promotional text (113 of 170) | `Message people nearby with no internet and no signal. Private, end-to-end encrypted, no account, no phone number.` |
| Category | Social Networking (secondary: Utilities) |
| Support URL | `https://chat.nearsend.app/support/` (entered in App Store Connect 26 Nov 2026) |
| Privacy policy URL | `https://chat.nearsend.app/privacy/` (built from `PRIVACY.md`; re-upload `website/chat/` after each change) |
| Privacy label | Data not collected |

The keywords skip words already in the name and subtitle (Apple indexes those anyway), and use no spaces after commas.

**Description:**

```
No signal? No problem.

Nearsend Chat sends messages phone to phone over Bluetooth. Other phones nearby pass your message along, up to 5 hops, until it arrives. No internet, no cell signal, no account and no phone number.

WHAT YOU CAN DO
• Private chats, end-to-end encrypted. Phones that pass a message along cannot read it.
• Out of range? Your message waits and is carried by phones nearby for up to 24 hours, then handed over when the person shows up.
• A public Nearby channel for everyone in range (clearly labelled: not encrypted).
• Group chats and announcements that stay visible for a few hours.
• Small photos, voice messages and documents (up to 60 KB, like a ticket) in private chats and groups.
• SOS: alert every phone nearby, with your position if you choose. It does NOT call emergency services.
• Emoji and colour profile pictures, and a radar that shows who is near by signal strength.
• Add a contact by scanning their QR code, and verify them by comparing fingerprints in person.
• Message requests: strangers can't start a chat until you accept. Or hide your name from strangers.
• App lock with Face ID, and Move to another phone with a password-protected file.
• Block and report on every profile; offensive words in others' messages stay hidden until you tap them.
• Privacy switches: stop passing on others' messages, turn off delivery receipts, hide message text in notifications, delete messages automatically.
• Battery saver, and "Erase everything" wipes the phone in one tap.
• 12 languages: English, Svenska, Español, Français, Deutsch, Português, Italiano, العربية, Türkçe, Русский, 简体中文, 日本語.

NO TRACKING
No accounts, no ads, no analytics, no servers of our own. Messages and keys stay on your phone. The app is open source (GPL-3.0).

GOOD TO KNOW
• Both phones need the app open or running in the background, and Bluetooth on.
• Range depends on your phone and the surroundings; every extra phone helps.
• It has not been security audited yet, so do not rely on it where your safety depends on it.
• SOS alerts only reach phones that run Nearsend Chat nearby. In an emergency call your local emergency number.

Questions or feedback: support@nearsend.app
```

Before submitting 1.0.1, check each line on a real iPhone with build 19 (`REAL_PHONE_TEST_PLAN.md`). Paste this version into
the 1.0.1 description in App Store Connect (1.0 was submitted with the earlier text). `support@nearsend.app` receives mail.

## Images

- **Icon:** 512×512 PNG (Play) and the 1024×1024 App Store icon. The radar icon has no text; check it at small size.
- **Feature graphic (Play):** 1024×500. Not made yet.
- **Phone screenshots:** 2 to 8 on Play, up to 10 on the App Store. iOS 1.0.1: `screenshots/final/` (8 iPhone, 8 iPad, captions
  from `screenshots/captions.tsv`). Android still needs its own set.
  Add a one-line benefit caption to each. Order:
  1. Nearby radar: "See who is near, with no signal"
  2. Encrypted chat: "Private, end-to-end encrypted"
  3. SOS: "Alert everyone nearby"
  4. Messages that wait: "Out of range? It waits and is carried to them"
  5. Announcements: "Notices that stay up for a few hours"
  6. Photos: "Send a photo to a friend in range"
  7. Privacy: "You decide what is passed on"
  8. Languages: "12 languages"
- **Video (optional):** 20 to 30 seconds, two phones, no signal, a message arrives. Must work without sound.

## Policy checklist

- SOS must be described as **not** contacting emergency services (done in the text above).
- Do not call the app secure or safe until it has been reviewed (`PROTOCOL.md` section 7).
- Data safety form and the privacy policy must mention the optional Internet relays, location (SOS and chat) and the camera (QR scanning). See `RELEASING.md` and `PRIVACY.md`.
- Foreground service type "connected device": explain it is for Bluetooth messaging while the app is closed.
- Screenshots must show the real app.

## What's new (per release)

iOS 1.0.1: `WHATS_NEW_1.0.1.md` (12 languages). For later releases, write two or three lines for each upload. Example for 0.2.0: "Photos in chats, emoji pictures, announcements, optional Internet switch, privacy settings and a battery saver."

## App Store 1.0.1: search-friendly version (entered and submitted 30 Nov 2026)

Apple's search reads only the name, subtitle and keywords (plus the category); the description is for people already on
the page. Checked with a script: lengths, no word repeated between the three indexed fields, no spaces after commas, and
no dashes in the text except in "Wi-Fi".

| Field | Now | Proposed |
|---|---|---|
| Name (30) | `Nearsend Chat` (13) | `Nearsend: Offline Messenger` (27) |
| Subtitle (30) | `Bluetooth chat with no signal` (29) | `Chat with no internet, signal` (29) |
| Keywords (100 bytes) | `offline,mesh,nearby,private,encrypted,messenger,festival,hiking,camping,sos,group,walkie talkie` (95) | `bluetooth,mesh,nearby,airplane mode,festival,hiking,camping,sos,walkie talkie,blackout,encrypted` (96) |
| Promotional text (170) | (113 characters, see above) | `At a festival, in a stadium, on a plane or in a power cut, you can still message the people around you. No signal needed.` (121) |

**Description (proposed):**

```
Your phone has no signal. Your friends are somewhere in the crowd. Nearsend Chat still gets your message to them.

It sends messages straight from phone to phone over Bluetooth. If your friend is too far away, other phones with the app pass the message along until it arrives. You don't need internet, a SIM card, an account or a phone number.

Where it helps
• Festivals, concerts and full stadiums, when the mobile network gives up
• Flights, in airplane mode, with friends on the same plane
• Hiking, camping and sailing, far from any coverage
• Power cuts and storms, when the masts go quiet

What you can do
• Private chats and group chats. They are encrypted end to end, so the phones passing them along can't read them.
• Send photos, voice messages and small files like a ticket.
• If someone is out of range, phones nearby keep your message for up to 24 hours and deliver it when they're back.
• Post in the public Nearby channel or leave a notice for everyone around you.
• Send an SOS to every phone nearby, with your location if you want. It does not call emergency services.
• See who is close on the radar, add friends by scanning a QR code, and decide whether strangers can write to you.
• Lock the app with Face ID, save battery, and use it in 12 languages.

Private by design
There are no ads, no accounts and no tracking. We don't run servers, so your chats stay on your phone.

Good to know
Both phones need Bluetooth on and the app open or running in the background. Each phone reaches about 10 to 50 metres, and every extra phone with the app helps. The app hasn't been independently security audited yet. In an emergency, call your local emergency number.

Nearsend Chat is free. Install it before you need it.
```

## App Store 1.0.2: proposal (30 Nov 2026, not entered yet)

**Replaced on 4 Dec 2026** by `app-store-metadata.md`: the brand stays first ("Nearsend: Offline Messenger"), subtitle "Bluetooth chat, no internet".

Data: Sonar, US App Store, 30 Nov 2026. "bluetooth chat" popularity 22, difficulty 11 (top result weak, top 3
reachable); "offline messenger" 20 / 12; "walkie talkie" 58 / 59; "mesh chat" 8 / 34; "no internet chat" 5 / 5.
Checked with a script: lengths, no word repeated across name, subtitle and keywords, no spaces after commas.

| Field | 1.0.1 (live) | 1.0.2 proposal | Why |
|---|---|---|---|
| Name | `Nearsend: Offline Messenger` (27) | `Offline Messenger: Nearsend` (27) | New brand nobody searches yet: lead with the term people type. No dash. |
| Subtitle | `Chat with no internet, signal` (29) | `Bluetooth chat, no internet` (27) | Puts the best-ratio phrase "bluetooth chat" together in one field. |
| Keywords | 96 bytes (see above) | `mesh,nearby,signal,airplane mode,festival,hiking,camping,sos,walkie talkie,blackout,encrypted` (93) | "bluetooth" moves to the subtitle, "signal" moves here. |

Measure for 2 to 4 weeks after release: rank for "offline messenger" and "bluetooth chat", product page conversion in
App Store Connect. Keep the name order that converts better.
