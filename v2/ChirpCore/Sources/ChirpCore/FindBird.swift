import Foundation

/// Find 2.1's one picture: a bird that flies toward your friend.
///
/// What a phone can do is read from the phone itself at run time (Nearby
/// Interaction's device capabilities), never from a list of models:
/// - `.points`: distance and direction. The bird turns as you turn.
/// - `.warmer`: distance, no direction. The bird grows and sings faster as
///   you get closer: warmer, colder.
/// - `.nearFar`: no ranging on one of the two phones. The line itself still
///   knows whether your phones hear each other directly or through friends.
public enum FindBird {
    public enum Tier: Equatable, Sendable {
        case points, warmer, nearFar

        /// Both phones must range for a distance; this phone must report
        /// direction for the bird to turn.
        public static func of(preciseDistance: Bool, direction: Bool, theyRange: Bool) -> Tier {
            guard preciseDistance, theyRange else { return .nearFar }
            return direction ? .points : .warmer
        }
    }

    /// The words, never a number unless asked for.
    public enum Closeness: Equatable, Sendable {
        case farOff, onTheWay, close, veryClose, almostThere
        /// Near or far: heard directly, heard through friends, not heard.
        case nearby, throughFriends, notHeard
    }

    public struct Pose: Equatable, Sendable {
        /// Degrees from straight ahead, positive to your right; nil when the
        /// phone does not know (no direction, behind you, out of its view).
        public let heading: Double?
        /// 0 (far) to 1 (arm's reach): the bird's size and its sky's warmth.
        public let nearness: Double
        /// Seconds between chirps; nil for silence.
        public let song: TimeInterval?
        public let closeness: Closeness
        /// Whole metres, shown only when the person taps to ask.
        public let meters: Int?
    }

    /// A ranging fix. `bearing` is nil whenever the phone gives no angle.
    /// `previous` is the band shown last, so a noisy reading at a border does
    /// not flip the sky and the song back and forth.
    public static func pose(meters: Double, bearing: Double?, previous: Closeness? = nil) -> Pose {
        let m = max(meters, 0)
        let c = closeness(meters: m, previous: previous)
        return Pose(heading: bearing.flatMap { $0.isFinite ? $0 : nil },
                    nearness: nearness(meters: m),
                    song: song(c)?.secondsPerChirp,
                    closeness: c,
                    meters: Int(m.rounded()))
    }

    /// What the line knows, with no ranging.
    public static func pose(_ fallback: Find.Fallback) -> Pose {
        switch fallback {
        case .inRange:
            return Pose(heading: nil, nearness: 0.65, song: song(.nearby)?.secondsPerChirp, closeness: .nearby, meters: nil)
        case .throughOthers:
            return Pose(heading: nil, nearness: 0.3, song: song(.throughFriends)?.secondsPerChirp, closeness: .throughFriends, meters: nil)
        case .outOfRange:
            return Pose(heading: nil, nearness: 0.05, song: nil, closeness: .notHeard, meters: nil)
        }
    }

    /// 1 at arm's reach, 0 at 60 m or more, even steps on a log scale so the
    /// last few metres still move the bird.
    public static func nearness(meters: Double) -> Double {
        let reach = FindLine<Int>.landingMeters
        guard meters > reach else { return 1 }
        let v = 1 - log(meters / reach) / log(60 / reach)
        return min(max(v, 0), 1)
    }

    /// Five bands, so 20, 10, 5 and 2 meters each look and sound unlike the
    /// others: far off (25 m and more), on the way (20), close (10), very
    /// close (5), almost there (2).
    public static func closeness(meters: Double) -> Closeness {
        switch meters {
        case ..<3: .almostThere
        case ..<7: .veryClose
        case ..<15: .close
        case ..<25: .onTheWay
        default: .farOff
        }
    }

    /// How far past a border a reading must be before the band changes: 15%.
    public static let bandMargin = 1.15

    /// The band, held at a border until the readings are clearly across it.
    public static func closeness(meters: Double, previous: Closeness?) -> Closeness {
        let now = closeness(meters: meters)
        guard let previous, previous != now, ranging.contains(previous) else { return now }
        // Still within the margin of the band shown last: keep it.
        if closeness(meters: meters * bandMargin) == previous || closeness(meters: meters / bandMargin) == previous {
            return previous
        }
        return now
    }

    /// The bands that come from a measured distance (not near or far).
    public static let ranging: [Closeness] = [.farOff, .onTheWay, .close, .veryClose, .almostThere]

    /// The sky for a band, top and bottom, as 0xRRGGBB: from a cool blue far
    /// off, through teal and green, to sun and then coral at arm's reach. Each
    /// is lighter or warmer than the last, so it reads with your eyes half shut.
    public struct Sky: Equatable, Sendable {
        public let top: UInt32
        public let bottom: UInt32
    }

