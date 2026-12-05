# How Nearsend protects your messages

Last updated 5 December 2026. The technical details are in the [security architecture](https://github.com/zakariakaab-hash/nearsend-chat/blob/ios-app/docs/nearsend-chat/security-architecture.md).

## What stays on your phone

Your chats, photos, voice notes, contacts and settings. Nearsend has no servers and no accounts. Chats are not included
in iCloud backups. Your secret key is kept in the iPhone Keychain and never leaves the phone, except inside the
password-protected file you make with "Move to another phone".

## What is sent, and who can read it

- **Private chats and groups:** encrypted on your phone so only the people in the chat can read them. Phones that pass
  a message along cannot read it.
- **Nearby channel, announcements and SOS:** not encrypted, so everyone nearby can read them. They are signed, so a
  fake under the name of someone you verified stands out.

## What people nearby can see

That your phone runs Nearsend, a random id for your phone, and your nickname and picture unless "Hide me from
strangers" is on (it is on by default for new installs). For private messages they can see which ids are talking and
when, but not what is said.

## How keys work

Each phone makes its own key pair the first time it opens. You can check that you are talking to the right person by
scanning each other's code in person, or comparing the fingerprint on the profile.

## Known limits

- Nearsend has **not** been independently security audited yet.
- There is no forward secrecy yet: if someone steals your phone and your key, they could read recorded past messages
  between you and your contacts. This is planned for a later version.
- Your phone's id does not change yet, so a scanner could notice the same phone in different places. Rotating ids are
  planned.
- Nothing arrives while the app is swiped away.
- SOS only reaches phones with Nearsend nearby. It does not call emergency services. In an emergency, call your local
  emergency number.

Questions or a security report: support@nearsend.app
