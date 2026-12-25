import Foundation
import Testing
@testable import ChirpCore

/// The phone in Demo Mode: its own Dispatch on the demo birdhouse, fed by `DemoBirdhouse`.
private final class DemoRun {
    var me = Dispatch(identity: newIdentity(), name: "You")
    var demo = DemoBirdhouse(now: t0)
    var events: [Dispatch.Event] = []
    init() { me.join(DemoBirdhouse.channel) }

    /// Plays the demo second by second up to `seconds`, feeding everything both ways.
    func play(to seconds: Int) {
        for s in 0...seconds {
            let now = at(Double(s))
            for p in demo.tick(now: now) { take(p, now: now) }
            if let presence = try? me.presence(now: now) { _ = demo.receive(presence, now: now) }
            if let member = try? me.make(.member, on: DemoBirdhouse.channel.id, body: Data(), now: now) { _ = demo.receive(member, now: now) }
        }
    }
    func take(_ p: Packet, now: Date) {
        let out = me.receive(p, from: p.origin, now: now)
        events += out.events
        for b in out.broadcast { _ = demo.receive(b, now: now) }
    }
    func send(_ words: String, at s: Double) {
        let now = at(s)
        guard let t = try? me.text(words, on: DemoBirdhouse.channel.id, now: now) else { return }
        for back in demo.receive(t, now: now) { take(back, now: now) }
    }
}

@Suite struct DemoTests {
    @Test func theDemoBirdhouseIsNeverOnTheAir() {
        #expect(SendGate.isDemo(DemoBirdhouse.channel.id) && DemoBirdhouse.channel.isLocked)
        let run = DemoRun()
        run.play(to: 0)
        let p = try? run.me.text("hi", on: DemoBirdhouse.channel.id, now: t0)
        #expect(p.map { SendGate.allowsSend($0, sandboxed: false) } == false)
    }

    @Test func thePretendFriendsArriveThroughTheRealReceivePath() {
        let run = DemoRun()
        run.play(to: 3)
        let names = run.events.compactMap { e -> String? in if case .presence(let p) = e { return p.name }; return nil }
        #expect(Set(names) == ["Maya", "Jon", "Priya"])
        #expect(run.me.friends == Set(run.demo.ids))   // the locked demo birdhouse makes them friends
    }

    @Test func aLoopPlaysTalkTextsMeetupAndRollCallOnce() {
        let run = DemoRun()
        run.play(to: Int(DemoBirdhouse.cycle) - 1)
        var talks = 0, releases = 0, texts: [String] = [], meetups = 0, rollCalls = 0
        for e in run.events {
            switch e {
            case .floor(.request, _): talks += 1
            case .floor(.release, _): releases += 1
            case .text(let t): texts.append(t.text)
            case .meetup: meetups += 1
            case .rollCall: rollCalls += 1
            default: break
            }
        }
        // Roll call: Jon asks and Maya answers at once (two packets).
        #expect(talks == 1)
        #expect(releases == 1)
        #expect(meetups == 1)
        #expect(rollCalls == 2)
        #expect(texts == ["We got a table by the fire. Lodge, second floor, come up when you're done.",
                          "Lift 4 in 10?", "Grabbing the boards first, 15 min"])
    }

    @Test func laterLoopsReplayOnlyMayaTalking() {
        let run = DemoRun()
        run.play(to: Int(DemoBirdhouse.cycle * 3) - 1)
        var talks = 0, releases = 0, texts = 0, meetups = 0, rollCalls = 0
        for e in run.events {
            switch e {
            case .floor(.request, _): talks += 1
            case .floor(.release, _): releases += 1
            case .text: texts += 1
            case .meetup: meetups += 1
            case .rollCall: rollCalls += 1
            default: break
            }
        }
        // Three loops: Maya talks in each, but Chat gets the script's texts,
        // meet-up and roll call once (no duplicates for a reviewer who stays).
        #expect(talks == 3 && releases == 3)
        #expect(texts == 3 && meetups == 1 && rollCalls == 2)
    }

    @Test func myTextIsHeardByAllThree() {
        let run = DemoRun()
        run.play(to: 3)
        run.send("On my way, save me a seat", at: 4)
        let mine = run.me.ledger.texts.last
        #expect(mine?.outgoing == true && mine?.deliveredTo.count == 3)
    }

    @Test func jonAsksForARollCallAndMayaAnswers() {
        let run = DemoRun()
        run.play(to: 51)
        var asks: [UUID] = [], answers: [UUID] = []
        for e in run.events {
            if case .rollCall(.ask(let id, _), _, _) = e { asks.append(id) }
            if case .rollCall(.answer(let id, true), _, _) = e { answers.append(id) }
        }
        #expect(asks.count == 1)
        #expect(answers == asks)
    }

    @Test func thePretendFriendsAnswerMyRollCallButPriya() {
        let run = DemoRun()
        run.play(to: 5)
        let id = UUID()
        guard let ask = try? run.me.make(.rollCall, on: DemoBirdhouse.channel.id,
                                         body: RollCall.ask(id: id, at: at(6)).encode(), now: at(6)) else {
            Issue.record("could not make the roll call"); return
        }
        let back = run.demo.receive(ask, now: at(6))
        for p in back { run.take(p, now: at(6)) }
        let answered = run.events.compactMap { e -> PeerID? in
            if case .rollCall(.answer(id, true), let from, _) = e { return from }
            return nil
        }
        #expect(Set(answered) == Set([run.demo.ids[0], run.demo.ids[1]]))
    }

    /// Find 2.1 in the demo: a real whisper ask, a real answer after a moment.
    /// Maya says yes, Priya says not now; a stop withdraws the ask.
    @Test func thePretendFriendsAnswerAFind() throws {
        let run = DemoRun()
        run.play(to: 5)
        let maya = run.demo.ids[0], priya = run.demo.ids[2]
        for friend in [maya, priya] {
            let ask = try run.me.toFriend(.find, Find.Message.offer(token: Data([7])).encode(), peer: friend, now: at(6))
            #expect(run.demo.receive(ask, now: at(6)).isEmpty)
        }
        for p in run.demo.tick(now: at(7)) { run.take(p, now: at(7)) }
        #expect(finds(run).isEmpty)
        for p in run.demo.tick(now: at(8)) { run.take(p, now: at(8)) }
        let got = finds(run)
        #expect(got.contains { $0 == (.accept, maya) })
        #expect(got.contains { $0 == (.decline(busy: false), priya) })

        let jon = run.demo.ids[1]
        let ask = try run.me.toFriend(.find, Find.Message.ask.encode(), peer: jon, now: at(9))
        _ = run.demo.receive(ask, now: at(9))
        let stop = try run.me.toFriend(.find, Find.Message.stop.encode(), peer: jon, now: at(10))
        _ = run.demo.receive(stop, now: at(10))
        let before = finds(run).count
        for p in run.demo.tick(now: at(12)) { run.take(p, now: at(12)) }
        #expect(finds(run).count == before)

        let maybeAsk = run.demo.askToFind(who: 1, me: run.me.me, now: at(13))
        let jonAsks = try #require(maybeAsk)
        run.take(jonAsks, now: at(13))
        #expect(finds(run).last.map { $0 == (.ask, jon) } == true)
    }

    private func finds(_ run: DemoRun) -> [(Find.Message, PeerID)] {
        run.events.compactMap { e in
            if case .find(let m, let from) = e { return (m, from) }
            return nil
        }
    }
}
