import Foundation

/// Find 2.1: who is finding whom, as one reducer, for every friend on the line.
///
/// The promise, held here with a test each:
/// - Nobody is findable without knowing it. A find is asked for by a tap and
///   accepted by a tap, every time. An ask never starts anything on the phone
///   that gets it: it becomes a request card until Accept or Not now.
/// - Both phones see that it is on (`phase == .on`) for as long as it is.
/// - It stops by itself `limit` (10 minutes) after it went on, when either one
///   closes it, or when they land within arm's reach. An unanswered ask lapses
///   after `askLapse`.
/// - One find at a time. A friend who asks meanwhile is told you are busy.
///
/// Tokens are opaque bytes (the app archives `NIDiscoveryToken`). A phone that
/// cannot range asks and accepts without one (`.ask`, `.accept`): the find is
/// still on, near or far only. A 2.0 phone sends `.offer` when it opens Find
/// and `.stop` when it closes it, and answers an offer only by opening Find,
/// so it fits the same rules: its open is its ask, its open on your ask is its
/// accept.
public struct FindLine<Peer: Hashable & Sendable>: Equatable, Sendable {
    public static var limit: TimeInterval { 600 }
    public static var askLapse: TimeInterval { 120 }
    /// Arm's reach: at or under this, both phones land.
    public static var landingMeters: Double { 0.5 }

    public enum Phase: Equatable, Sendable {
        case idle
        /// You asked `peer`; waiting for Accept or Not now.
        case asking(Peer, since: Date, mine: Data?)
        /// On for you both, since `since`. Ranging runs when both tokens are known.
        case on(Peer, since: Date, mine: Data?, theirs: Data?)
    }

    public struct Request: Equatable, Sendable {
        public let peer: Peer
        public let since: Date
        public let theirs: Data?
    }

    public enum Ending: Equatable, Sendable {
        case found, timeUp, youStopped, theyStopped, declined, busy, lapsed
    }

    public enum Event: Equatable, Sendable {
        /// You tapped Find on `peer`. `myToken` is nil on a phone that cannot range.
        case ask(Peer, myToken: Data?, now: Date)
        /// You tapped Accept on `peer`'s request.
        case accept(Peer, myToken: Data?, now: Date)
        /// You tapped Not now on `peer`'s request.
        case notNow(Peer)
        /// You closed Find (or Stop on the banner).
        case stop
        case received(Find.Message, from: Peer, now: Date)
        /// The clock: lapses asks and ends a find at the limit.
        case tick(Date)
        /// Your own ranging measured `meters` to the friend you are finding.
        case measured(meters: Double)
        /// iOS refused or ended ranging: the find stays on, near or far only.
        case rangingFailed
    }

    public enum Effect: Equatable, Sendable {
        case send(Find.Message, to: Peer)
        case run(peerToken: Data)
        case invalidate
        /// A new request card (a haptic, and a notification if locked).
        case showRequest(Peer)
        case land(Peer)
        case ended(Peer, Ending)
    }

    public private(set) var phase: Phase = .idle
    /// Asks waiting for your answer, oldest first.
    public private(set) var requests: [Request] = []

    public init() {}

    public var peer: Peer? {
        switch phase {
        case .idle: nil
        case .asking(let p, _, _), .on(let p, _, _, _): p
        }
    }

    public var isOn: Bool {
        if case .on = phase { return true }
        return false
    }

    /// Seconds left before it stops by itself; nil unless on.
    public func remaining(now: Date) -> TimeInterval? {
        guard case .on(_, let since, _, _) = phase else { return nil }
        return max(0, Self.limit - now.timeIntervalSince(since))
    }

