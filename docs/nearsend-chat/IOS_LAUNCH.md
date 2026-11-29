# iOS App Store launch checklist

Started 18 Nov 2026, updated 29 Nov 2026. Status words: **DONE**, **TODO-ME** (Claude can do it), **TODO-YOU** (needs your
Apple account, a decision or real phones).

## Where it stands (29 Nov 2026)

- App Store Connect: app **Nearsend Chat** (Apple ID 6839386595, bundle id `app.nearsend.chat`).
- **Version 1.0, build 12: Waiting for Review** (submitted 28 Nov 2026, resubmitted after changing the copyright to
  "2026 Nearsend"). Review notes and demo video attached. Release: **Automatically release this version**.
- **Version 1.0.1, build 20: uploaded to TestFlight**, not yet a version in App Store Connect. It adds photos, voice
  messages and documents in groups, Camera and Document in the + sheet, the offensive-word filter, the community-rules
  line in onboarding, Report and Block on profiles, iOS-style permission alerts and iOS's own Bluetooth-off alert.
  "What's New" in 12 languages: `WHATS_NEW_1.0.1.md`. New screenshots: `screenshots/final/` (8 iPhone, 8 iPad).
- **Not yet done:** a test of build 20 on two real iPhones (`REAL_PHONE_TEST_PLAN.md`).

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
| Real-phone test | **TODO-YOU** | `REAL_PHONE_TEST_PLAN.md`, with build 20 from TestFlight |
| Demo video for the review notes | DONE | Attached to 1.0 in App Store Connect; script in `APP_REVIEW_NOTES.md` section 2 |
| Support inbox | DONE | nearsend.app forwards mail (Spaceship email forwarding) |

## C. Order of work from here
1. Wait for Apple's review of 1.0 (build 12). If it is rejected, answer in App Store Connect and fix what is asked.
2. TODO-YOU: install build 20 from TestFlight on two iPhones and run `REAL_PHONE_TEST_PLAN.md`.
3. TODO-ME: fix whatever fails and upload a new build.
4. TODO-YOU: create version 1.0.1, pick the tested build, upload the screenshots from `screenshots/final/`, paste
   "What's New" (`WHATS_NEW_1.0.1.md`) and the review notes (`APP_REVIEW_NOTES.md`), keep the demo video, Add for Review.

Honest status: the tests pass (106 checks) and every screen has been checked in the simulator, but nothing after build 10
has run on real phones, and the encryption has not been reviewed by a specialist. The next privacy step (a Bluetooth ID
that changes over time) is planned in `PRIVACY_PLAN_1.1.md`.
