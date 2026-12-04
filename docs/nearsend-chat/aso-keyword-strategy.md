# Keyword strategy

Updated 4 Dec 2026.

## How Apple search reads the page

Only the name, subtitle, keyword field and primary category (Social Networking) are searched; the description is not.
Words count once across the three fields, so a word in the name is never repeated in the keyword field. Singular and
plural count as the same word. Keyword field: 100 bytes, commas without spaces.

## Measured data (US App Store, Sonar, 30 Nov 2026)

| Search | Popularity | Difficulty | Use |
|---|---|---|---|
| walkie talkie | 58 | 59 | Keyword field; too hard for the name |
| bluetooth chat | 22 | 11 | Subtitle, as one phrase. The top result is weak |
| offline messenger | 20 | 12 | Name |
| mesh chat | 8 | 34 | Keyword field ("mesh") |
| no internet chat | 5 | 5 | Covered by subtitle and name words |

Competitors (US): Bridgefy 2.5 stars from 67 ratings, bitchat 4.7 from 529, about ten new apps with almost no ratings.
Ratings move search rank, so the rating prompt in 1.0.2 is part of the keyword plan.

## Per language

Keyword fields for the 11 other languages are written from the same intent (offline, mesh, nearby, airplane mode,
festival, hiking, camping, SOS, outage, encrypted) in the words people use there, not word-for-word translations.
**They are not measured yet**: the keyword tools were offline on 4 Dec. When Sonar or ASO Atlas is reachable, measure
the top 10 terms in Sweden, Germany, France, Spain and Japan first, and replace any term with no demand.

Byte limits matter: accented letters take 2 bytes, Arabic and Cyrillic 2, Chinese and Japanese 3, so those fields hold
fewer terms.

## What to measure after 1.0.2

- Rank for "offline messenger" and "bluetooth chat" (US, SE, DE) every week for 4 weeks.
- Product page conversion in App Store Connect.
- If "bluetooth chat" does not reach the top 5 in 4 weeks, try "Offline Messenger: Nearsend" as the name in the next
  version and compare.