    public static func sky(_ c: Closeness) -> Sky {
        switch c {
        case .farOff, .notHeard: Sky(top: 0x8EBFEA, bottom: 0xD9E9F6)
        case .onTheWay, .throughFriends: Sky(top: 0x86E8DD, bottom: 0xE0F7F0)
        case .close: Sky(top: 0xA8EB8C, bottom: 0xEEF8D2)
        case .veryClose, .nearby: Sky(top: 0xFFD447, bottom: 0xFFF0BF)
        case .almostThere: Sky(top: 0xFF9466, bottom: 0xFFD79A)
        }
    }

    /// The friend's chirp, sung as a call: `calls` chirps in a row, raised by
    /// `pitch` (1 is the chirp as made), then `interval` seconds of quiet.
    /// Every call plays whole. Closer is more chirps a second, more chirps in
    /// a call and higher, so it is heard, not only seen.
    public struct Song: Equatable, Sendable {
        public let interval: TimeInterval
        public let calls: Int
        public let pitch: Double

        /// About how often a chirp is heard (a chirp is about 0.3 s): the
        /// bird's wingbeat follows it.
        public var secondsPerChirp: TimeInterval { (interval + 0.3 * Double(calls)) / Double(calls) }
    }

    public static func song(_ c: Closeness) -> Song? {
        switch c {
        case .farOff: Song(interval: 2.4, calls: 1, pitch: 1.0)
        case .onTheWay, .throughFriends: Song(interval: 1.4, calls: 1, pitch: 1.06)
        case .close: Song(interval: 0.8, calls: 2, pitch: 1.12)
        case .veryClose, .nearby: Song(interval: 0.35, calls: 2, pitch: 1.19)
        case .almostThere: Song(interval: 0.12, calls: 3, pitch: 1.26)
        case .notHeard: nil
        }
    }

    /// The distance, only when asked for: meters, or feet on a phone set to US
    /// units. Rounded so it does not flicker: whole meters, feet to the nearest 5.
    public static func distance(meters m: Double, feet: Bool) -> String {
        if feet {
            let ft = m * 3.28084
            let n = ft < 10 ? max(1, Int(ft.rounded())) : Int((ft / 5).rounded()) * 5
            return "About \(n) \(n == 1 ? "foot" : "feet")"
        }
        let n = max(1, Int(m.rounded()))
        return "About \(n) \(n == 1 ? "meter" : "meters")"
    }

    /// The headline for a pose.
    public static func words(_ c: Closeness) -> String {
        switch c {
        case .farOff: "Far off"
        case .onTheWay: "On the way"
        case .close: "Close"
        case .veryClose: "Very close"
        case .almostThere: "Almost there"
        case .nearby: "Close by"
        case .throughFriends: "Further off"
        case .notHeard: "Out of earshot"
        }
    }

    /// Which way the last band change went: warmer is closer.
    public enum Trend: Equatable, Sendable { case warmer, colder }

    /// Closer bands come later in `ranging`.
    public static func trend(from old: Closeness?, to new: Closeness) -> Trend? {
        guard let old, let a = ranging.firstIndex(of: old), let b = ranging.firstIndex(of: new), a != b else { return nil }
        return b > a ? .warmer : .colder
    }

    /// The line under the headline. With no arrow, the line is the guide:
    /// each band says what to do, and going the wrong way says so.
    public static func line(_ c: Closeness, name: String, trend: Trend? = nil) -> String {
        if trend == .colder, ranging.contains(c) { return "Colder. Try another way." }
        switch c {
        case .farOff: return "Start walking. The sky warms as you head toward \(name)."
        case .onTheWay: return "Keep walking and listen. A faster song is warmer."
        case .close: return "Warmer. \(name) is near."
        case .veryClose: return "Very warm. Look around for \(name)."
        case .almostThere: return "Hot. \(name) is a few steps away."
        default: break
        }
        switch c {
        case .throughFriends: return "Heard through a friend's phone. Make \(name)'s phone sing and listen."
        case .notHeard: return "We'll keep listening and sing when \(name)'s phone is heard."
        default: return "Your phones can hear each other. Follow the song."
        }
    }

    /// The promise, on every Find screen and request card, in one sentence.
    public static let promise = "You can find each other only while you both keep this on, and it stops by itself after ten minutes."

    /// How a find ended, in one line; nil when there is nothing to say.
    public static func ending(_ how: FindLine<PeerID>.Ending, name: String) -> String? {
        switch how {
        case .found: "You found each other."
        case .timeUp: "Find stopped by itself after ten minutes."
        case .youStopped: nil
        case .theyStopped: "\(name) stopped finding."
        case .declined: "\(name) said not now."
        case .busy: "\(name) is finding someone else right now. Try again in a bit."
        case .lapsed: "\(name) didn't answer. Try again, or make their phone sing."
        }
    }
}
