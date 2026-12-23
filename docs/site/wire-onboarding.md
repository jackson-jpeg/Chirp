# The wire as the app's first minute (sketch, not built)

The site's wire (`site/wire.js`, branch `site-wire`) and the app's first minute should be
the same moment, so someone who played with the page already knows the app.

Honest to 2.0: a voice passes through at most one friend's phone (ChirpCore gives audio one
relay; texts up to three). Neither is proven on two real iPhones yet, so neither the page
nor the app promises a range.

## Today (2.0)

Welcome, then Make your bird (name, colors, chirp), then Start or join a birdhouse, then
Talk. The microphone is asked for on the first hold of the talk button.

## Sketch

1. **Your bird lands on the wire** (replaces the Welcome card). The scene is the site's:
   campsite, mountain, lake, a friend on the far side. One line: "Hold your bird and say
   something." Nothing is asked yet.
2. **First hold asks for the microphone**, with the same words as the site: "Your voice goes
   only to friends in your birdhouse." If they say no, the demo friend plays "hey, where are
   you guys?" so the moment still lands, and Talk later asks again.
3. **Let go: the voice travels to the demo friend on the ridge**, who chirps and passes it to
   the far friend, who says it out loud (this is demo mode, so nothing leaves the phone: the
   recording plays back locally, like today's Demo birdhouse).
4. **Tap the ridge friend to send them home**; the next try goes round the lake through the
   other friend. Take both away and the far friend is out of reach. One line: "Your friends'
   phones are the signal. Invite them."
5. **Then Make your bird and the invite**, as today. The scene's birds become the real
   birdhouse as friends join.

What it reuses: `TalkScene` (birds on a wire), the demo birdhouse (`NearbyDemo`, demo mode),
the live meters (`LiveVoiceMeter`), and the route words on Nearby ("Through Jon's phone").

What it needs before it is built: Jackson's OK on the flow and the words (a taste call), and
the two-iPhone proof of one relay, so the app does not show what it cannot do.
