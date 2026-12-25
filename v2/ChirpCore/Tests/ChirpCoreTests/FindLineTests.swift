import Foundation
import Testing
@testable import ChirpCore

/// Find 2.1's promise: nobody is findable without knowing it.
@Suite struct FindLineTests {
    typealias Line = FindLine<String>
    let mine = Data([1, 1, 1])
    let theirs = Data([2, 2, 2])

    /// An ask never starts anything on the phone that gets it: a card, nothing more.
    @Test func anAskIsOnlyARequestUntilAccepted() {
        var l = Line()
        #expect(l.handle(.received(.offer(token: theirs), from: "maya", now: t0)) == [.showRequest("maya")])
        #expect(l.phase == .idle)
        #expect(l.requests.map(\.peer) == ["maya"])
        // Asked again (a 2.0 phone reopening Find): no second card, nothing runs.
        #expect(l.handle(.received(.offer(token: theirs), from: "maya", now: at(5))) == [])
        #expect(l.phase == .idle)
    }

    @Test func acceptingAnswersRangesAndIsOnForBoth() {
        var l = Line()
        _ = l.handle(.received(.offer(token: theirs), from: "maya", now: t0))
        #expect(l.handle(.accept("maya", myToken: mine, now: at(3))) ==
                [.send(.answer(token: mine), to: "maya"), .run(peerToken: theirs)])
        #expect(l.isOn)
        #expect(l.requests.isEmpty)

