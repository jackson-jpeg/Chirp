import Foundation

/// What a phone knows about the meet-up on its birdhouse: one spot (place and
/// time, set by one person) and everyone's answer.
///
/// - One meet-up at a time: a new spot from anyone replaces the old one and
///   clears every answer. Whoever set it counts as on their way.
/// - Only the person who set a spot can change it (same id, new place or time);
///   the same id from anyone else is ignored. Answers stay through an edit.
/// - The latest answer from each person counts. Answers to a spot this phone
///   does not hold are dropped.
/// - It is over `lingers` after its time: a meet-up from this morning is not
///   one to go to now.
/// - Blocking someone drops their answer, and their spot if they set it.
public struct MeetupBoard: Equatable, Sendable {
    public static let lingers: TimeInterval = 2 * 60 * 60

    public struct Spot: Equatable, Sendable {
        public let id: UUID
        public var place: String
        public var at: Date
        public let setBy: PeerID
        public let channel: ChannelID
    }

    public private(set) var spot: Spot?
    public private(set) var answers: [PeerID: MeetupAnswer] = [:]

    public init() {}

    /// The meet-up to show now, or nil when there is none or it is over.
    public func current(now: Date) -> Spot? {
        guard let spot, now <= spot.at.addingTimeInterval(Self.lingers) else { return nil }
        return spot
    }

    /// `peer`'s answer to the current spot (nil: no answer yet).
    public func answer(of peer: PeerID) -> MeetupAnswer? { spot == nil ? nil : answers[peer] }

    // MARK: In

    public mutating func apply(_ m: Meetup, from peer: PeerID, channel: ChannelID, now: Date) {
        switch m {
        case .spot(let id, let place, _, _, let at):
            let place = Self.clean(place)
            guard !place.isEmpty else { return }
            if let old = spot, old.id == id {
                guard old.setBy == peer else { return }
                spot?.place = place
                spot?.at = at
            } else {
                spot = Spot(id: id, place: place, at: at, setBy: peer, channel: channel)
                answers = [peer: .onMyWay]
            }
        case .reply(let id, let answer):
            guard let spot, spot.id == id, spot.setBy != peer else { return }
            answers[peer] = answer
        }
    }

    // MARK: Me

    /// I set a meet-up on `channel`, or change mine (same id) when the current
    /// one is mine. Returns what to send, or nil when `place` is empty.
    public mutating func set(me: PeerID, place: String, at: Date, on channel: ChannelID,
                             now: Date, id: UUID = UUID()) -> Meetup? {
        let place = Self.clean(place)
        guard !place.isEmpty else { return nil }
        let keep = current(now: now).flatMap { $0.setBy == me ? $0.id : nil }
        let m = Meetup.spot(id: keep ?? id, place: place, latitude: nil, longitude: nil, at: at)
        apply(m, from: me, channel: channel, now: now)
        return m
    }

    /// My answer to the current meet-up. Returns what to send, or nil when there
    /// is none or I set it (the setter is always on their way).
    public mutating func answer(me: PeerID, _ answer: MeetupAnswer, now: Date) -> Meetup? {
        guard let spot = current(now: now), spot.setBy != me else { return nil }
        let m = Meetup.reply(id: spot.id, answer: answer)
        apply(m, from: me, channel: spot.channel, now: now)
        return m
    }

    /// `peer` was blocked.
    public mutating func forget(_ peer: PeerID) {
        if spot?.setBy == peer {
            spot = nil
            answers = [:]
        } else {
            answers[peer] = nil
        }
    }

    /// Trimmed, one line, and short enough for the wire (whole characters).
    public static func clean(_ place: String) -> String {
        var s = place.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while s.utf8.count > Meetup.maxPlaceBytes { s.removeLast() }
        return s
    }
}
