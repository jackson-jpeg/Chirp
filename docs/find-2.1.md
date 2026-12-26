# Find 2.1: a bird that flies toward your friend

Branch `find-2.1` (from `release-2.0.1` acbbdc2). The lead, 2026-12-25: "I can't find you, there
is no signal, and there are forty thousand people here" is a need.

## The promise (on every Find screen and every request card)

> You can find each other only while you both keep this on, and it stops by itself after ten minutes.

How the code keeps it (ChirpCore `FindLine`, each rule with a test in `FindLineTests`):

- Asked for by a tap (Find on a friend) and accepted by a tap (Accept on their card), every time.
  An ask starts nothing on the phone that gets it. Not now tells the asker, kindly.
- Both phones show that it is on: the Find screen says "On for you both · N min left", and every
  tab shows a banner with Stop while it is on or asked.
- It stops by itself ten minutes after it went on, when either one closes it (2.0 dropped back to
  "offered" on a stop; 2.1 stops for both), or when they land. An unanswered ask lapses after two
  minutes.
- One find at a time: a third friend who asks is told you are finding someone else.
- Nothing leaves the two phones: the Nearby Interaction tokens go only on the whisper channel
  (sealed pairwise, friends only, `Admission`); no location, no server, no map.
- A 2.0 phone fits the same rules: opening Find there is its ask, opening it on your ask is its yes.

## The three versions, chosen by the phone itself

The app reads `NISession.deviceCapabilities` at run time; it never trusts a list of models.

| Version | Needs | What you see |
|---|---|---|
| Points | both phones range, this one reports direction | The bird sits on a ring around you at your friend's bearing, faces that way, grows and sings faster as you close in |
| Warmer | both range, no direction here | The bird in the middle, growing and singing faster as you close in: warmer, colder |
| Near or far | either phone cannot range | The line itself: "Close by: your phones can hear each other", or "Further off: heard through a friend's phone", with Make Maya's phone sing as the way to close the last metres |

No numbers unless you tap the bird ("About 12 meters"). Landing: within arm's reach (0.5 m,
three readings in a row) both phones show the same picture, the two birds side by side on one
wire, and Find goes off on both.

## Which iPhones

The app decides from the phone's own flags at run time. This table is what to expect, and the
28th checks it. Sources: Apple's "Ultra Wideband availability" (support.apple.com/en-us/109512);
developer reports on Apple's forums (threads 724997, 719378, 720292, 742183) for direction.

| iPhone | Ranging chip (Apple says) | Bird version, peer to peer, no camera |
|---|---|---|
| 11, 12, 13 families | U1 | Points (developer reports) |
| 14 family | U1 | Warmer: distance, no direction (developer reports, one relaying Apple DTS) |
| 15, 16 families | U2 | Warmer, as far as reported (one conflicting report) |
| 17 family, Air | U2 | Unknown: no report found. The 28th settles it if one is there |
| SE (every generation), 16e, 17e | none | Near or far |

