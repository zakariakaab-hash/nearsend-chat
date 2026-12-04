# App Store text for 1.0.2

Drafted 4 Dec 2026. Not entered in App Store Connect yet (that needs version 1.0.2 and your OK).
Per language: `metadata/<locale>.md`, generated and checked by `scripts/store_metadata.py` (lengths, keyword bytes,
no repeated words, no dashes as punctuation). Edit the script, then run it again.

## Decisions

- **Name:** keep the brand first. English and German: "Nearsend: Offline Messenger". Other languages use the phrase
  people there type, for example "Nearsend: Chatt utan internet" (Swedish), "Nearsend : Chat hors ligne" (French),
  "Nearsend：圏外でもチャット" (Japanese).
- **Subtitle:** "Bluetooth chat, no internet". It puts the best measured search, "bluetooth chat" (popularity 22,
  difficulty 11, US), together as a phrase and adds "internet". The brief's "Bluetooth Offline Chat" would repeat
  "offline" from the name, which wastes space.
- **Promotional text** (can change any time, no review): "No signal? No problem. Message your friends nearby over
  Bluetooth, and other phones with the app pass it along. No internet, no account."
- **Description:** the brief's 10 parts in plain words: opening, the problem, how it works, relaying, private chats,
  groups, other features, scenarios, requirements (Bluetooth on, app open or in the background, swiped away means no
  messages, 10 to 50 m), privacy and honest limits (not audited, SOS does not call emergency services).

## Claims checked against the app

| Claim in the text | True because |
|---|---|
| No internet, SIM, account or phone number | No sign-up, no servers |
| Up to 5 phones away | `startTTL = 5` |
| Kept up to 24 hours | `holdTime = 24 h` |
| End to end encrypted private messages; groups encrypted per member | `MeshCrypto`, group send |
| You see when a message has been delivered | Delivered only after the recipient's confirmation |
| Photos, voice messages, small files such as a ticket | Files up to about 60 KB |
| Radar, QR code, Nearby channel (not encrypted), SOS with optional location, Face ID lock, 12 languages | In the app |
| About 10 to 50 metres per phone | Our stated range; no guarantee is made |
| Not independently audited | True |

Not claimed on purpose: messages while the app is closed, any fixed range, forward secrecy, an audit, emergency calls.

## Emergency numbers in the text

112 in Swedish, Spanish, French, German, Portuguese, Italian, Turkish and Russian; 110 or 119 in Japanese; "your local
emergency number" in English, Arabic and Chinese, which cover many countries.
