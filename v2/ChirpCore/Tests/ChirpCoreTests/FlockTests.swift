import Foundation
import Testing
@testable import ChirpCore

private func person(_ n: UInt8, _ name: String, hops: UInt8 = 0, away: Date? = nil, locked: Bool = false) -> Roster.Person {
    var p = Roster.Person(id: peer(n), name: name, bird: .default, signingKey: Data(), agreementKey: Data(), lastSeen: t0, hops: hops)
    p.awaySince = away; p.locked = locked
    return p
}

@Suite struct FlockTests {
    @Test func aFriendInReachLandsOnceAndKeepsTheirSeat() {
        var f = Flock()
        let first = f.update([person(1, "Maya")], now: at(0))
        #expect(first.count == 1 && Flock.words(first[0]) == "Maya landed on your branch")
        #expect(f.members[0].seat == 1)
        let again = f.update([person(1, "Maya"), person(2, "Jon")], now: at(3))
        #expect(again.map(Flock.words) == ["Jon landed on your branch"])
        // Maya goes: Jon does not shuffle, and her seat is hers when she is back.
        let gone = f.update([person(2, "Jon")], now: at(6))
        #expect(gone.map(Flock.words) == ["Maya flew out of reach"])
        #expect(f.members.map(\.seat) == [2] && f.departures.map(\.member.name) == ["Maya"])
        let back = f.update([person(2, "Jon"), person(1, "Maya")], now: at(7))
        #expect(back.map(Flock.words) == ["Maya is back on your branch"])
        #expect(f.members.map(\.seat) == [1, 2] && f.departures.isEmpty)
    }

    @Test func departuresLastAsLongAsTheFlight() {
        var f = Flock()
        f.update([person(1, "Maya")], now: at(0)); f.update([], now: at(1))
        f.update([], now: at(1 + Flock.leaving - 0.1)); #expect(f.departures.count == 1)
        f.update([], now: at(1 + Flock.leaving)); #expect(f.departures.isEmpty)
    }

    @Test func sevenFriendsFitAndTheEighthWaits() {
        var f = Flock()
        let many = (1...9).map { person(UInt8($0), "P\($0)") }
        f.update(many, now: at(0))
        #expect(f.members.count == 7 && Set(f.members.map(\.seat)) == Set(1...7) && f.waiting == 2)
        f.update(Array(many.dropFirst()), now: at(1))
        #expect(f.members.count == 7 && f.waiting == 1)
    }

    @Test func aStrongerSignalIsABiggerBirdAndNoReadingClaimsNothing() {
        let sizes = Flock.Signal.allCases.map { Flock.size(signal: $0, relayed: false) }
        #expect(sizes == sizes.sorted() && Set(sizes).count == 4)
        var f = Flock()
        f.read(peer(1), dBm: -50, now: at(0)); f.read(peer(2), dBm: -90, now: at(0))
        f.update([person(1, "Maya"), person(2, "Jon"), person(3, "Priya"), person(4, "Sam", hops: 1)], now: at(0))
        #expect(f.members.map(\.signal) == [.strong, .faint, nil, nil])
        #expect(f.members[0].size > f.members[2].size && f.members[2].size > f.members[1].size)
        #expect(Flock.words(f.members[2], singing: false) == "Priya, in reach")
        #expect(Flock.words(f.members[3], singing: false, through: "Jon") == "Sam, heard through Jon's phone")
    }

