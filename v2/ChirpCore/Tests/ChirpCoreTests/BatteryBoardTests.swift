import Foundation
import Testing
@testable import ChirpCore

@Suite struct BatteryBoardTests {
    let half = BatteryLevel(fraction: 0.52, charging: false)

    @Test func aFriendsLevelShowsUntilItIsStale() {
        var b = BatteryBoard()
        b.apply(half, from: peer(1), now: t0)
        #expect(b.level(of: peer(1), now: t0.addingTimeInterval(BatteryBoard.stale))?.level.percent == 50)
        #expect(b.level(of: peer(1), now: t0.addingTimeInterval(BatteryBoard.stale + 1)) == nil)
        #expect(b.level(of: peer(2), now: t0) == nil)
    }

    @Test func lowMeansTwentyOrUnderAndNotCharging() {
        var b = BatteryBoard()
        b.apply(BatteryLevel(fraction: 0.18, charging: false), from: peer(1), now: t0)
        b.apply(BatteryLevel(fraction: 0.18, charging: true), from: peer(2), now: t0)
        b.apply(BatteryLevel(fraction: 0.3, charging: false), from: peer(3), now: t0)
        #expect(b.isLow(peer(1), now: t0) && !b.isLow(peer(2), now: t0) && !b.isLow(peer(3), now: t0))
        #expect(!b.isLow(peer(1), now: t0.addingTimeInterval(BatteryBoard.stale + 1)))
    }

    @Test func eachFriendGetsItOnceThenOnAChangeOrARefresh() {
        var b = BatteryBoard()
        let friends: Set = [peer(1), peer(2)]
        #expect(b.due(half, to: friends, now: t0) == [peer(1), peer(2)])
        #expect(b.due(half, to: friends, now: t0.addingTimeInterval(60)).isEmpty)
        // A new friend gets it at once; the others do not.
        #expect(b.due(half, to: friends.union([peer(3)]), now: t0.addingTimeInterval(61)) == [peer(3)])
        // A 10% step or plugging in goes to everyone.
        #expect(b.due(BatteryLevel(fraction: 0.4, charging: false), to: friends, now: t0.addingTimeInterval(120)).count == 2)
        #expect(b.due(BatteryLevel(fraction: 0.4, charging: true), to: friends, now: t0.addingTimeInterval(130)).count == 2)
        // Unchanged: again after the refresh.
        let later = t0.addingTimeInterval(130 + BatteryBoard.refresh)
        #expect(b.due(BatteryLevel(fraction: 0.4, charging: true), to: friends, now: later).count == 2)
    }

    @Test func anUnknownLevelSendsNothing() {
        var b = BatteryBoard()
        #expect(b.due(nil, to: [peer(1)], now: t0).isEmpty)
    }

    @Test func aFriendWhoLeftAndCameBackGetsItAgain() {
        var b = BatteryBoard()
        _ = b.due(half, to: [peer(1)], now: t0)
        _ = b.due(half, to: [], now: t0.addingTimeInterval(1))
        #expect(b.due(half, to: [peer(1)], now: t0.addingTimeInterval(2)) == [peer(1)])
    }

    @Test func blockingForgetsThem() {
        var b = BatteryBoard()
        b.apply(half, from: peer(1), now: t0)
        _ = b.due(half, to: [peer(1)], now: t0)
        b.forget(peer(1))
        #expect(b.level(of: peer(1), now: t0) == nil)
    }
}
