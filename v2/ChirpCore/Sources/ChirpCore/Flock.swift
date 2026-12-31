import Foundation

/// The flock: everybody in your group who is in reach, as birds on one branch.
///
/// It shows only what this phone knows, and never a distance:
/// - on the branch: this phone hears theirs (straight, or through a friend's);
/// - size: how strong their Bluetooth signal is here, in four steps. A body or a
///   bag in between weakens it too, so it is called signal, never meters. With no
///   reading the bird is a middle size and nothing is claimed;
/// - asleep: their phone said it is locked. Turned away: they left the app;
/// - flown: not heard any more.
public struct Flock: Equatable, Sendable {
    /// You and seven others fit on the branch.
    public static let seats = 8

    /// How strong their signal is, weakest first.
    public enum Signal: Int, Comparable, Sendable, CaseIterable {
        case faint, fair, good, strong
        public static func < (a: Signal, b: Signal) -> Bool { a.rawValue < b.rawValue }
    }

    public enum Mood: Equatable, Sendable {
        case awake
        /// Their phone is locked.
        case asleep
        /// They left the app; the phone is not known to be locked.
        case elsewhere
    }

    public struct Member: Equatable, Sendable, Identifiable {
        public let id: PeerID
        public var name: String
        public var bird: Bird
        /// 1...7; seat 0 is yours. Kept while they are here, and given back when
        /// they return, so nobody shuffles along the branch.
        public var seat: Int
        /// Nil: no Bluetooth reading, or heard only through a friend's phone.
        public var signal: Signal?
        public var relayed: Bool
        public var mood: Mood
        public var landedAt: Date
        /// They were here before, and came back.
        public var returned: Bool

        /// The bird's size against the biggest one on the branch.
        public var size: Double { Flock.size(signal: signal, relayed: relayed) }
    }

    /// Someone who just went out of reach, kept while their bird flies off.
    public struct Departure: Equatable, Sendable, Identifiable {
        public var member: Member
        public var at: Date
        public var id: PeerID { member.id }
    }

    public enum Change: Equatable, Sendable {
        case landed(Member)
        case left(Member)
        case fellAsleep(Member)
        case woke(Member)
    }

    public private(set) var members: [Member] = []
    public private(set) var departures: [Departure] = []
    /// In the group and in reach, but the branch is full.
    public private(set) var waiting = 0
    private var lastSeat: [PeerID: Int] = [:]
    private var signals: [PeerID: SignalMeter] = [:]

    public init() {}

    public static func size(signal: Signal?, relayed: Bool) -> Double {
        if relayed { return 0.50 }
        switch signal {
        case .strong: return 1
        case .good: return 0.82
        case .fair: return 0.66
        case .faint: return 0.50
        case nil: return 0.72
        }
    }

    /// Longest a bird takes to land or to fly off.
    public static let landing: TimeInterval = 1.5
    public static let leaving: TimeInterval = 2.0
    /// A phone that is asleep says nothing; while Bluetooth still reads it, it is
    /// here. Once it read them and then stopped for this long, it is not.
    public static let asleepUnread: TimeInterval = 20

    /// A Bluetooth reading of `peer`, in dBm.
    public mutating func read(_ peer: PeerID, dBm: Int, now: Date) {
        signals[peer, default: SignalMeter()].add(dBm, now: now)
    }

