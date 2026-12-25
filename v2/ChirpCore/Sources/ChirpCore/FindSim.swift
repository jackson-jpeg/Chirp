import Foundation

/// What a Nearby Interaction session reports, sample by sample: what the app
/// gets from `session(_:didUpdate:)` (distance, direction), nothing (an
/// update with no object, or `didRemove`), or a pause (`sessionWasSuspended`).
public enum FindReading: Equatable, Sendable {
    case object(distance: Float?, direction: SIMD3<Float>?)
    case nothing
    case suspended
}

/// The scripted friend for Demo Mode and the films: what a real session
/// would report, noise and gaps included, so it goes through the same code
/// as a real one (`FindSmoother`, then `FindLine`).
///
/// What Apple says ("Meet Nearby Interaction", WWDC20), and what we assume:
/// - Direction comes only inside a cone that "roughly corresponds with the
///   Ultra Wide camera's field of view"; outside it, distance but no
///   direction. Assumed: 60 degrees either side of straight ahead.
/// - "Brick walls, people, or any body or object in between devices may reduce
///   measurement availability." Assumed: a body in the way (a friend behind
///   you, a phone in a hand at your side) drops 40% of readings and doubles
///   the noise.
/// - "Devices should be held in the portrait orientation." Assumed: face down
///   or flat, distance holds but direction goes.
/// - Distance and direction are both "nullable": any reading can be empty.
///   Assumed: 5% of readings are empty even in the open.
/// - Noise, assumed: distance 8 cm plus 1% of the range, direction 4 degrees,
///   ten readings a second. Every assumption here is checked on two real
///   phones (docs/find-2.1.md, the December 28 list).
public enum FindSim {
    public static let rate: Double = 10
    public static let fieldOfView: Double = 60
    public static let emptyInTheOpen = 0.05
    public static let emptyBehindABody = 0.4

    /// One moment of the friend's walk, relative to you.
    public struct Key: Equatable, Sendable {
        public var at: TimeInterval
        public var meters: Double?
        public var bearing: Double
        public var body = false
        public var faceDown = false
        public var paused = false
        public init(_ at: TimeInterval, _ meters: Double?, _ bearing: Double,
                    body: Bool = false, faceDown: Bool = false, paused: Bool = false) {
            self.at = at; self.meters = meters; self.bearing = bearing
            self.body = body; self.faceDown = faceDown; self.paused = paused
        }
    }

    /// Readings at `rate` a second from `keys` (straight lines between them).
    public static func readings(_ keys: [Key], seed: UInt64) -> [FindReading] {
        guard let last = keys.last else { return [] }
        var rng = SplitMix(seed)
        var out: [FindReading] = []
        let n = Int((last.at * rate).rounded())
        for i in 0...n { out.append(reading(at(keys, Double(i) / rate), rng: &rng)) }
        return out
    }

    static func reading(_ k: Key, rng: inout SplitMix) -> FindReading {
        if k.paused { return .suspended }
        guard let m = k.meters else { return .nothing }
        if rng.unit() < (k.body ? emptyBehindABody : emptyInTheOpen) { return .nothing }
        let noise = k.body ? 2.0 : 1.0
        let d = max(0.05, m + rng.normal() * (0.08 + 0.01 * m) * noise)
        let seen = !k.faceDown && abs(k.bearing) <= fieldOfView
        let direction: SIMD3<Float>? = seen ? {
            let b = (k.bearing + rng.normal() * 4 * noise) * .pi / 180
            return SIMD3<Float>(Float(sin(b)), 0, Float(-cos(b)))
        }() : nil
        return .object(distance: Float(d), direction: direction)
    }

    /// The walk at time `t`: straight between keys, flags from the earlier one.
    static func at(_ keys: [Key], _ t: TimeInterval) -> Key {
        guard let i = keys.lastIndex(where: { $0.at <= t }) else { return keys[0] }
        let a = keys[i]
        guard i + 1 < keys.count, let am = a.meters, let bm = keys[i + 1].meters else { return a }
        let b = keys[i + 1]
        let f = (t - a.at) / max(b.at - a.at, 0.001)
        var k = a
        k.meters = am + (bm - am) * f
        k.bearing = a.bearing + (b.bearing - a.bearing) * f
        k.at = t
        return k
    }