    public mutating func handle(_ event: Event) -> [Effect] {
        switch event {
        case .ask(let p, let mine, let now):
            guard case .idle = phase else { return [] }
            if let request = takeRequest(p) {
                // They asked first: your tap on them is your yes.
                return goOn(p, mine: mine, theirs: request.theirs, now: now, reply: true)
            }
            phase = .asking(p, since: now, mine: mine)
            return [.send(mine.map { .offer(token: $0) } ?? .ask, to: p)]

        case .accept(let p, let mine, let now):
            guard case .idle = phase, let request = takeRequest(p) else { return [] }
            return goOn(p, mine: mine, theirs: request.theirs, now: now, reply: true)

        case .notNow(let p):
            guard takeRequest(p) != nil else { return [] }
            return [.send(.decline(busy: false), to: p)]

        case .stop:
            switch phase {
            case .idle: return []
            case .asking(let p, _, _):
                phase = .idle
                return [.send(.stop, to: p), .ended(p, .youStopped)]
            case .on(let p, _, _, _):
                phase = .idle
                return [.send(.stop, to: p), .invalidate, .ended(p, .youStopped)]
            }

        case .received(let m, let from, let now):
            return received(m, from: from, now: now)

        case .tick(let now):
            requests.removeAll { now.timeIntervalSince($0.since) >= Self.askLapse }
            switch phase {
            case .asking(let p, let since, _) where now.timeIntervalSince(since) >= Self.askLapse:
                phase = .idle
                return [.send(.stop, to: p), .ended(p, .lapsed)]
            case .on(let p, let since, _, _) where now.timeIntervalSince(since) >= Self.limit:
                phase = .idle
                return [.send(.stop, to: p), .invalidate, .ended(p, .timeUp)]
            default:
                return []
            }

        case .measured(let meters):
            guard case .on(let p, _, _, _) = phase, meters.isFinite, meters <= Self.landingMeters else { return [] }
            phase = .idle
            return [.send(.landed, to: p), .land(p), .invalidate, .ended(p, .found)]

        case .rangingFailed:
            guard case .on(let p, let since, _, let theirs) = phase else { return [] }
            phase = .on(p, since: since, mine: nil, theirs: theirs)
            return [.invalidate]
        }
    }

    private mutating func received(_ m: Find.Message, from p: Peer, now: Date) -> [Effect] {
        switch m {
        case .offer, .ask:
            let theirs = m.token
            switch phase {
            case .idle:
                if let i = requests.firstIndex(where: { $0.peer == p }) {
                    // Asked again (2.0 reopened Find): keep the newest token, no second card.
                    requests[i] = Request(peer: p, since: requests[i].since, theirs: theirs ?? requests[i].theirs)
                    return []
                }
                requests.append(Request(peer: p, since: now, theirs: theirs))
                return [.showRequest(p)]
            case .asking(p, _, let mine):
                // You both asked: each ask is the other's yes.
                return goOn(p, mine: mine, theirs: theirs, now: now, reply: false)
            case .on(p, let since, let mine, let old):
                // They reopened (a new session, a new token): rerun on it.
                phase = .on(p, since: since, mine: mine, theirs: theirs ?? old)
                if mine != nil, let theirs, theirs != old { return [.run(peerToken: theirs)] }
                return []
            case .asking, .on:
                return [.send(.decline(busy: true), to: p)]
            }

        case .answer, .accept:
            guard case .asking(p, _, let mine) = phase else { return [] }
            let theirs = m.token
            return goOn(p, mine: mine, theirs: theirs, now: now, reply: false)

        case .decline(let busy):
            guard case .asking(p, _, _) = phase else { return [] }
            phase = .idle
            return [.ended(p, busy ? .busy : .declined)]

        case .stop:
            requests.removeAll { $0.peer == p }
            switch phase {
            case .asking(p, _, _):
                phase = .idle
                return [.ended(p, .theyStopped)]
            case .on(p, _, _, _):
                phase = .idle
                return [.invalidate, .ended(p, .theyStopped)]
            default:
                return []
            }

        case .landed:
            guard case .on(p, _, _, _) = phase else { return [] }
            phase = .idle
            return [.land(p), .invalidate, .ended(p, .found)]
        }
    }

    /// On for both. `reply`: you are the one saying yes, so your token (or a
    /// plain accept) goes back.
    private mutating func goOn(_ p: Peer, mine: Data?, theirs: Data?, now: Date, reply: Bool) -> [Effect] {
        phase = .on(p, since: now, mine: mine, theirs: theirs)
        var effects: [Effect] = []
        if reply { effects.append(.send(mine.map { .answer(token: $0) } ?? .accept, to: p)) }
        if mine != nil, let theirs { effects.append(.run(peerToken: theirs)) }
        return effects
    }

    private mutating func takeRequest(_ p: Peer) -> Request? {
        guard let i = requests.firstIndex(where: { $0.peer == p }) else { return nil }
        return requests.remove(at: i)
    }
}

extension Find.Message {
    /// The discovery token an offer or answer carries.
    public var token: Data? {
        switch self {
        case .offer(let t), .answer(let t): t
        default: nil
        }
    }
}
