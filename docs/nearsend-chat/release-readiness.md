# Release readiness: 1.0.2 (build 24)

Updated 4 Dec 2026. "Passed" means it was run and checked. Nothing untested is marked as passed.

## Run on the Mac

| Check | Result |
|---|---|
| Protocol tests (`Tests/main.swift`: framing, crypto, routing, crowds, names) | 133 of 133 passed |
| Type check of all Swift files, iOS 17 target | Passed |
| Release archive (Xcode 26.5, iOS 26 SDK) | Passed, no warnings; uploaded 30 Nov 2026 |
| Mobile release check script | 1 finding, a false alarm (asks for full Photos access; the app only adds photos) |
| Simulator walkthrough: picture menu, Save, Reply privately, Nearby channel switch, Invite your crew, Connection check, largest text, Arabic, dark mode, fresh install with Hide me | Passed (screenshots in `screenshots/previews/`) |
| Closed-app notice | Code path confirmed in the system log; not seen on screen because the test simulator had notifications off |

## Not covered by automated tests (gap)

- No XCTest or Swift Testing target yet for the app layer: saving and loading, Move to another phone, blocking,
  statuses, the Nearby channel switch. Planned for Phase 7.
- No UI tests. No CI on pull requests.

## Needs real phones (release requirement, cannot be done in the simulator)

1. Two iPhones on TestFlight build 24: picture menu, Save, Invite your crew, Connection check.
2. Swipe the app away with notifications allowed: the "Nearsend is closed" notice appears.
3. Fresh install: Hide me is on; the other phone sees "Nearsend user".
4. Relaying through a third phone.
5. Both phones locked for 10 minutes (`ios-background-limitations.md`).
6. iPhone and Android, both directions.
7. A crowd test if possible (`REAL_PHONE_TEST_PLAN.md`, "Crowds").

## Before submitting 1.0.2

- iPhone screenshots fixed in App Store Connect (the live set is the old one).
- What's New in 12 languages (draft in `WHATS_NEW_1.0.2.md`).
- New subtitle chosen (`app-store-metadata.md`).
- Website privacy page updated for the closed-app notice (needs your OK to publish).
- Builds from April 2027 must use the iOS 27 SDK.
