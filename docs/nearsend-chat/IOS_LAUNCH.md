# iOS App Store launch checklist

Started 18 Nov 2026, updated 30 Nov 2026. Work for later: `TODO.md`. Status words: **DONE**, **TODO-ME** (Claude can do it), **TODO-YOU** (needs your
Apple account, a decision or real phones).

## Where it stands (30 Nov 2026)

- App Store Connect: app **Nearsend Chat**, store name from 1.0.1 **Nearsend: Offline Messenger** (Apple ID 6839386595, bundle id `app.nearsend.chat`).
- **Version 1.0, build 12: approved and live on the App Store (30 Nov 2026):**
  https://apps.apple.com/app/nearsend-chat/id6839386595
- **Version 1.0.1, build 23: submitted for review on 30 Nov 2026** ("Waiting for Review", released automatically when
  approved). Name, subtitle, keywords and description from `STORE_LISTING.md` ("search-friendly version"); 16 new pictures
  from `screenshots/upload-1.0.1/` (iPhone in hand, clean pages, made by `screenshots/compose3.py`). It adds photos, voice
  messages and documents in groups, Camera and Document in the + sheet, the offensive-word filter, the community-rules
  line in onboarding, Report and Block on profiles, iOS-style permission alerts and iOS's own Bluetooth-off alert.
  Build 21 to 23 add signed SOS and public messages, crowd handling, the radar centring fix and Keychain safety fixes.
  "What's New" (English listing): `WHATS_NEW_1.0.1.md`.
- **Not yet done:** a test of build 23 on two or more real iPhones (`REAL_PHONE_TEST_PLAN.md`).

## A. Accounts and tooling
| Item | Status | Notes |
|---|---|---|
| Apple Developer Program | DONE | Team HW9XRXBJZA |
| Xcode 26 / iOS 26.5 SDK | DONE | Apple requires the iOS 27 SDK (Xcode 27) for uploads from April 2027 |
| Signing | DONE | Automatic signing, `-allowProvisioningUpdates` |
| App in App Store Connect | DONE | Name, subtitle, keywords, description, screenshots, privacy and support URLs entered |

## B. Product items
| Item | Status | Notes |
|---|---|---|
| Block and Report | DONE (build 17) | On every profile: (i) in a private chat, or tap a sender's name or picture in a group, the Nearby channel or an announcement; Block on message requests |
| Content filter and community rules | DONE (build 15) | "Hide offensive words" on by default (You → Privacy); rules agreed on the last onboarding page and shown in Terms |
| Messages from strangers | DONE (build 10) | Ask me (default) / Allow / Block; Hide me from strangers |
| App lock, Move to another phone, Invite a friend | DONE (build 10) | Checked in the simulator; Face ID and the transfer file need a real phone |
| Demo mode | REMOVED (27 Nov) | One-phone review relies on the demo video (APP_REVIEW_NOTES.md §2) |
| SOS wording | DONE | States it does not call emergency services; local emergency number |
| Privacy policy and support pages | DONE | https://chat.nearsend.app/privacy/ and /support/, built from `PRIVACY.md` / `SUPPORT.md` (`python3 scripts/build_chat_web_pages.py`), deployed to the Cloudflare Pages project "nearsend-chat" (`npx wrangler pages deploy website/chat --project-name nearsend-chat --branch main`). Re-uploaded 28 Nov 2026 |
| Privacy label | DONE | Data not collected; `PrivacyInfo.xcprivacy` |
| Export compliance | DONE | `ITSAppUsesNonExemptEncryption = false` (CryptoKit only), answered 25 Nov 2026 |
| Real-phone test | **TODO-YOU** | `REAL_PHONE_TEST_PLAN.md`, with build 23 from TestFlight |
| Demo video for the review notes | DONE | Attached to 1.0 in App Store Connect; script in `APP_REVIEW_NOTES.md` section 2 |
| Support inbox | DONE | nearsend.app forwards mail (Spaceship email forwarding) |

## C. Order of work from here
1. DONE: 1.0 approved and live (30 Nov 2026). Update the website's "Coming soon" to the App Store link.
2. DONE: version 1.0.1 with build 23 submitted for review (30 Nov 2026).
3. TODO-YOU: install build 23 from TestFlight on two or more iPhones and run `REAL_PHONE_TEST_PLAN.md`.
4. TODO-ME: fix whatever fails in the next version. Later work: `TODO.md`.

Honest status: the tests pass (133 checks) and every screen has been checked in the simulator, but nothing after build 10
has run on real phones, and the encryption has not been reviewed by a specialist. The next privacy step (a Bluetooth ID
that changes over time) is planned in `PRIVACY_PLAN_1.1.md`.
