# What's New in 1.0.3 (draft)

Build 27 uploaded to App Store Connect on 5 Dec 2026 (build 26 earlier the same day). Build 28 (6 Dec 2026) adds: delivery
receipts always sent, so a message no longer stays on "Waiting for a phone nearby" when the other phone has the switch off
(the switch is now Read receipts); an in-app Bluetooth tip instead of iOS's Settings alert; the green dot in Chats only while
the contact is in range. Not submitted. 1.0.2 (build 25) must
be released first. All 12 languages: `metadata/<locale>.md` (from `scripts/store_metadata.py`, `WN103`).

**On App Store Connect (7 Dec 2026):** 1.0.2 was never released (its draft was renamed to 1.0.3, 1.0.1 is live), so the
What's New on the 1.0.3 draft is the 1.0.3 points followed by the 1.0.2 points, with one "Small fixes" line at the end, in
all 12 languages. The new store pictures (12 languages, iPhone 6.9", iPhone 6.3", iPad 13") are uploaded to the same draft.

```
• Live location: share where you are with one friend for 15 minutes to 1 hour, and they follow a compass arrow to you. Encrypted, and it stops by itself
• Longer messages: up to 2,000 characters in private chats and groups
• Photos and voice messages are sent faster between phones with this version
• On iPad, your chat list stays beside the open chat, and Nearby shows the radar beside the people
• Small fixes and improvements
```

## App Review notes to add for 1.0.3

Done 7 Dec 2026: these points are folded into the notes in `APP_REVIEW_NOTES.md` section 1 (the full block below would
have gone over 4,000 characters), and that text is saved on the 1.0.3 draft. Original block:

```
NEW IN 1.0.3
Live location (+ in a private chat > Live location): the user picks 15 minutes, 30 minutes or 1 hour. The friend sees a notice with "Find" and a compass arrow with the distance. It is encrypted for that one friend and only sent while the friend's phone is in Bluetooth reach.
Background location: used only while the user is sharing their live location, which they start by hand. The blue location indicator shows the whole time, the chat shows a Stop button, and updates end when the time is up. Permission stays "While Using the App"; the app never asks for "Always". In the simulator or with one device, the notice and compass can't be shown live; the attached video shows them.
Longer messages (up to 2,000 characters) and faster photo sending need no setup.
iPad: the chat list stays beside the open chat in full screen.
```

## Before submitting

- Review video: skipped for 1.0.3 (decided 7 Dec 2026). The review notes no longer mention a video. Build 28 is attached to the draft.
- Optional: new iPad screenshots showing the list beside the chat.

## Submitted

- 7 Dec 2026, 03:52: 1.0.3 (build 28) sent to App Review. Status: Waiting for Review.
- Header picture (radar, headline 01) on the product page in all 12 languages, made by `screenshots/header.py`.
- Release is set to automatic (changed 7 Dec 2026): it goes live on the App Store as soon as Apple approves it.
- 7 Dec 2026, evening: build 29 replaced build 28 in the submission (Waiting for Review). Built from commit 3e4fb99, so
  besides the security hardening it also contains:
  - Mac wording (545b80f): on an Apple silicon Mac, system texts point to System Settings, Touch ID and the menu bar.
  - Turn on Bluetooth (7bb4082): on iPhone and iPad the button shows iOS's own alert again, whose Settings button opens
    Bluetooth settings; only a Mac still shows the in-app tip. This replaces the in-app tip from build 28.
  - Not yet checked on a real iPhone: the Bluetooth alert (the simulator has no Bluetooth). Not yet checked on screen:
    the Mac texts (simulator launch argument `-forceMac YES`).
