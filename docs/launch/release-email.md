# ChirpChirps 2.0 launch email: draft for Jackson's approval, nothing sends

Drafted 2026-12-17 on branch `launch-email`. For the chirpchirps.com "Coming to iPhone" list.
Source item: docs/NEXT.md, "Release day for chirpchirps.com's list". Model: PlotSlop's
`/root/PlotSlop/docs/launch/RELEASE-EMAIL.md` (the item names creasecracker.com's copy at
`/root/crease-cracker/site/deploy/signup/RELEASE-EMAIL.md`; same Resend question).
Nothing here sent, queried or read the list. The list is untouched.

## Status

- Words: waiting for Jackson's OK.
- Sender: **not set up.** The item says the sender is not set up and waits on the same Resend
  question as creasecracker.com. Nothing on this box sends mail for chirpchirps.com.
- Needed from Jackson: (1) the sending address (suggest `hello@chirpchirps.com`) and permission to
  verify chirpchirps.com as a sending domain in Resend (SPF, DKIM and a DMARC record); or the
  one address he picks if he wants a different route. (2) A Resend API key for this project alone
  (a key of another project is not used for this). (3) His OK on the words below.
- Not before: 2.0.0 is on sale (release is Jackson's click; it is not on sale yet).

## The email

From: ChirpChirps (the sending address Jackson picks)
Reply-To: support@unpossible.studio (the contact the privacy page gives)
Subject: ChirpChirps is on the App Store
Preheader: You asked us to tell you. Talk to your group with no signal.

> ChirpChirps 2.0 is out on the App Store.
>
> You asked us to tell you, so here it is. ChirpChirps is a walkie-talkie for your group when
> there is no signal. Hold the button to talk. Phones connect straight to each other, so it
> works on a ski lift or at a festival.
>
> You get Chat, Nearby with Find, Block and Report, roll call, and a check-in that asks every
> time. Demo Mode lets you try it with pretend friends.
>
> Joining a birdhouse is free, and so is starting one for up to 4 people. Big Birdhouse is $4.99,
> once. Friends who join never pay.
>
> iPhone only. Everyone needs the app on their own phone.
>
> Get it: https://apps.apple.com/app/id6761436901
>
> This is the only email we will send. We are deleting the list now, your address with it.
> Questions: support@unpossible.studio.
>
> ChirpChirps, from Unpossible Studio LLC
> chirpchirps.com
> Unpossible Studio LLC, 4522 W Village Dr #1616, Tampa, FL 33624

Body word count (first line through the support line, before the signature): under 145. Subject 6 words.

Claim check (each line against `v2/REVIEW-NOTES-2.0.0.txt` and
`fastlane/metadata/en-US/description.txt`):
- walkie-talkie, no signal, phones connect to each other, ski lift, festival: description line 1.
- hold to talk: Talk. Chat: "Texts to everyone in your birdhouse".
- Nearby with Find, Block and Report: Nearby in both files. Roll call: both.
- check-in asks every time: "it asks every time" (description), review notes (later taps ask each time).
- Demo Mode with pretend friends: review notes ("Try it with pretend friends").
- Free join and up to 4: description, BIG BIRDHOUSE. $4.99 once, friends never pay: description and the task.
- iPhone only: review notes. Mailing line: `site-deploy/mailing.json` (the public business address
  the site footer already shows).
- No price on the App Store page is promised beyond $4.99; if Jackson changes the price in App
  Store Connect, change the email first.

Notes for the send:
- Plain text with a matching simple HTML part. No tracking pixels, no click tracking, no images.
- The preheader is the hidden first line of the HTML part only.
- The App Store link is the app record's id (6761436901). It works only once 2.0.0 is released.
  Open it on a phone before the send.
- No em dashes (checked by eye; `site-deploy/deploy.sh` gates the site, not docs).
- Open question for Jackson: the privacy page says the list "is shared with no one". A sending
  service (Resend) handles each address to deliver the email. Either say so on the privacy page
  in the release-day site change, or he accepts that wording as is. Not changed here.
- Unsubscribe: the privacy page promises removal by email to support@unpossible.studio. A single
  one-time email that also deletes the list is covered by that line. If Resend's broadcast tools
  are used instead of one-at-a-time sends, they add their own unsubscribe link; avoid that and
  send one message per address so no address sees another.

## Lint

`site-deploy/check_mailing.py` checks the postal-address flag on the site (footers, contact lines,
JSON-LD). It is not a copy lint and does not touch email, so it was not run for this draft. The
only copy check is by eye plus `grep` for em dashes on this file.

## After Jackson OKs the words and the sender

| # | Step | Who |
|---|------|-----|
| 1 | Approve the words above, the From address, and the Reply-To | Jackson |
| 2 | Decide the privacy-page "shared with no one" wording (see notes) | Jackson |
| 3 | Create the Resend key for chirpchirps.com alone and verify the sending domain (DNS records) | Jackson (key, DNS access) then session (records) |
| 4 | Hold until 2.0.0 is released and the App Store link opens on a phone | Jackson (release), session (check link) |
| 5 | Jackson says "send". Session sends one message per address, one at a time, from the VPS, with the key in a chmod-600 env file. Counts sent and bounced only; no address in chat or logs | Jackson (go), session |
| 6 | Delete the list: stop `chirpchirps-signup`, remove the list file, disable and remove `chirpchirps-signup.service`, `chirpchirps-backup.service` and `chirpchirps-backup.timer` | session |
| 7 | Delete the backups: `/var/backups/chirpchirps` on the VPS and the Mac's `~/Downloads/chirpchirps-signup-backups` (our own folder only) | session |
| 8 | In the same site change, remove the signup form and put the App Store link back; update the privacy page's "Release list" section (the list is gone) and run `site-deploy/deploy.sh` | session; Jackson OKs the deploy |
| 9 | Close the NEXT.md item and note the date | session |

Retention: the NEXT item and the privacy page both promise deletion of the list and its
backups after the one email. The nightly backup timer (`chirpchirps-backup.timer`, 17:45 UTC)
keeps the newest 14 on the VPS and 3 on the Mac, so it must be removed in step 6 and the
folders deleted in step 7, not left to age out. Do not remove the timer before the send:
the backups protect the list until then.