        var asker = Line()
        #expect(asker.handle(.ask("jon", myToken: mine, now: t0)) == [.send(.offer(token: mine), to: "jon")])
        #expect(!asker.isOn)
        #expect(asker.handle(.received(.answer(token: theirs), from: "jon", now: at(2))) == [.run(peerToken: theirs)])
        #expect(asker.isOn)
    }

    @Test func notNowDeclinesAndTheAskerIsTold() {
        var asked = Line()
        _ = asked.handle(.received(.ask, from: "maya", now: t0))
        #expect(asked.handle(.notNow("maya")) == [.send(.decline(busy: false), to: "maya")])
        #expect(asked.requests.isEmpty)
        #expect(asked.phase == .idle)

        var asker = Line()
        _ = asker.handle(.ask("jon", myToken: nil, now: t0))
        #expect(asker.handle(.received(.decline(busy: false), from: "jon", now: at(4))) == [.ended("jon", .declined)])
        #expect(asker.phase == .idle)
    }

    /// It stops by itself ten minutes after it went on, on both phones.
    @Test func itStopsByItselfAfterTenMinutes() {
        var l = Line()
        _ = l.handle(.ask("maya", myToken: mine, now: t0))
        _ = l.handle(.received(.answer(token: theirs), from: "maya", now: at(30)))
        #expect(l.remaining(now: at(30)) == 600)
        #expect(l.handle(.tick(at(629))) == [])
        #expect(l.remaining(now: at(629)) == 1)
        #expect(l.handle(.tick(at(630))) == [.send(.stop, to: "maya"), .invalidate, .ended("maya", .timeUp)])
        #expect(l.phase == .idle)
        #expect(l.remaining(now: at(630)) == nil)
    }

    @Test func eitherOneClosingStopsItForBoth() {
        var a = Line()
        _ = a.handle(.received(.offer(token: theirs), from: "maya", now: t0))
        _ = a.handle(.accept("maya", myToken: mine, now: t0))
        #expect(a.handle(.stop) == [.send(.stop, to: "maya"), .invalidate, .ended("maya", .youStopped)])

        var b = Line()
        _ = b.handle(.ask("jon", myToken: mine, now: t0))
        _ = b.handle(.received(.answer(token: theirs), from: "jon", now: t0))
        // 2.0 dropped back to "offered" here and kept asking; 2.1 stops.
        #expect(b.handle(.received(.stop, from: "jon", now: at(9))) == [.invalidate, .ended("jon", .theyStopped)])
        #expect(b.phase == .idle)
    }

    @Test func anUnansweredAskLapsesAndAWithdrawnAskLeavesNoCard() {
        var asker = Line()
        _ = asker.handle(.ask("maya", myToken: nil, now: t0))
        #expect(asker.handle(.tick(at(119))) == [])
        #expect(asker.handle(.tick(at(120))) == [.send(.stop, to: "maya"), .ended("maya", .lapsed)])

        var asked = Line()
        _ = asked.handle(.received(.ask, from: "maya", now: t0))
        _ = asked.handle(.received(.stop, from: "maya", now: at(5)))
        #expect(asked.requests.isEmpty)
        _ = asked.handle(.received(.ask, from: "jon", now: t0))
        _ = asked.handle(.tick(at(121)))
        #expect(asked.requests.isEmpty)
    }

    /// Within arm's reach both land: the first to measure it tells the other.
    @Test func withinArmsReachBothPhonesLand() {
        var a = Line(), b = Line()
        _ = a.handle(.ask("b", myToken: mine, now: t0))
        _ = b.handle(.received(.offer(token: mine), from: "a", now: t0))
        _ = b.handle(.accept("a", myToken: theirs, now: t0))
        _ = a.handle(.received(.answer(token: theirs), from: "b", now: t0))
        #expect(a.handle(.measured(meters: 0.8)) == [])
        #expect(a.handle(.measured(meters: 0.5)) == [.send(.landed, to: "b"), .land("b"), .invalidate, .ended("b", .found)])
        #expect(b.handle(.received(.landed, from: "a", now: at(1))) == [.land("a"), .invalidate, .ended("a", .found)])
        #expect(a.phase == .idle && b.phase == .idle)
        // Both measured it at once: the late landed is ignored, nothing lands twice.
        #expect(a.handle(.received(.landed, from: "b", now: at(1))) == [])
    }

    /// Three on one line: one find at a time; the third is told you are busy.
    @Test func aThirdFriendIsToldYouAreBusy() {
        var l = Line()
        _ = l.handle(.ask("maya", myToken: mine, now: t0))
        #expect(l.handle(.received(.offer(token: theirs), from: "jon", now: at(2))) == [.send(.decline(busy: true), to: "jon")])
        _ = l.handle(.received(.answer(token: theirs), from: "maya", now: at(3)))
        #expect(l.handle(.received(.ask, from: "priya", now: at(4))) == [.send(.decline(busy: true), to: "priya")])
        #expect(l.requests.isEmpty)
        #expect(l.handle(.ask("jon", myToken: mine, now: at(5))) == [])

        var jon = Line()
        _ = jon.handle(.ask("maya", myToken: nil, now: t0))
        #expect(jon.handle(.received(.decline(busy: true), from: "maya", now: at(2))) == [.ended("maya", .busy)])
    }

    @Test func askingEachOtherAtOnceIsOnForBoth() {
        var a = Line()
        _ = a.handle(.ask("b", myToken: mine, now: t0))
        #expect(a.handle(.received(.offer(token: theirs), from: "b", now: at(1))) == [.run(peerToken: theirs)])
        #expect(a.isOn)
        // Tapping Find on someone who already asked you is your yes.
        var c = Line()
        _ = c.handle(.received(.ask, from: "d", now: t0))
        #expect(c.handle(.ask("d", myToken: nil, now: at(1))) == [.send(.accept, to: "d")])
        #expect(c.isOn)
    }

    /// A phone that cannot range still asks, accepts and is on: near or far only.
    @Test func withoutRangingItIsStillOnButNeverRuns() {
        var a = Line()
        #expect(a.handle(.ask("b", myToken: nil, now: t0)) == [.send(.ask, to: "b")])
        #expect(a.handle(.received(.answer(token: theirs), from: "b", now: t0)) == [])
        #expect(a.isOn)
        var b = Line()
        _ = b.handle(.received(.ask, from: "a", now: t0))
        #expect(b.handle(.accept("a", myToken: mine, now: t0)) == [.send(.answer(token: mine), to: "a")])
        #expect(b.isOn)
        // Ranging refused mid-find: still on, only the session goes.
        var c = Line()
        _ = c.handle(.ask("d", myToken: mine, now: t0))
        _ = c.handle(.received(.answer(token: theirs), from: "d", now: t0))
        #expect(c.handle(.rangingFailed) == [.invalidate])
        #expect(c.isOn)
    }

    @Test func nothingFromAStrangerToTheFindChangesAFind() {
        var l = Line()
        _ = l.handle(.ask("maya", myToken: mine, now: t0))
        #expect(l.handle(.received(.answer(token: theirs), from: "jon", now: t0)) == [])
        #expect(l.handle(.received(.landed, from: "jon", now: t0)) == [])
        #expect(l.handle(.received(.stop, from: "jon", now: t0)) == [])
        #expect(!l.isOn)
        #expect(l.peer == "maya")
    }
}

