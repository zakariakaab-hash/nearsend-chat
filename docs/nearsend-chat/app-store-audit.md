# App Store and product audit

Written 4 Dec 2026. Full first audit (scores, design review, marketing plan): https://claude.ai/artifact/KwDPudiwfpFQJqANXZBhGv
(30 Nov 2026). This file tracks what is true now.

## Live listing (1.0.1, released 30 Nov 2026)

| Item | Now | Finding |
|---|---|---|
| Name | Nearsend Offline Messenger SOS | Brand first, plus "SOS" for the Sonar title keyword check (changed 7 Dec 2026 for 1.0.3; "sos" left the keywords) |
| Subtitle | Chat with no internet, signal | Reads a little stiff; to choose a new one for 1.0.2 (`app-store-metadata.md`) |
| iPhone screenshots | **Old 1.0 set**: plain app screens with a "Demo data" label | The designed 1.0.1 set did not reach the shown size. Fix in App Store Connect (parked by you on 4 Dec, to do with the screenshot work) |
| iPad screenshots | New 1.0.1 set (8) | OK |
| Ratings | 0 | Rating prompt added in 1.0.2 |
| Privacy label | Data Not Collected | Matches the app (`privacy-audit.md`) |

## Product checks against the brief

| Capability | Status | Where |
|---|---|---|
| Bluetooth messaging without internet | Works, tested on 2 iPhones | `BLETransport`, `MeshRouter` |
| Mesh relaying | Works in tests and simulation, not yet on 3+ real phones | `mesh-networking-audit.md` |
| Private chats, end to end encrypted | Yes | `security-architecture.md` |
| Group chats | Yes, encrypted per member | |
| Nearby discovery | Yes, radar plus list | |
| Voice notes, photos, small files | Yes, to people in direct range; files up to about 60 KB | |
| SOS | Yes, offline, to phones nearby, optional location, says it does not call emergency services | `SosView` |
| Store and forward | Up to 24 h | |
| Messages while the app is swiped away | **No** (iOS limit), user is told | `ios-background-limitations.md` |
| Forward secrecy, independent audit | **No**, said honestly | |

## Changes made in this round (1.0.2)

- Picture menu: Reply, Reply privately, Forward, Copy, Save.
- Nearby channel switch.
- Largest text sizes fixed on You and page titles.
- Rating prompt after the 3rd and 25th delivered message.
- Invite your crew card when nobody is near.
- Privacy quick step: no name in private packets, Hide me on for new installs.
- Connection check sheet and closed-app notice (top two complaints in competitor reviews).
- Message info explains Sent versus Delivered.

## Still open

See `release-readiness.md`.
