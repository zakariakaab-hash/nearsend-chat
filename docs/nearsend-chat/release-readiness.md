# Release readiness: 1.0.2 (build 24)

Updated 4 Dec 2026. "Passed" means it was run and checked. Nothing untested is marked as passed.

## Run on the Mac

| Check | Result |
|---|---|
| Tests (`Tests/main.swift`: framing, crypto, routing, crowds, names, and since 4 Dec replies, documents, shared locations and saved message states) | 144 of 144 passed; CI runs them on every push to `ios-app` |
| Type check of all Swift files, iOS 17 target | Passed |
| Release archive (Xcode 26.5, iOS 26 SDK) | Passed, no warnings; build 24 uploaded 30 Nov 2026 |
| Release build of the current code (4 Dec, unsigned) | Passed, no errors or warnings |
| Mobile release check script | 1 finding, a false alarm (asks for full Photos access; the app only adds photos) |
| Simulator walkthrough: picture menu, Save, Reply privately, Nearby channel switch, Invite your crew, Connection check, largest text, Arabic, dark mode, fresh install with Hide me | Passed (screenshots in `screenshots/previews/`) |
| Closed-app notice | Code path confirmed in the system log; not seen on screen because the test simulator had notifications off |

## Languages and accessibility (4 Dec)

- Scan of all screen text: 3 texts had no translation ("My code", "Scan", "Or paste a code"); fixed in 12 languages.
- No icon-only buttons without a spoken label.
- Reduce Motion: cloud drift and radar sweep already stop; the active SOS pulse now stops too.
- Largest text sizes fixed on 30 Nov. Arabic right to left checked in the simulator. A VoiceOver pass on a real phone is
  still to do.

## Not covered by automated tests (gap)

- No XCTest or Swift Testing target yet for the store layer (saving and loading, Move to another phone, blocking, the
  Nearby channel switch): `ChatStore` needs UIKit, so it cannot join the script tests. Adding a test target means
  editing `project.yml` and regenerating the project with XcodeGen, which is not installed on this Mac (CI has it).
  The pure helpers those screens use are now covered (section 15 of the tests).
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
