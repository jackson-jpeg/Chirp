import ActivityKit
import ChirpCore
import Foundation

/// Starts, updates and ends the Lock Screen and Dynamic Island card.
///
/// - What it shows follows ChirpCore's `LiveCardPlan`: your birdhouse while
///   the radio is on, or the demo birdhouse in Demo Mode; nothing for Nearby
///   alone. `follow` is called on each heartbeat and whenever the birdhouse
///   changes, so leaving ends the card and switching starts a fresh one with
///   the new name (until 2026-12-10 it never ended and kept the old name).
/// - Updated from Dispatch events through ChirpCore's `LiveCard` (who talked
///   last, their words), only for the birdhouse it follows, and spaced by
///   `LiveCardPacer`; a refused push is retried once the interval has passed.
/// - Goes stale after `staleAfter` without news, so an old card greys out
///   instead of claiming someone is talking.
/// - A card left over from a previous run (the app was closed from the app
///   switcher) is ended at launch.
@MainActor
final class LiveCardController {
    static let staleAfter: TimeInterval = 15 * 60

    private var activity: Activity<ChirpActivity>?
    private var card: LiveCard?
    private var pacer = LiveCardPacer()
    private var retry: Task<Void, Never>?

    /// The birdhouse the card is following.
    private(set) var following: ChannelID?

    var isRunning: Bool { activity != nil }

    init() {
        // Nothing of this run owns these: end them.
        for leftover in Activity<ChirpActivity>.activities {
            let h = Handle(activity: leftover)
            Task.detached { await h.activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Puts the card in step with `plan`: up, down, or onto another birdhouse.
    func follow(_ plan: LiveCardPlan, onLine: Int) {
        switch plan {
        case .none:
            end()
        case .show(let id, let name):
            if following == id, activity != nil {
                setOnLine(onLine)
                return
            }
            end()
            start(birdhouse: name, onLine: onLine)
            if activity != nil { following = id }
        }
    }

    private func start(birdhouse: String, onLine: Int) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let first = LiveCard(birdhouse: birdhouse, onLine: onLine)
        do {
            activity = try Activity.request(attributes: ChirpActivity(birdhouseID: birdhouse),
                                            content: content(first), pushType: nil)
            card = first
            _ = pacer.shouldPush(first, now: .now)
        } catch {
            activity = nil   // turned off in Settings, or too many running: no card, nothing else changes
        }
    }

    func setOnLine(_ n: Int) {
        guard var c = card, c.onLine != n else { return }
        c.onLine = n
        card = c
        push()
    }

    func apply(_ event: Dispatch.Event, person: (PeerID) -> (name: String, palette: UInt8)?) {
        guard let following, LiveCard.channel(of: event) == following else { return }
        guard let c = card, let next = c.applying(event, person: person) else { return }
        card = next
        push()
    }

    func end() {
        retry?.cancel()
        retry = nil
        following = nil
        guard let a = activity else { return }
        activity = nil
        card = nil
        pacer = LiveCardPacer()
        let h = Handle(activity: a)
        Task.detached { await h.activity.end(nil, dismissalPolicy: .immediate) }
    }

    private func content(_ c: LiveCard) -> ActivityContent<LiveCard> {
        ActivityContent(state: c, staleDate: Date().addingTimeInterval(Self.staleAfter))
    }

    private func push() {
        guard let a = activity, let c = card else { return }
        if pacer.shouldPush(c, now: .now) {
            let next = content(c)
            let h = Handle(activity: a)
            Task.detached { await h.activity.update(next) }
        } else if retry == nil {
            retry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(LiveCardPacer.interval))
                guard !Task.isCancelled else { return }
                self?.retry = nil
                self?.push()
            }
        }
    }
}

/// ActivityKit's `Activity` is not marked Sendable in the iOS 26 SDK, while
/// its `update` and `end` are nonisolated async; it is documented as safe to
/// use from any thread, so it crosses to a detached task in this box.
private struct Handle: @unchecked Sendable {
    let activity: Activity<ChirpActivity>
}
