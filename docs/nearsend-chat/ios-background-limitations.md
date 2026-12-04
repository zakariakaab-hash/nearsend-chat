# What works when the app is not on screen (iPhone)

Written 4 Dec 2026. The app declares the `bluetooth-central` and `bluetooth-peripheral` background modes and uses
Core Bluetooth state restoration (restore identifiers on both managers). This is what iOS then allows.

| App state | Sending and receiving | Relaying for others | Notes |
|---|---|---|---|
| **On screen** | Yes | Yes | Full speed: scanning, advertising, up to 7 out-links. |
| **In the background** (another app open, or screen locked) | Yes, slower | Yes, slower | iOS scans less often and puts our service in a hidden part of the advertisement. Two iPhones that are both in the background find each other slowly; one of them on screen helps a lot. Android phones may not see an iPhone in the background at all. |
| **Suspended by iOS** | Wakes for Bluetooth events | Wakes for Bluetooth events | iOS wakes the app briefly when a known phone talks to it. |
| **Closed by iOS** (memory) | Usually yes | Usually yes | State restoration lets iOS relaunch the app for Bluetooth events. Not guaranteed. |
| **Swiped away by the user** | **No** | **No** | iOS does not relaunch an app the user closed. Nothing arrives until it is opened again. Since 1.0.2 the app shows one notification when this happens (best effort, iOS does not always allow it). |
| **Bluetooth off, or Airplane mode with Bluetooth off** | No | No | The Nearby screen says so and explains how to switch it on. |
| **Low Power Mode or Battery saver** | Yes | Fewer links | The app scans less and keeps fewer links to save battery. |

## What we tell users

- In the App Store text: "Both phones need Bluetooth on and the app open or running in the background."
- On the Connection check: "Open Nearsend on both phones and keep it on screen for a minute."
- When swiped away: "Nearsend is closed. You won't get messages until you open it again."

## What we must not claim

- That messages arrive while the app is closed.
- That the mesh keeps working in every background situation.
- Any fixed range. Real range depends on the phones, bodies and walls; we say "about 10 to 50 metres".

## To verify on real phones (release requirement)

1. Two iPhones, both locked for 10 minutes: does a message arrive, and how long does it take?
2. One iPhone locked, one on screen.
3. App swiped away: confirm nothing arrives and the notice appears (with notifications allowed).
4. iPhone in the background, Android sending.
