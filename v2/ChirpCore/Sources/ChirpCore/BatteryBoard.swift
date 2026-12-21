import Foundation

/// Friends' battery levels, and when to tell each friend yours.
///
/// Battery goes only to friends (people in a birdhouse with you), one at a
/// time on the whisper channel (`Dispatch.toFriend`), rounded to 10%
/// (`BatteryLevel`). Memory only.
///
/// - In: the newest level from each friend, shown until it is `stale` old.
/// - Out: a friend gets yours when they have not had it yet, when it changed
///   (a 10% step, or plugged in or out), or every `refresh` so theirs stays
///   fresh. Nothing is sent when the level is unknown (a simulator).
public struct BatteryBoard: Equatable, Sendable {
    public static let stale: TimeInterval = 30 * 60
    public static let refresh: TimeInterval = 10 * 60
    /// At or under this, a friend's phone is called low.
    public static let lowPercent: UInt8 = 20

    public struct Entry: Equatable, Sendable {
        public let level: BatteryLevel
        public let at: Date
    }

    public private(set) var friends: [PeerID: Entry] = [:]
    private var sent: [PeerID: Entry] = [:]

    public init() {}

    // MARK: In

    public mutating func apply(_ level: BatteryLevel, from peer: PeerID, now: Date) {
        friends[peer] = Entry(level: level, at: now)
    }

    /// `peer`'s level, unless it is too old to trust.
    public func level(of peer: PeerID, now: Date) -> Entry? {
        guard let e = friends[peer], now.timeIntervalSince(e.at) <= Self.stale else { return nil }
        return e
    }

    public func isLow(_ peer: PeerID, now: Date) -> Bool {
        guard let e = level(of: peer, now: now) else { return false }
        return !e.level.charging && e.level.percent <= Self.lowPercent
    }

    // MARK: Out

    /// The friends who should get `mine` now. Records them as sent.
    public mutating func due(_ mine: BatteryLevel?, to friends: Set<PeerID>, now: Date) -> [PeerID] {
        guard let mine else { return [] }
        var out: [PeerID] = []
        for peer in friends.sorted(by: { $0.hex < $1.hex }) {
            if let last = sent[peer], last.level == mine, now.timeIntervalSince(last.at) < Self.refresh { continue }
            sent[peer] = Entry(level: mine, at: now)
            out.append(peer)
        }
        // Someone no longer a friend gets it fresh if they come back.
        for peer in sent.keys where !friends.contains(peer) { sent[peer] = nil }
        return out
    }

    /// `peer` was blocked: forget theirs, and send them nothing more.
    public mutating func forget(_ peer: PeerID) {
        friends[peer] = nil
        sent[peer] = nil
    }
}
