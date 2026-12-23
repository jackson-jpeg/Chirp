import Foundation
import Testing
import CryptoKit
import ChirpCore
@testable import Chirp

/// "App closed": when a friend's phone says it left the app (ChirpCore `Away`),
/// the birdhouse stops counting them as hearing you, keeps them listed with the
/// reason, and takes them back with their next presence.
@Suite("A friend who closes the app")
@MainActor
struct AppClosedTests {
    private func identity() -> LocalIdentity {
        LocalIdentity(signingKey: .init(), agreementKey: .init())
    }

    @Test("Marked at once, listed with the reason, back on their next presence")
    func awayThenBack() throws {
        let t = Date()
        var maya = Dispatch(identity: identity(), name: "Maya")
        var jon = Dispatch(identity: identity(), name: "Jon")
        let birdhouse = Birdhouse(birdhouseName: "Ski trip", you: Person(id: "you", name: "Sam", palette: .coral, isYou: true),
                                  others: [], talkerID: nil)
        func deliver(_ p: Packet, at s: TimeInterval) {
            for e in jon.receive(p, from: maya.me, now: t.addingTimeInterval(s)).events { birdhouse.apply(e) }
        }

        deliver(try maya.presence(now: t), at: 0)
        #expect(birdhouse.hearing.map(\.name) == ["Maya"])
        #expect(birdhouse.appClosed.isEmpty)

        deliver(try maya.away(now: t.addingTimeInterval(5)), at: 5)
        #expect(birdhouse.hearing.isEmpty)
        #expect(birdhouse.appClosed.map(\.name) == ["Maya"])
        #expect(birdhouse.others.count == 1)   // still listed
        #expect(NearbyEntry.demo(for: birdhouse.others[0]).statusText == "App closed · can't hear you talk")

        deliver(try maya.presence(now: t.addingTimeInterval(30)), at: 30)
        #expect(birdhouse.hearing.map(\.name) == ["Maya"])
        #expect(birdhouse.appClosed.isEmpty)
    }

    @Test("Talk's line says who closed the app")
    func talkWords() {
        let jon = Person(id: "jon", name: "Jon", palette: .green, appClosed: true)
        let priya = Person(id: "priya", name: "Priya", palette: .lilac, appClosed: true)
        #expect(TalkView.closedWords([]) == nil)
        #expect(TalkView.closedWords([jon]) == "Jon closed the app")
        #expect(TalkView.closedWords([jon, priya]) == "2 closed the app")
    }

    @Test("A rename or an app-closed change is a change Observation sees")
    func equality() {
        let a = Person(id: "jon", name: "Jon", palette: .green)
        var b = a
        b.appClosed = true
        #expect(a != b)
    }
}
