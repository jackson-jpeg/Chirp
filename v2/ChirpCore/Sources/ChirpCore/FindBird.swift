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
    public static func pose(meters: Double, bearing: Double?) -> Pose {
        let m = max(meters, 0)
        return Pose(heading: bearing.flatMap { $0.isFinite ? $0 : nil },
                    nearness: nearness(meters: m),
                    song: Find.tapInterval(meters: Int(m.rounded())),
                    closeness: closeness(meters: m),
                    meters: Int(m.rounded()))
    }

    /// What the line knows, with no ranging.
    public static func pose(_ fallback: Find.Fallback) -> Pose {
        switch fallback {
        case .inRange:
            return Pose(heading: nil, nearness: 0.65, song: 0.7, closeness: .nearby, meters: nil)
        case .throughOthers:
            return Pose(heading: nil, nearness: 0.3, song: 1.4, closeness: .throughFriends, meters: nil)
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

    public static func closeness(meters: Double) -> Closeness {
        switch meters {
        case ..<1.5: .almostThere
        case ..<4: .veryClose
        case ..<12: .close
        case ..<30: .onTheWay
        default: .farOff
        }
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

    /// The line under it, by tier.
    public static func line(_ c: Closeness, name: String) -> String {
        switch c {
        case .farOff, .onTheWay, .close, .veryClose, .almostThere:
            "Follow the bird. It sings faster as you get closer to \(name)."
        case .nearby: "Your phones can hear each other. Follow the song."
        case .throughFriends: "Heard through a friend's phone. Make \(name)'s phone sing and listen."
        case .notHeard: "We'll keep listening and sing when \(name)'s phone is heard."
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
