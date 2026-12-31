import Foundation

/// Pretend friends for pictures, films and tests of the flock. Each is a real
/// `Dispatch` with its own keys on the demo birdhouse: what they send are real
/// signed packets, handed to the app's own receive path, exactly as off the air.
/// Only their timing and their Bluetooth readings are written down here. The demo
/// channel never leaves the phone (`SendGate`).
public struct FlockCast: Sendable {
    public struct Friend: Sendable {
        public var name: String
        public var palette: UInt8
        public var chirp: UInt8
        /// When they come into reach, and any later stretches (they can leave and return).
        public var here: [ClosedRange<TimeInterval>]
        /// Their Bluetooth reading over time: (seconds, dBm), straight lines between.
        public var dBm: [(TimeInterval, Double)] = []
        public var locksAt: TimeInterval?
        public var leavesAppAt: TimeInterval?
        public var talks: [ClosedRange<TimeInterval>] = []
        /// Heard through the first friend's phone, not straight.
        public var relayed = false

        public init(_ name: String, palette: UInt8, chirp: UInt8 = 0, here: [ClosedRange<TimeInterval>],
                    dBm: [(TimeInterval, Double)] = [], locksAt: TimeInterval? = nil, leavesAppAt: TimeInterval? = nil,
                    talks: [ClosedRange<TimeInterval>] = [], relayed: Bool = false) {
            self.name = name; self.palette = palette; self.chirp = chirp; self.here = here; self.dBm = dBm
            self.locksAt = locksAt; self.leavesAppAt = leavesAppAt; self.talks = talks; self.relayed = relayed
        }
    }

    public struct Beat: Sendable {
        public var packets: [(Packet, link: PeerID)] = []
        public var readings: [(PeerID, Int)] = []
    }

    public let friends: [Friend]
    private var phones: [Dispatch]
    private let started: Date
    private var lastPresence: [Int: Date] = [:]
    private var said: Set<String> = []

    public init(_ friends: [Friend], now: Date) {
        self.friends = friends
        started = now
        phones = friends.map { f in
            var d = Dispatch(identity: LocalIdentity(signingKey: .init(), agreementKey: .init()), name: f.name,
                             bird: Bird(palette: f.palette, chirp: f.chirp) ?? .default)
            d.join(DemoBirdhouse.channel)
            return d
        }
    }

    public var ids: [PeerID] { phones.map(\.me) }

    /// Everything the friends in reach say in this moment.
    public mutating func tick(now: Date) -> Beat {
        let t = now.timeIntervalSince(started)
        var out = Beat()
        for i in friends.indices {
            let f = friends[i]
            guard f.here.contains(where: { $0.contains(t) }) else { lastPresence[i] = nil; continue }
            let link = f.relayed ? phones[0].me : phones[i].me
            func add(_ p: Packet?) {
                guard let p else { return }
                out.packets.append((f.relayed ? (p.relayed() ?? p) : p, link))
            }
            let away = [f.locksAt, f.leavesAppAt].compactMap { $0 }.min()
            if let away, t >= away {
                if said.insert("away\(i)").inserted {
                    add(try? phones[i].away(now: now))
                    if f.locksAt != nil { add(try? phones[i].away(locked: true, now: now.addingTimeInterval(0.01))) }
                }
            } else if lastPresence[i].map({ now.timeIntervalSince($0) >= DemoBirdhouse.presenceInterval }) ?? true {
                lastPresence[i] = now
                add(try? phones[i].presence(now: now))
                add(try? phones[i].make(.member, on: DemoBirdhouse.channel.id, body: Data(), now: now))
            }
            for (n, turn) in f.talks.enumerated() where t >= turn.lowerBound {
                // Said again every 2 s: with no voice frames the line would let go after 3.
                if t < turn.upperBound, said.insert("claim\(i).\(n).\(Int((t - turn.lowerBound) / 2))").inserted {
                    add(try? phones[i].floor(.request(sender: phones[i].me, name: f.name, claimedAt: now), on: DemoBirdhouse.channel.id, now: now))
                } else if t >= turn.upperBound, said.contains("claim\(i).\(n).0"), said.insert("free\(i).\(n)").inserted {
                    add(try? phones[i].floor(.release(sender: phones[i].me), on: DemoBirdhouse.channel.id, now: now))
                }
            }
            if !f.relayed, let v = Self.value(f.dBm, at: t) { out.readings.append((phones[i].me, Int(v))) }
        }
        return out
    }

    static func value(_ line: [(TimeInterval, Double)], at t: TimeInterval) -> Double? {
        guard let first = line.first, let last = line.last else { return nil }
        if t <= first.0 { return first.1 }
        if t >= last.0 { return last.1 }
        for (a, b) in zip(line, line.dropFirst()) where t >= a.0 && t <= b.0 {
            return a.1 + (b.1 - a.1) * (t - a.0) / max(0.001, b.0 - a.0)
        }
        return last.1
    }

    // MARK: The casts

    /// The lead's seven friends, for the full branch.
    private static let all: [(String, UInt8, UInt8)] = [("Maya", 2, 0), ("Jon", 4, 1), ("Priya", 5, 2), ("Sam", 3, 0),
                                                        ("Noor", 1, 1), ("Theo", 6, 2), ("Ana", 0, 0)]

    public static func named(_ name: String) -> [Friend]? {
        let long: ClosedRange<TimeInterval> = 0...36_000
        switch name {
        case "land":   // one friend comes into reach
            return [Friend("Maya", palette: 2, here: [5...36_000], dBm: [(5, -52)])]
        case "eight":  // the full branch, every mood and size
            let dBm: [Double] = [-50, -64, -90, -76, -62, -80, -66]
            return all.enumerated().map { i, f in
                Friend(f.0, palette: f.1, chirp: f.2, here: [long], dBm: [(0, dBm[i])],
                       locksAt: i == 3 ? 4 : nil, leavesAppAt: i == 5 ? 4 : nil,
                       talks: i == 0 ? [8...36_000] : [], relayed: i == 2)
            }
        case "drift":  // Jon walks off, his bird shrinks, he is gone, he comes back
            return [Friend("Maya", palette: 2, here: [long], dBm: [(0, -52)]),
                    Friend("Jon", palette: 4, chirp: 1, here: [0...20, 44...36_000], dBm: [(0, -54), (6, -54), (18, -92), (44, -88), (56, -56)])]
        case "sleep":
            return [Friend("Maya", palette: 2, here: [long], dBm: [(0, -52)]),
                    Friend("Jon", palette: 4, chirp: 1, here: [long], dBm: [(0, -62)], locksAt: 8)]
        default: return nil
        }
    }
}
