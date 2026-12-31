import Foundation

/// How a bird comes to the branch and leaves it, as plain numbers: where it is
/// against its seat, its wings, and how far the branch gives. In units of the
/// bird's own width, so near and far birds fly alike.
public enum FlockFlight {
    public struct Pose: Equatable, Sendable {
        /// From the seat, in bird widths: x toward the side it comes from, y up is negative.
        public var x = 0.0, y = 0.0
        public var scale = 1.0
        /// Squash on touching down and crouch before leaving: 1 is at rest.
        public var stretch = 1.0
        /// Nil: wings folded. Else 0 (down) to 1 (up).
        public var wing: Double?
        public var beakOpen = false
        /// Nose up, in degrees.
        public var tilt = 0.0
        /// Feet drawn up under it, in flight.
        public var tucked = false
        public var opacity = 1.0
        public init() {}
        public static let resting = Pose()
    }

    /// The moment the feet touch the branch.
    public static let touch: TimeInterval = 1.05

    /// `t` seconds after they came into reach.
    public static func landing(_ t: TimeInterval) -> Pose {
        var p = Pose()
        guard t >= 0 else { p.opacity = 0; return p }
        if t < touch {
            let u = t / touch, left = 1 - u
            // One curve in from the side and above, slower all the way down, with just
            // enough speed left at the branch to make it give (critic, 2026-12-31).
            p.x = 3.1 * left * left + 0.3 * left
            p.y = -2.0 * pow(left, 1.6) - 0.25 * left
            p.scale = 0.55 + 0.45 * ease(u)
            // Quick beats that slow and open as it brakes.
            p.wing = 0.5 + 0.5 * cos(2 * .pi * (6.2 * u - 1.4 * u * u))
            // Level on the way in, then it rears back to brake, feet reaching.
            p.tilt = 26 * sin(.pi * u * u)
            p.tucked = u < 0.62
            return p
        }
        let s = t - touch
        p.stretch = 1 - 0.28 * exp(-7 * s) * sin(17 * s)
        p.wing = s < 0.16 ? 0.9 * (1 - s / 0.16) : nil
        p.beakOpen = s > 0.12 && s < 0.42
        return p
    }

    /// `t` seconds after they went out of reach: a crouch, one last chirp, away.
    public static func leaving(_ t: TimeInterval) -> Pose {
        var p = Pose()
        let hop = 0.55
        if t < hop {
            let u = max(0, t) / hop
            p.stretch = 1 - 0.14 * sin(.pi * u)
            p.beakOpen = t > 0.05 && t < 0.42
            return p
        }
        let u = min(1, (t - hop) / (Flock.leaving - hop)), k = u * u * (3 - 2 * u)
        p.x = -4.2 * k
        p.y = -2.7 * k - 0.25 * sin(.pi * u)
        p.scale = 1 - 0.55 * k
        p.wing = 0.5 + 0.5 * cos(2 * .pi * 7 * u)
        p.tilt = 20 * sin(.pi * u)
        p.tucked = u > 0.12
        p.opacity = u > 0.8 ? (1 - u) / 0.2 : 1
        return p
    }

    /// How far the branch gives at the seat, `t` seconds after a landing (or after
    /// a take-off, `lift`), as part of a bird's width. It rocks and settles.
    public static func dip(_ t: TimeInterval, lift: Bool = false) -> Double {
        let s = t - (lift ? 0.55 : touch)
        guard s > 0, s < 2 else { return 0 }
        return (lift ? -0.06 : 0.11) * exp(-3.2 * s) * sin(11 * s)
    }

    /// Slow at the end, like something braking.
    static func ease(_ u: Double) -> Double { let v = 1 - min(1, max(0, u)); return 1 - v * v * v }
}