@Suite struct FindBirdTests {
    @Test func theTierComesFromBothPhones() {
        #expect(FindBird.Tier.of(preciseDistance: true, direction: true, theyRange: true) == .points)
        #expect(FindBird.Tier.of(preciseDistance: true, direction: false, theyRange: true) == .warmer)
        #expect(FindBird.Tier.of(preciseDistance: true, direction: true, theyRange: false) == .nearFar)
        #expect(FindBird.Tier.of(preciseDistance: false, direction: false, theyRange: true) == .nearFar)
    }

    @Test func closerIsBiggerAndSingsFaster() {
        let far = FindBird.pose(meters: 40, bearing: 10)
        let near = FindBird.pose(meters: 3, bearing: -20)
        #expect(near.nearness > far.nearness)
        #expect(near.song! < far.song!)
        #expect(FindBird.nearness(meters: 0.4) == 1)
        #expect(FindBird.nearness(meters: 60) == 0)
        #expect(FindBird.nearness(meters: 500) == 0)
    }

    /// Behind you, or out of the phone's view: distance, but the bird does not
    /// pretend to know the way.
    @Test func noAngleMeansNoTurn() {
        #expect(FindBird.pose(meters: 8, bearing: nil).heading == nil)
        #expect(FindBird.pose(meters: 8, bearing: .nan).heading == nil)
        #expect(FindBird.pose(meters: 8, bearing: 30).heading == 30)
    }

    @Test func nearOrFarHasItsOwnWordsAndSong() {
        #expect(FindBird.pose(.inRange).closeness == .nearby)
        #expect(FindBird.pose(.inRange).song != nil)
        #expect(FindBird.pose(.throughOthers).nearness < FindBird.pose(.inRange).nearness)
        #expect(FindBird.pose(.outOfRange(lastSeen: nil)).song == nil)
        #expect(FindBird.pose(.inRange).meters == nil)
    }

    @Test func thePromiseIsOneSentenceWithNoNumbersAndNoEmDash() {
        let p = FindBird.promise
        #expect(p.filter { $0 == "." }.count == 1 && p.hasSuffix("."))
        #expect(p.rangeOfCharacter(from: .decimalDigits) == nil)
        #expect(!p.contains("\u{2014}"))
        for how: FindLine<PeerID>.Ending in [.found, .timeUp, .youStopped, .theyStopped, .declined, .busy, .lapsed] {
            if let words = FindBird.ending(how, name: "Maya") { #expect(!words.contains("\u{2014}")) }
        }
        #expect(FindBird.ending(.youStopped, name: "Maya") == nil)
    }

    @Test func noNumbersInTheWordsAndNoEmDash() {
        let all: [FindBird.Closeness] = [.farOff, .onTheWay, .close, .veryClose, .almostThere, .nearby, .throughFriends, .notHeard]
        for c in all {
            for s in [FindBird.words(c), FindBird.line(c, name: "Maya")] {
                #expect(!s.contains("\u{2014}"))
                #expect(s.rangeOfCharacter(from: .decimalDigits) == nil)
            }
        }
    }
}
