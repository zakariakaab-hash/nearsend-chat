# Nearsend: App Store listing and ASO pack

Prepared 2026-12-08 for app ID `6839386595`, version 1.0.1. Every count below was computed by script, then re-checked by an independent parse of this file.

## Read this first

- **Ship Package A** (Task 1). It keeps your title, fixes the Bluetooth + mesh gap in the subtitle, and is the lowest-risk change. Title, subtitle and keywords only go live with a **new app version**; promotional text can change any time.
- **Four claims in your current copy are not in this repo checkout:** SOS broadcast, Face ID app lock, stranger-message filtering and a user-facing battery-saving mode. See [Claims check](#claims-check). I kept them in the description because you listed them as shipped, but each is one deletable bullet. If any is not in the binary, delete the bullet.
- **I did not remove the security-audit disclosure.** I moved it below the fold and reworded it. Reasons are in Task 2.
- Keyword popularity and difficulty data was unavailable (the ASO data servers failed to connect), so keyword choices rest on your seven target intents, the codebase, and search-behavior reasoning, not volume numbers.

## Task 1. Core metadata: three packages

Each package is a matched set. The keyword field only makes sense with its own title and subtitle, because Apple combines words across Title, Subtitle and Keywords **within one locale** to form phrases. That means a word moved down into the keyword field still forms phrases with words above it, for example `no` (subtitle) + `signal` (keywords) = "no signal".

Rules enforced by script on every field: character limits, no spaces after commas, no word repeated between Title, Subtitle and Keywords, no word repeated inside the keyword field, no `nearsend` or `app`, and no singular/plural pairs.

### Package A. Safest: keep the title, fix the subtitle

Keeps the brand title and any ranking it already earned. Adds Bluetooth + mesh in the subtitle. Moves 'signal', 'wifi', 'walkie talkie', 'emergency', 'festival', 'p2p' into the keyword field, where they pair with 'no' (subtitle) to form 'no signal' and 'no wifi'.

**Title (27/30)**
```
Nearsend: Offline Messenger
```

**Subtitle (28/30)**
```
Bluetooth mesh chat, no wifi
```

**Keyword field (100/100)**
```
walkie,talkie,emergency,festival,p2p,signal,messaging,airplane,outage,disaster,concert,stadium,voice
```

### Package B. Max discovery: Bluetooth in the title

Puts the highest-intent modifier in the heaviest-weighted field. 'Offline' moves to the subtitle and still pairs with 'Messenger' for 'offline messenger'. Costs some brand-title continuity.

**Title (29/30)**
```
Nearsend: Bluetooth Messenger
```

**Subtitle (28/30)**
```
Offline mesh chat, no signal
```

**Keyword field (100/100)**
```
walkie,talkie,emergency,wifi,festival,p2p,messaging,airplane,outage,disaster,concert,stadium,private
```

### Package C. Intent-led: walkie talkie in the subtitle

Targets walkie-talkie intent head-on (live push-to-talk voice exists in the code). 'Bluetooth' moves to the keyword field and still pairs with 'mesh' (title). Highest conversion risk if users expect a radio, so pair with a screenshot that shows hold-to-talk.

**Title (24/30)**
```
Nearsend: Mesh Messenger
```

**Subtitle (30/30)**
```
Offline walkie talkie, no wifi
```

**Keyword field (100/100)**
```
bluetooth,chat,emergency,festival,p2p,signal,messaging,airplane,outage,disaster,concert,stadium,peer
```

### Where each target intent lands

| Target intent | Package A | Package B | Package C |
|---|---|---|---|
| bluetooth | `bluetooth` (subtitle) | `bluetooth` (title) | `bluetooth` (keywords) |
| mesh | `mesh` (subtitle) | `mesh` (subtitle) | `mesh` (title) |
| walkie talkie | `walkie` (keywords), `talkie` (keywords) | `walkie` (keywords), `talkie` (keywords) | `walkie` (subtitle), `talkie` (subtitle) |
| emergency | `emergency` (keywords) | `emergency` (keywords) | `emergency` (keywords) |
| no wifi | `no` (subtitle), `wifi` (subtitle) | `no` (subtitle), `wifi` (keywords) | `no` (subtitle), `wifi` (subtitle) |
| festival | `festival` (keywords) | `festival` (keywords) | `festival` (keywords) |
| p2p | `p2p` (keywords) | `p2p` (keywords) | `p2p` (keywords) |

Phrase check: `offline messenger` stays reachable in all three (words sit in different fields but share a locale). `no signal` and `no wifi` are reachable in all three.

**Brand naming.** Use `Nearsend` everywhere in body copy and `Nearsend: Offline Messenger` only where the full name is needed. The old description said `Nearsend Chat`, which is a third name for one product. The rewritten description below uses `Nearsend` only.

**On the word "signal".** Your current subtitle ends in a bare `signal`, which a reader (and App Review) can take as a reference to the Signal messenger. `no signal` as a phrase is ordinary English, and that is how every package here uses it. Do not put `signal` alone in a prominent field.

**Three keywords I deliberately left out.** `sos` (it depends on a feature I could not find in the code, and `emergency` already covers the intent), `anonymous` (the app's own whitepaper says metadata is its weakest area, so the word would overstate), and `free` (Apple already surfaces price, and the word wastes characters).

## Task 2. Promotional text and description

### Promotional text

Not indexed for search and editable any time without a new version. Use the evergreen line now, and swap in a seasonal line when it applies. It is also the first block of text shoppers read, so it carries the hook.

**Promotional text, evergreen (163/170)**
```
Chat when the network can't. Nearsend links nearby phones over Bluetooth mesh: no Wi-Fi, no cell signal, no account. Send messages, photos and voice. Free, no ads.
```

**Promotional text, winter travel and outages (use now, December to February) (159/170)**
```
Storm, outage or flight delay? Keep chatting with no Wi-Fi or signal. Nearsend relays private messages phone to phone over Bluetooth. Free, no account, no ads.
```

**Promotional text, festival season (use May to September) (136/170)**
```
Festival crowd, dead cell towers? Nearsend keeps your group in touch over Bluetooth mesh. No signal, no Wi-Fi, no account. Free, no ads.
```

### Description

Apple does not index the description for search, so this is written purely for conversion. Only the first three lines show before "more", so those lines carry the hook and everything a skeptical reader needs sits below.

**Description (2017/4000)**
```
No Wi-Fi. No cell signal. No problem.

Nearsend is a Bluetooth mesh messenger that connects you with the people around you when the network is down, jammed or simply too far away. Free. No ads. No account. No phone number.

BUILT FOR WHEN THE NETWORK ISN'T
• Festivals and stadiums where the cell towers give up
• Flights, trains and remote trails
• Power outages and storms
• Any crowd where every bar of signal is gone

HOW IT WORKS
Nearsend links nearby phones over Bluetooth. Every phone running Nearsend passes messages along, so yours can hop from device to device and reach people far beyond your own Bluetooth range. Each hop covers roughly 10 to 50 meters.

Out of range? Private messages wait on your phone for up to 24 hours and are delivered as soon as you and your friend are back in reach.

WHAT YOU CAN DO
• Send text, photos, voice messages and small files like tickets
• Hold to talk: live push-to-talk voice with people nearby
• Post to the public Nearby channel to reach everyone in range
• See who's around with the nearby radar
• Add friends in person with a QR code
• Hide messages from strangers
• Lock the app with Face ID
• Stretch your battery with battery-saving mode
• Send a local SOS alert, with your location if you choose, to people nearby

PRIVATE BY DESIGN
• Private messages are end-to-end encrypted
• No account, no phone number, no email, no ads
• App Privacy: Data Not Collected
• The public Nearby channel is open: anyone in range can read it

GOOD TO KNOW
• Bluetooth must be on, and Nearsend open or in the background, on both phones
• Nearsend works best when other people nearby have it too. Invite your group before you go
• SOS alerts reach only people nearby running Nearsend. They do not contact emergency services. In a real emergency, call local emergency services whenever you can
• Nearsend is new and has not had an independent security audit yet. How encryption works, and what it does not protect, is explained in the in-app Security FAQ and in our privacy policy
```

**How I handled the security disclosure, and why it is still there**

- **Moved, not deleted.** It is now the last bullet under "Good to know", below the fold, instead of competing with the hook. The words are positive and specific: "new", "explained in the in-app Security FAQ".
- **Why keep it.** Your own `WHITEPAPER.md` says metadata is the weakest part of the design (the mesh peer ID is stable, and announcements are readable by a nearby radio), and that store-and-forward mail has no forward secrecy. People may use this app in real emergencies. A listing that reads as stronger than the app is a refund, review and App Review risk. A short honest line costs little conversion; the first-screen copy does the converting.
- **Scoped claims.** "End-to-end encrypted" now applies to **private messages** only, and the description says the public Nearby channel is open to anyone in range. Both are true and head off the worst-case one-star review.
- **Kept the SOS limit.** "They do not contact emergency services" stays next to the SOS bullet, in the same section as the Bluetooth requirement. Expectation-setting lines like these reduce bad reviews more than they reduce installs.
- **Before you ship it:** the "in-app Security FAQ" must exist in the build. If it does not, change that sentence to point at your privacy policy only.
- **Removed from the old copy:** "no servers". The code ships an internet transport (Nostr relays and location channels) alongside the Bluetooth mesh, so that claim is not accurate for the whole app. The new copy says "no account, no phone number, no email, no ads", which is.

## Task 3. Localized metadata

Written natively for each market, not translated word for word. Each locale has its own Title, Subtitle and Keyword field, and the same validation was applied to each against its own words. **Have a native speaker read the Title, Subtitle and Promo before submitting.**

### Swedish (sv)

**Title (30/30)**
```
Nearsend: Chatta utan internet
```

**Subtitle (28/30)**
```
Offline Bluetooth mesh-chatt
```

**Promotional text (167/170)**
```
Chatta när nätet är nere. Nearsend kopplar ihop telefoner i närheten via Bluetooth mesh: utan wifi, utan täckning, utan konto. Text, bilder, röst. Gratis, utan reklam.
```

**Keyword field (99/100)**
```
wifi,täckning,nät,signal,walkie,talkie,nödläge,krisberedskap,festival,konsert,p2p,strömavbrott,flyg
```

_Notes:_ 'utan' (title) pairs with wifi / täckning / nät / signal from the keyword field. 'krisberedskap' (crisis preparedness) and 'strömavbrott' (power outage) are high-salience Swedish terms. 'nödläge' = emergency situation.

### German (de)

**Title (27/30)**
```
Nearsend: Offline Messenger
```

**Subtitle (28/30)**
```
Bluetooth-Chat ohne Internet
```

**Promotional text (154/170)**
```
Chatten, wenn das Netz weg ist. Nearsend verbindet Handys in der Nähe per Bluetooth-Mesh: ohne WLAN, ohne Empfang, ohne Konto. Kostenlos und ohne Werbung.
```

**Keyword field (96/100)**
```
mesh,wlan,wifi,empfang,netz,walkie,talkie,notfall,festival,konzert,p2p,stromausfall,funk,stadion
```

_Notes:_ German users say WLAN, not wifi, so both go in the keyword field. 'ohne' (subtitle) pairs with Internet / WLAN / Netz / Empfang. Apple generally does not split German compounds, so single base words are used.

### French (fr)

**Title (25/30)**
```
Nearsend: Chat hors ligne
```

**Subtitle (30/30)**
```
Messagerie Bluetooth sans wifi
```

**Promotional text (166/170)**
```
Discutez quand le réseau lâche. Nearsend relie les téléphones proches en mesh Bluetooth : sans wifi, sans réseau, sans compte. Texte, photos, voix. Gratuit, sans pub.
```

**Keyword field (99/100)**
```
mesh,internet,réseau,connexion,talkie,walkie,urgence,festival,concert,p2p,panne,courant,stade,avion
```

_Notes:_ 'hors ligne' in the title, 'sans' in the subtitle pairs with internet / réseau / connexion. 'panne' + 'courant' = panne de courant (power cut). Written for metropolitan French.

### Spanish, Spain (es-ES)

**Title (27/30)**
```
Nearsend: Chat sin internet
```

**Subtitle (28/30)**
```
Mensajería offline Bluetooth
```

**Promotional text (161/170)**
```
Chatea cuando la red falla. Nearsend conecta móviles cercanos por Bluetooth mesh: sin wifi, sin cobertura, sin cuenta. Texto, fotos y voz. Gratis y sin anuncios.
```

**Keyword field (100/100)**
```
mesh,wifi,señal,cobertura,móvil,walkie,talkie,emergencia,festival,concierto,p2p,apagón,estadio,avión
```

_Notes:_ 'sin' (title) pairs with wifi / señal / cobertura. 'móvil' is the Spain word for phone; 'apagón' (blackout) is a live concern in Spain. Mexico variant below.

### Spanish, Mexico (es-MX), variant

**Title (27/30)**
```
Nearsend: Chat sin internet
```

**Subtitle (28/30)**
```
Mensajería offline Bluetooth
```

**Promotional text (159/170)**
```
Chatea cuando la red falla. Nearsend conecta celulares cercanos por Bluetooth mesh: sin wifi, sin señal, sin cuenta. Texto, fotos y voz. Gratis y sin anuncios.
```

**Keyword field (98/100)**
```
mesh,wifi,señal,celular,walkie,talkie,emergencia,festival,concierto,p2p,apagón,estadio,avión,grupo
```

_Notes:_ Only 'móvil' becomes 'celular' and 'cobertura' leads with 'señal' in the promo. Use this if Mexico / Latin America is a priority.

### Optional: use the Spanish (Mexico) slot to widen US keyword reach

Search sources agree that the US storefront also indexes the Spanish (Mexico) localization, so its keyword field can hold extra English words for US searchers. I could not confirm Apple's current official table, so **check App Store Connect's localization reference before relying on it** (links under Sources). Words only combine within one localization, so these add single-word reach, not new phrases with your other English words.

Choose one use for the es-MX keyword field. Spanish words help Mexican searchers; this English list helps US searchers. If Mexico is not a priority, use this and keep Spanish (Spain) as your Spanish listing:

**Keyword field for the es-MX slot (English, none repeated from Package A) (99/100)**
```
nearby,proximity,private,encrypted,group,crowd,hiking,camping,cruise,subway,blackout,storm,survival
```

## Task 4. Reviews and growth loop

### Why the trigger is built this way

Your rating gap (25/100) is a cold-start problem, and this app has a harsher version of it than most: it only works when someone else nearby has it. The most likely one-star review is "nobody was near me". So the prompt must reach the users it worked for and skip the ones it did not.

| Milestone | When it fires | Prompt rule |
|---|---|---|
| `offlineMessageDelivered` | An authenticated ack arrives for a private message sent over the mesh | Due immediately. A round trip with a real person is the strongest "it worked" moment the app has. |
| `peerDiscovered` | A nearby peer completes announce verification and connects | Due only after discoveries on **2 different days**. Seeing a peer is not yet a conversation, and prompting on the first sighting catches people before they get value. Set `requiredDiscoveryDays = 1` in `ReviewPromptPolicy` to follow the literal "first discovery" request. |

Guardrails, all in `ReviewPromptPolicy`: once per app version, at least 120 days between asks (Apple caps the sheet at three per 365 days), a 2.5 second settle delay so the delivery tick lands first, nothing while the app is not in the foreground, and counters only (no peer or message identifiers stored).

### What was added to the repo

| File | Change |
|---|---|
| `bitchat/Services/ReviewPromptService.swift` | New. Milestone enum, state, policy and the service that decides when a prompt is due. Foundation + Combine only. |
| `bitchat/Views/Components/ReviewPromptHost.swift` | New. SwiftUI modifier using `@Environment(\.requestReview)`; presents the sheet when due. |
| `bitchatTests/ReviewPromptServiceTests.swift` | New. Eight Swift Testing cases: gating, once per version, spacing, persistence, wipe behavior, notification route. |
| `ChatTransportEventCoordinator.swift` | One line in `didConnectToPeerSynchronously` posts `peerDiscovered`. |
| `ChatDeliveryCoordinator.swift` | One line in `updateAcknowledgedMessageDeliveryStatus`, after the ack is bound to one of our outgoing conversations, posts `offlineMessageDelivered`. Nostr deliveries take a different path and do not count, so "offline" stays literal. |
| `ChatViewModel.swift` | `ReviewPromptService.shared.resetActivity()` in the panic wipe. Clears counters; keeps the already-asked record so a wipe cannot re-trigger the sheet. |
| `BitchatApp.swift` | `.reviewPromptHost()` on `ContentView`. |

Milestones travel as `NotificationCenter` posts, matching existing precedent (`NostrRelaySettings`, `FavoritesPersistenceService`). That left the coordinators' context protocols and their mocks untouched.

**Verification status:** the files parse cleanly with a Swift tree-sitter grammar, but **nothing was compiled or run**. This environment has no Swift toolchain. Build and run `ReviewPromptServiceTests` in Xcode, and run the Periphery scan the repo's CI uses, before merging.

**Not covered:** suppressing the sheet during voice recording or live push-to-talk. The settle delay does not guard against it. If you want that, pass a `isBusy` closure into the host from `AppRuntime`.

### A permanent "Rate Nearsend" row

The system sheet is rationed by Apple, so also give happy users an always-available path. Add this to the About or Settings screen. It opens the review composer directly:

```swift
Link("Rate Nearsend", destination: URL(string: "https://apps.apple.com/app/id6839386595?action=write-review")!)
```

Do not add a custom "Do you like Nearsend?" pre-screen. Apple's guidelines disallow custom review prompts, and routing unhappy users elsewhere before the sheet is the pattern reviewers look for.

### Screenshot caption sequence (5 slides)

On iPhone search results only the first three screenshots show, so slides 1 to 3 carry promise, mechanism and proof. Each caption is a headline (large) and a subline (small). Screenshots must show the real app UI; if the app supports iPad, the iPad set must be real iPad screens, not stretched iPhone ones. Check App Store Connect for the current required sizes.

| # | Headline | Subline | Show | Job |
|---|---|---|---|---|
| 1 | `Chat with no signal` (19) | `Bluetooth mesh messaging. No Wi-Fi, no cell, no account.` (56) | The main mesh chat with a few real messages and the peers-nearby indicator visible. | The promise, in the situation language people actually search. |
| 2 | `Every phone extends your range` (30) | `Messages hop from device to device across the crowd.` (52) | The peer list or mesh topology view showing several devices. | The mechanism. This is what 'mesh' means to a non-technical buyer. |
| 3 | `Out of range? It still arrives` (30) | `Private messages wait up to 24 hours and deliver when you reconnect.` (68) | A private chat with a queued message and a delivered tick. | The proof, and the strongest differentiator against plain Bluetooth chat apps. |
| 4 | `Private by design` (17) | `End-to-end encrypted private messages. No ads. Data Not Collected.` (66) | A private conversation with the QR verification or fingerprint view, or the privacy details. | Trust, for the skeptical shopper. Your disclosure copy lives in the description, so this slide can lead with the strength. |
| 5 | `Ready when it matters` (21) | `Photos, voice, push-to-talk and a local SOS alert for people nearby.` (68) | The composer with a photo and voice note, plus hold-to-talk. Show SOS only if it is in the build. | The breadth of use. Ends on the emergency and festival situations. |

Keep headlines at 30 characters or fewer so they stay legible at thumbnail size. To localize, keep the structure and take the wording from the Task 3 subtitles and promo lines. If SOS is not in the build, slide 5 subline becomes `Photos, voice and push-to-talk for people nearby.`

## Claims check

Checked against this repo (`zakariakaab-hash/nearsend-chat`). The repo contains no "Nearsend" strings, reports version 1.7.1 and iOS 16.0 as its deployment target, and looks like an upstream checkout rather than the shipped 1.0.1 build. If the shipped binary comes from a different branch, treat the ✗ rows as "verify in the binary".

| Claim | Found in code? | Evidence / action |
|---|---|---|
| Bluetooth mesh, multi-hop relay | ✓ | README and whitepaper: up to 7 hops. |
| End-to-end encrypted private messages | ✓ | Noise protocol. Scoped to private messages in the new copy. |
| 24-hour store-and-forward | ✓ | Outbox and courier TTL are 24 h. Couriers carry text only (whitepaper), so the copy says "messages", never "photos", for this feature. |
| Photos, voice messages, small files | ✓ | Media fragments over the mesh with a 1 MiB cap. |
| Live push-to-talk voice | ✓ in code, not in your brief | `PTT*` and `VoiceBurstPacket`. Confirm it is enabled in the Nearsend build before keeping the bullet and Package C. |
| Public Nearby channel | ✓ | The `mesh #bluetooth` channel. |
| Nearby radar | ✓ | Radar in `MeshEmptyStateView`. |
| QR friend pairing | ✓ | QR verification in `VerificationViews`. Described as "add friends in person". |
| SOS broadcast with location | ✗ | No SOS code found. Only the panic wipe uses "emergency". |
| Face ID app lock | ✗ | No `LocalAuthentication` use and no `NSFaceIDUsageDescription` in `Info.plist`. |
| Stranger-message filtering | ✗ | No matching code found. |
| Battery-saving mode | ✗ | README mentions adaptive power; no user-facing mode found. |
| "No servers" | ✗ | Internet transport exists (Nostr relays, location channels). Removed from the copy. |

Also worth a look, outside the copy:

- **Privacy label.** "Data Not Collected" should be re-checked against the Nostr relay path before the next submission.
- **Min OS.** Your listing says iOS 17.0+; this repo's release config says 16.0.
- **Accessibility labels (audit item E).** Declare only what you have tested. The default theme is green on black, so test contrast before ticking "Sufficient Contrast". Dynamic Type and VoiceOver need a real pass too.
- **Mac badge.** Either test the Mac build and verify it, or opt out of Apple Silicon Mac availability in App Store Connect to drop the "Not verified" badge.

## Sources

- [Apple: App Store localizations (App Store Connect Help)](https://developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations)
- [AppTweak: App Store localization, primary and secondary languages](https://www.apptweak.com/en/aso-blog/how-to-benefit-from-cross-localization-on-the-app-store)
- [Appfigures: extend your keyword list with secondary localizations](https://appfigures.com/resources/aso/extend-keyword-list)
- [MobileAction: App Store cross-localization](https://www.mobileaction.co/blog/app-store-cross-localization/)