Some countries have no Ultra Wideband (Apple's page): there the phone reports no ranging and gets
near or far. Both phones must range for distance; if either cannot, both get near or far.

So on most iPhones sold since 2022 the bird says warmer or colder but cannot turn. Apple's way to
turn on those is camera assistance (`isCameraAssistanceEnabled`, ARKit): it needs the camera
permission and the phone held up.

**Decided (the lead, 2026-12-25): no camera.** Asking for the camera to draw an arrow would cost
the promise more than the arrow is worth. Warmer is the main version, because most people get it.

## Warmer, the main version: five bands you can tell apart with your eyes half shut

| Band | Distance | Sky (top) | Call |
|---|---|---|---|
| Far off | 25 m and more | cool blue `#8EBFEA` | 1 chirp, 2.4 s quiet |
| On the way | 15 to 25 m (20) | teal `#86E8DD` | 1 chirp, a little higher, 1.4 s quiet |
| Close | 7 to 15 m (10) | green `#A8EB8C` | 2 chirps, higher, 0.8 s quiet |
| Very close | 3 to 7 m (5) | sun `#FFD447` | 2 chirps, higher, 0.35 s quiet |
| Almost there | under 3 m (2) | coral `#FF9466` | 3 chirps, highest, 0.12 s quiet |

The band changes only when the readings are 15% past a border (`FindBird.closeness(meters:previous:)`),
so standing at a border never flickers it (`standingStillTheBandNeverFlickers`). Every call plays
whole, with a tap for each chirp, so it is felt in a pocket too. `docs/find-films/song.py` renders
the call exactly as the phone plays it. The distance shows only on a tap: meters, or feet on a
phone set to US units.

## The angles you cannot trust (from Apple's "Meet Nearby Interaction", WWDC20)

- Direction comes only inside a cone that "roughly corresponds with the Ultra Wide camera's field
  of view". Outside it (to your side, behind you): distance, no direction. The bird stops turning
  and says "Turn slowly: Maya is behind you or out of your phone's view." Assumed: 60 degrees
  either side.
- "Brick walls, people, or any body or object in between devices may reduce measurement
  availability." Your own body, when your friend is behind you, or a phone held low at your side.
- "Devices should be held in the portrait orientation." Face down or flat: distance, no direction.
- Distance and direction are both optional in every update; any reading can be empty.
- A heading is held 1.5 s after direction drops out, then let go; the bird never guesses.
- Readings jitter: the bird follows the median of the last five; one reading under arm's reach is
  never a landing.

## The scripted friend (Demo Mode and the films)

The lead's ruling (b), 2026-12-25: one simulator and the scripted friend are the proof; two real
iPhones on December 28 for what only they can show. The scripted friend (`FindSim`) feeds the same
readings a session gives (distance, direction vector, empty, paused) ten times a second, through
the same code (`FindCenter.ingest`, `FindSmoother`, `FindLine`). Its noise and gaps follow the list
above; the numbers it assumes (60 degree cone, 8 cm plus 1% distance noise, 4 degree direction
noise, 5% empty readings, 40% behind a body) are checked on the 28th. Simulators report no
ranging at all (`supportsPreciseDistanceMeasurement` false), so the films force a version with
`-FindTier`; in the shipped demo the version is the phone's own.

## For December 28, two real iPhones (short)

1. **First, before anything else: do both phones land the bird together, within arm's reach, at
   the same moment?** It is the only thing anybody will tell a friend about, and the one thing only
   two real phones can show.
2. Which version each phone gets (the screen shows it): note the model of each.
3. Walk from 30 m apart in the open: does the bird grow and the song speed up steadily, or jump?
4. Friend behind you, then a phone in a pocket, then face down: does the bird say so and pick up again?
5. A crowd between you: how far does ranging reach before it goes to near or far?
6. Ask, Not now, Accept, Stop on the banner, and leave it on for ten minutes: does it stop on both?

## What the films showed (2026-12-25, Shared iPhone Pro Max A, one simulator)

The lead's ruling (b): one simulator with the scripted friend, through the same path as a real
session (`FindCenter.ingest` → `FindSmoother` → `FindLine`). Two simulators at once are not
possible under the Mac lane rules. Five films, `FindFilmTests` (`FIND_FILM=1`), all pass:

1. Ask, accept, follow, land (points): asking card, "On the way, ahead, a little to your right",
   meters only on a tap, "Close, straight ahead", both birds on one wire.
2. Near or far: "Close by", the banner on Talk, Stop on the banner.
3. The refusal: Priya taps Not now, "Priya said not now."
4. Three on one line: Jon asks during Maya's find and is told; "Turn slowly" when she is behind
   you; it still lands.
5. Lost line ("Listening"), pocket ("Paused"), face down (distance with no direction); each
   picks up again and lands.

Core: 35 tests in FindLine, FindBird, FindSim, Find and Demo pass.

## Dec 26: old suites and the joined film

- AppStoreScreenshots and ReviewRecording pass on the new Find screen. SmallScreen failed twice at the largest text size (Find no longer scrolled there); the accessibility-size scroll is back and SmallScreen passes 4 of 4, FindFilmTests 6 of 6 (run result-20261226-001911).
- On Almost there the bird turns to look at you (warmer-2-m.jpg).
- The joined film, 345 s, 161 MB, stays on the mini: /Users/sanger/agent-scratch/chirp-1/film-cut/find-2.1-films-2.mp4 (the earlier cut without the turned bird is find-2.1-films.mp4 next to it).
