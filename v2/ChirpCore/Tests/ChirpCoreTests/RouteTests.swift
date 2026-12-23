import Foundation
import Testing
@testable import ChirpCore

/// Nearby's "Direct" and "Through Jon's phone" come from how each person's
/// presence arrived, not from a fixture.
@Suite struct RouteTests {
    @Test func aDirectPresenceHasNoVia() {
        let a = Phone("Maya"), b = Phone("Jon")
        _ = b.receive(a.presence())
        #expect(b.d.roster.person(a.id)?.hops == 0)
        #expect(b.d.roster.person(a.id)?.via == nil)
    }

    @Test func aRelayedPresenceNamesThePhoneItCameThrough() throws {
        let priya = Phone("Priya"), jon = Phone("Jon"), you = Phone("Sam")
        let relay = try #require(jon.receive(priya.presence()).relay)
        let got = you.receive(relay, from: jon.id)
        let p = try #require(you.d.roster.person(priya.id))
        #expect(p.hops == 1 && p.via == jon.id)
        guard case .presence(let e) = got.events.first else { Issue.record("no event"); return }
        #expect(e.via == jon.id)
    }

    @Test func comingCloserIsAChangeTheScreensHear() throws {
        let priya = Phone("Priya"), jon = Phone("Jon"), you = Phone("Sam")
        _ = you.receive(try #require(jon.receive(priya.presence()).relay), from: jon.id)
        let direct = you.receive(priya.presence(at: 3), at: 3)
        guard case .presence(let e) = direct.events.first else { Issue.record("no event when direct"); return }
        #expect(e.hops == 0 && e.via == nil)
    }
}