    @Test func aFaintBirdStaysSmallUntilItGoes() {
        var f = Flock()
        f.read(peer(1), dBm: -92, now: at(0)); f.update([person(1, "Jon")], now: at(0))
        let size = f.members[0].size
        for t in 1...14 { f.update([person(1, "Jon")], now: at(Double(t))); #expect(f.members[0].size == size) }
        f.update([], now: at(15)); #expect(f.departures[0].member.size == size)
    }

    @Test func noWordsEverGiveADistance() {
        var f = Flock()
        f.read(peer(1), dBm: -60, now: at(0))
        f.update([person(1, "Maya"), person(2, "Jon", away: at(0), locked: true), person(3, "Sam", away: at(0))], now: at(0))
        for m in f.members {
            for s in [true, false] {
                let w = Flock.words(m, singing: s)
                #expect(w.rangeOfCharacter(from: .decimalDigits) == nil && !w.contains("meter") && !w.contains("feet") && !w.contains("\u{2014}"))
            }
        }
    }

    @Test func aSignalOnTheLineDoesNotTwitch() {
        var m = SignalMeter()
        m.add(-70, now: at(0))
        let start = m.level(now: at(0))
        for i in 1...40 { m.add(i.isMultiple(of: 2) ? -72 : -68, now: at(Double(i))); #expect(m.level(now: at(Double(i))) == start) }
        for i in 41...60 { m.add(-90, now: at(Double(i))) }
        #expect(m.level(now: at(60)) == .faint)
        #expect(m.level(now: at(60 + SignalMeter.fresh + 1)) == nil)
        m.add(127, now: at(100)); #expect(m.level(now: at(100)) == nil)
    }

    @Test func asleepMeansLockedAndOnlyThat() throws {
        let a = Phone("Maya"), b = Phone("Jon")
        a.meet(b)
        var f = Flock()
        func look(_ t: TimeInterval) -> [Flock.Change] { f.update(b.d.roster.visible(excluding: []), now: at(t)) }
        _ = look(1)
        _ = b.receive(try a.d.away(now: at(5)), at: 5); _ = look(5)
        #expect(f.members[0].mood == .elsewhere)
        let got = b.receive(try a.d.away(locked: true, now: at(6)), at: 6)
        #expect(got.events.count == 1)
        #expect(look(6).map(Flock.words) == ["Maya's bird fell asleep. Their phone is locked"] && f.members[0].mood == .asleep)
        _ = b.receive(try a.d.away(locked: false, now: at(20)), at: 20); _ = look(20)
        #expect(f.members[0].mood == .elsewhere)
        _ = b.receive(a.presence(at: 40), at: 40); _ = look(40)
        #expect(f.members[0].mood == .awake && b.d.roster.person(a.id)?.locked == false)
    }

    @Test func aSleepingPhoneStaysWhileBluetoothReadsItAndGoesWhenItStops() {
        var f = Flock()
        let asleep = person(1, "Maya", away: at(0), locked: true)
        for t in stride(from: 0.0, through: 300, by: 3) { f.read(peer(1), dBm: -60, now: at(t)); f.update([asleep], now: at(t)) }
        #expect(f.members.count == 1)
        f.update([asleep], now: at(300 + Flock.asleepUnread - 1)); #expect(f.members.count == 1)
        let c = f.update([asleep], now: at(300 + Flock.asleepUnread + 1)); #expect(c.map(Flock.words) == ["Maya flew out of reach"])
    }

    @Test func theFlightEndsOnTheBranchAndTheLeavingEndsOffIt() {
        let start = FlockFlight.landing(0), end = FlockFlight.landing(Flock.landing + 1)
        #expect(start.x > 3 && start.y < -1.5 && start.wing != nil)
        #expect(abs(end.x) < 0.001 && abs(end.y) < 0.001 && end.wing == nil && abs(end.tilt) < 0.001 && !end.tucked && abs(end.stretch - 1) < 0.01 && end.scale == 1)
        // Never under the branch on the way in, and no jump at the touch.
        for i in 0...100 { #expect(FlockFlight.landing(FlockFlight.touch * Double(i) / 100).y <= 0.0001) }
        #expect(abs(FlockFlight.landing(FlockFlight.touch - 0.001).y) < 0.02)
        // Braking all the way: every step down is shorter than the one before, and it still moves at the branch.
        let fall = (0...20).map { FlockFlight.landing(FlockFlight.touch * Double($0) / 20.001).y }
        let steps = zip(fall.dropFirst(), fall).map { $0 - $1 }
        for (now, before) in zip(steps.dropFirst(), steps) { #expect(now < before && now > 0) }
        #expect(FlockFlight.leaving(0.2).beakOpen && FlockFlight.leaving(0.2).x == 0)
        let off = FlockFlight.leaving(Flock.leaving)
        #expect(off.x < -4 && off.opacity < 0.01 && off.scale < 0.5)
    }

    @Test func theCastGoesThroughTheRealReceivePath() {
        let me = Phone("Jackson"); me.d.join(DemoBirdhouse.channel)
        var cast = FlockCast(FlockCast.named("drift")!, now: at(0)), flock = Flock(), log: [String] = []
        for i in 0...280 {
            let now = Double(i) / 4, beat = cast.tick(now: at(now))
            for (p, link) in beat.packets { _ = me.d.receive(p, from: link, now: at(now)) }
            for (p, v) in beat.readings { flock.read(p, dBm: v, now: at(now)) }
            _ = me.d.prune(now: at(now))
            log += flock.update(me.d.roster.visible(excluding: []), now: at(now)).map(Flock.words)
        }
        #expect(log.sorted() == ["Jon flew out of reach", "Jon is back on your branch", "Jon landed on your branch", "Maya landed on your branch"])
        #expect(me.d.members[DemoBirdhouse.channel.id]?.count == 2)
    }
}