    /// The cases the lead asked to see, each a walk ending within arm's reach.
    public static func track(_ name: String) -> [Key] {
        // Far off to your right; you turn toward her; she drifts; closing in.
        let walk = [Key(0, 28, 62), Key(4, 22, 25), Key(8, 16, 2), Key(12, 11, -10), Key(16, 7, 4),
                    Key(20, 3.5, -2), Key(24, 1.4, 1), Key(27, 0.35, 0), Key(29, 0.3, 0)]
        switch name {
        case "at20", "at10", "at5", "at2":
            // Standing still at one distance, for the stills of each band (noise as usual).
            let d = Double(name.dropFirst(2)) ?? 20
            return [Key(0, d, 0), Key(120, d, 0)]
        case "behind":
            // She is behind you: distance with no angle, and your body in the way.
            return [Key(0, 12, 20), Key(3, 11, 70), Key(5, 10, 120, body: true), Key(9, 10, 175, body: true),
                    Key(12, 9, 100), Key(15, 7, 30), Key(19, 3, 5), Key(22, 1.2, 0), Key(25, 0.35, 0), Key(27, 0.3, 0)]
        case "lost":
            // The line goes for six seconds, then comes back nearer.
            return [Key(0, 20, 10), Key(5, 14, 5), Key(5.1, nil, 0), Key(11, nil, 0), Key(11.1, 9, -8),
                    Key(16, 4, 0), Key(20, 1.2, 0), Key(23, 0.35, 0), Key(25, 0.3, 0)]
        case "pocket":
            // Her phone goes into a pocket (the session pauses), then out.
            return [Key(0, 18, 15), Key(5, 13, 5), Key(5.1, 13, 5, paused: true), Key(11, 11, 0, paused: true),
                    Key(11.1, 10, 0), Key(16, 5, 0), Key(20, 1.2, 0), Key(23, 0.35, 0), Key(25, 0.3, 0)]
        case "facedown":
            // Face down: distance holds, direction does not.
            return [Key(0, 18, 15), Key(4, 14, 5), Key(4.1, 14, 5, faceDown: true), Key(10, 9, 0, faceDown: true),
                    Key(10.1, 9, 0), Key(15, 4, 0), Key(19, 1.2, 0), Key(22, 0.35, 0), Key(24, 0.3, 0)]
        default:
            return walk
        }
    }
}

/// Real readings jitter: the bird follows a short median and a held heading,
/// and lands only when several readings in a row agree. The same for a real
/// session and the scripted one.
public struct FindSmoother: Equatable, Sendable {
    public static let window = 5
    /// Readings in a row at or under arm's reach before landing.
    public static let landingRun = 3
    /// How long a heading is held after direction drops out.
    public static let holdHeading: TimeInterval = 1.5

    private var distances: [Double] = []
    private var bearings: [Double] = []
    private var lastBearingAt: Date?
    private var heldBearing: Double?
    private var nearRun = 0

    public init() {}

    public struct Out: Equatable, Sendable {
        public let meters: Double?
        public let bearing: Double?
        /// Several readings in a row within arm's reach.
        public let landing: Bool
    }

    /// One reading: a distance (or nil) and a bearing in degrees (or nil).
    public mutating func add(meters: Double?, bearing: Double?, now: Date) -> Out {
        if let m = meters, m.isFinite {
            distances.append(m)
            if distances.count > Self.window { distances.removeFirst() }
            nearRun = m <= FindLine<Int>.landingMeters ? nearRun + 1 : 0
        }
        if let b = bearing, b.isFinite {
            bearings.append(b)
            if bearings.count > Self.window { bearings.removeFirst() }
            heldBearing = Self.circularMean(bearings)
            lastBearingAt = now
        } else if let at = lastBearingAt, now.timeIntervalSince(at) > Self.holdHeading {
            heldBearing = nil
            bearings.removeAll()
        }
        let median = distances.isEmpty ? nil : distances.sorted()[distances.count / 2]
        return Out(meters: median, bearing: heldBearing, landing: nearRun >= Self.landingRun)
    }

    /// Lost: start again.
    public mutating func reset() { self = FindSmoother() }

    static func circularMean(_ degrees: [Double]) -> Double {
        let r = degrees.map { $0 * .pi / 180 }
        return atan2(r.map(sin).reduce(0, +), r.map(cos).reduce(0, +)) * 180 / .pi
    }
}

/// A small seeded generator, so a film and a test see the same noise.
struct SplitMix: Sendable {
    private var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    /// Standard normal (Box-Muller).
    mutating func normal() -> Double {
        let u = max(unit(), 1e-12), v = unit()
        return sqrt(-2 * log(u)) * cos(2 * .pi * v)
    }
}
