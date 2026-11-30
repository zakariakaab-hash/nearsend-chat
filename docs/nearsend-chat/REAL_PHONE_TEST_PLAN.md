# Real-phone test plan

Goal: find out what really works over Bluetooth. Fill in the **Result** column as you go and keep the numbers. Until a row
says PASS on real devices, it is not verified. Updated 30 Nov 2026 for **iOS 1.0.1 build 23**.

## Devices
- A and B: two iPhones with build 23 from TestFlight (different names on the You tab).
- Optional C: a third iPhone for the relay tests (A and C out of each other's range, B in the middle).
- Optional D: the Android tablet (SM-T500) with a debug build, for the iPhone↔Android rows. Note: Android does not reassemble
  write fragments yet (`PROTOCOL.md` section 2), so photos and voice notes **from** an iPhone **to** Android are expected to fail. Android also does not
  know group photos or documents yet: it shows them in the private chat with the sender, and a document as a photo it cannot open.

Turn Bluetooth on, allow the prompts, keep both screens on at first.

## Tests (do in order, stop at the first FAIL and note it)

| # | Test | Steps | Pass if | Result |
|---|---|---|---|---|
| 1 | Discovery | Open both apps, phones 1 m apart | Each shows the other on Nearby within 30 s, labelled "Very close" | |
| 2 | Text + receipts | 5 texts each way | All arrive; ring shows Delivered, then Read when the chat is opened | |
| 3 | **Photo** | One photo each way | Arrives within 60 s, Delivered; note the time | |
| 4 | **Voice note** | One 10 s voice note each way | Arrives, plays, sound bars show | |
| 5 | Add by QR | A: You → My code; B: Chats → + → Add contact → scan | B gets a chat with A, fingerprint matches | |
| 6 | Message request | Phone C (or a fresh install) writes to A first | A sees "Message request", no notification text; Accept opens the chat | |
| 7 | Bluetooth off | A: turn Bluetooth off in Control Center, reopen the app | A's list empties; iOS's own alert "would like to use Bluetooth for new connections" (Settings / Close); Nearby shows "Turn on Bluetooth", which brings the iOS alert back | |
| 8 | Bluetooth back on | Turn it on in Control Center (tap Allow New Connections in Settings if shown) | B reappears on A within 20 s | |
| 9 | Mesh switch ×10 | Nearby → switch Off/On ten times fast | No duplicates; B comes back every time | |
| 10 | Walk away | Walk out of range 1 min, come back | B reappears without restarting (connection timeout fix) | |
| 11 | Background + lock | Lock A, send from B | Notification with the hop sound within a few seconds | |
| 12 | Friend nearby | Keep A and B apart 30+ min (B's app open), bring together | A gets "B is nearby" | |
| 13 | App lock | A: You → Privacy → App lock on; background; reopen | Face ID asked; notifications show "New message" only | |
| 14 | Move to another phone | A: make a transfer file; C: restore it | C shows A's fingerprint, name and chats. Then erase C | |
| 15 | Relay (needs C) | A and C out of range, B between | A's text reaches C as "Through 1 other phone" | |
| 16 | SOS | Hold SOS on A with location | B shows the alarm at the top of SOS, with distance; cancel reaches B | |
| 17 | Battery | 1 h in background, screen off; then Battery saver on | Note % lost; messages still arrive with the saver on | |
| 18 | iPhone↔Android (needs D) | Texts both ways | Arrive both ways (photos iPhone→Android expected to fail) | |
| 19 | **Group photo and voice** (needs C) | A makes a group with B and C; sends a photo, then a voice note | Each arrives in the group on B and C; A shows Delivered once both have it | |
| 20 | **Document** | A: + → Document, pick a small PDF (under 60 KB) in a private chat and in the group | Arrives with its name; tapping opens the preview. A file over 60 KB shows "File too big for Bluetooth" | |
| 21 | Report and Block on profile | In the group, tap B's name on one of B's messages | B's profile opens with Block and Report; long-press menus have neither | |
| 22 | Content filter | B sends a message with a swear word | A shows "Hidden: may be offensive. Tap to show."; the chat list says "Hidden message" | |
| 23 | Permission off | Settings › Nearsend Chat › Camera off; tap + → Camera | Alert like iOS's prompts (stacked Open Settings / Not now) | |

## What to record for every failure
Which test, which phone was sender, time, what you saw, and whether turning Bluetooth off and on fixes it.
The app keeps a debug log of the last 500 events (who connected, packet types, hops, errors; never message text, photos or
keys). Right after a failure open **You → Help → Share debug log** on both phones and send the text to yourself. The log
restarts when the app is closed, so share it before you quit the app. With a Mac attached: Xcode → Window → Devices and
Simulators → Open Console (filter `app.nearsend.chat`).

## After the run
Put the table in a dated file. Fix only what failed, in this order: discovery, delivery (texts, then photos and voice),
interoperability, then battery.

## Crowds (build 21 and later)

The crowd rules (PROTOCOL.md section 14) are proven in the simulator only for routing. The Bluetooth half needs phones.

1. **Link cap.** With 9 or more phones in one room, share the debug log of one iPhone (You → Help → Share debug log): no more than 7
   "link ready out:" lines are open at the same time, and after a few minutes "crowd: swapping" lines appear.
2. **Contacts stay.** Add one phone as a contact on the test iPhone. Over 10 minutes it is never in a "crowd: swapping" line.
3. **Messages still flow.** In the same room, send private messages to a phone two hops away (move it to the edge of the
   room or behind a wall): it arrives, with Delivered, within a few seconds. Turn the middle phone's Bluetooth off for 30 s,
   then on: the message sent during that time arrives after the app sends it again (within about a minute).
4. **Nearby list.** With many phones, the Nearby list shows people up to 2 hops away; contacts further away can still be
   messaged.
5. **Smooth screens.** With 9 or more phones, scrolling chats and the radar stay smooth (Bluetooth still runs on the main
   thread; note any stutter).

## Build 23 checks

1. **Radar alone.** With no other phone around, the radar rings are centred in their card.
2. **Identity survives a locked restart.** Note your fingerprint (You tab, My code). Restart the iPhone and do not unlock it for
   a minute, then unlock and open the app: the fingerprint is the same and your chats are there.
3. **Signed SOS.** Verify each other by QR, then send an SOS from B: A shows it with a check. From a phone not verified it
   shows without the check.