    /// Takes the people heard now (already without anyone blocked, and only the
    /// group's) and says what changed. `people` sets who is here; seats, sizes
    /// and moods follow.
    @discardableResult
    public mutating func update(_ people: [Roster.Person], now: Date) -> [Change] {
        var changes: [Change] = []
        departures.removeAll { now.timeIntervalSince($0.at) >= Self.leaving }
        let here = people.filter { p in
            guard p.awaySince != nil, let last = signals[p.id]?.lastRead else { return true }
            return now.timeIntervalSince(last) < Self.asleepUnread
        }
        let ids = Set(here.map(\.id))
        for m in members where !ids.contains(m.id) {
            departures.append(Departure(member: m, at: now))
            changes.append(.left(m))
            signals[m.id] = nil
        }
        members.removeAll { !ids.contains($0.id) }

        waiting = 0
        for p in here {
            let mood: Mood = p.awaySince == nil ? .awake : p.locked ? .asleep : .elsewhere
            let relayed = p.hops > 0
            let signal = relayed ? nil : signals[p.id]?.level(now: now)
            if let i = members.firstIndex(where: { $0.id == p.id }) {
                let was = members[i].mood
                members[i].name = p.name
                members[i].bird = p.bird
                members[i].mood = mood
                members[i].relayed = relayed
                // Readings stop a few seconds before we stop hearing them: keep the last
                // one, or a bird drifting off would swell just before it goes.
                members[i].signal = relayed ? nil : signal ?? members[i].signal
                if was != .asleep, mood == .asleep { changes.append(.fellAsleep(members[i])) }
                if was == .asleep, mood == .awake { changes.append(.woke(members[i])) }
            } else if let seat = freeSeat(for: p.id) {
                let m = Member(id: p.id, name: p.name, bird: p.bird, seat: seat, signal: signal, relayed: relayed,
                               mood: mood, landedAt: now, returned: lastSeat[p.id] != nil)
                lastSeat[p.id] = seat
                departures.removeAll { $0.id == p.id }
                members.append(m)
                changes.append(.landed(m))
            } else {
                waiting += 1
            }
        }
        members.sort { $0.seat < $1.seat }
        return changes
    }

    /// Everybody goes at once, with no goodbyes (another birdhouse, the demo's end).
    public mutating func clear() { self = Flock() }

    private func freeSeat(for peer: PeerID) -> Int? {
        let taken = Set(members.map(\.seat))
        if let was = lastSeat[peer], !taken.contains(was) { return was }
        return (1..<Self.seats).first { !taken.contains($0) }
    }

    // MARK: Words

    /// What VoiceOver says for one bird; at the largest text it is on screen too.
    public static func words(_ m: Member, singing: Bool, through: String? = nil) -> String {
        if singing { return "\(m.name) is singing" }
        switch m.mood {
        case .asleep: return "\(m.name) is asleep. Their phone is locked"
        case .elsewhere: return "\(m.name) left the app and can't hear you"
        case .awake: break
        }
        if m.relayed { return "\(m.name), heard through \(through.map { "\($0)'s" } ?? "a friend's") phone" }
        switch m.signal {
        case .strong: return "\(m.name), strong signal"
        case .good: return "\(m.name), good signal"
        case .fair: return "\(m.name), fair signal"
        case .faint: return "\(m.name), faint signal"
        case nil: return "\(m.name), in reach"
        }
    }

    public static func words(_ c: Change) -> String {
        switch c {
        case .landed(let m): m.returned ? "\(m.name) is back on your branch" : "\(m.name) landed on your branch"
        case .left(let m): "\(m.name) flew out of reach"
        case .fellAsleep(let m): "\(m.name)'s bird fell asleep. Their phone is locked"
        case .woke(let m): "\(m.name)'s bird woke up"
        }
    }
}

/// Bluetooth readings of one phone, steadied: a running average, and a step up or
/// down only once it is clearly past the line, so a bird does not twitch.
public struct SignalMeter: Equatable, Sendable {
    /// At or over: strong, good, fair. Under the last: faint.
    static let lines: [(Flock.Signal, Double)] = [(.strong, -58), (.good, -70), (.fair, -82)]
    static let margin = 3.0
    /// A reading older than this says nothing about now.
    public static let fresh: TimeInterval = 12

    public private(set) var average: Double?
    public private(set) var lastRead: Date?
    private var step: Flock.Signal?

    public init() {}

    public mutating func add(_ dBm: Int, now: Date) {
        // CoreBluetooth gives 127 for "no reading"; real ones are negative.
        guard dBm < 0, dBm >= -127 else { return }
        if let last = lastRead, now.timeIntervalSince(last) > Self.fresh { average = nil; step = nil }
        average = average.map { $0 * 0.55 + Double(dBm) * 0.45 } ?? Double(dBm)
        lastRead = now
        step = Self.next(average!, from: step)
    }

    public func level(now: Date) -> Flock.Signal? {
        guard let lastRead, now.timeIntervalSince(lastRead) <= Self.fresh else { return nil }
        return step
    }

    static func plain(_ v: Double) -> Flock.Signal { lines.first { v >= $0.1 }?.0 ?? .faint }

    static func next(_ v: Double, from was: Flock.Signal?) -> Flock.Signal {
        guard let was else { return plain(v) }
        let up = plain(v - margin), down = plain(v + margin)
        if up > was { return up }
        if down < was { return down }
        return was
    }
}
