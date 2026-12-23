import Foundation
import Testing
import CryptoKit
import ChirpCore
@testable import Chirp

/// Nearby says how each friend is really reached: "Direct", or through the
/// phone their presence came through. The fixture's "Direct · good" is only for
/// the design screens, never for someone heard on the air.
@Suite("Nearby shows the real route")
@MainActor
struct NearbyRouteTests {
    private func identity() -> LocalIdentity { LocalIdentity(signingKey: .init(), agreementKey: .init()) }

    @Test("Direct, then through Jon's phone, then direct again")
    func routes() throws {
        let t = Date()
        var priya = Dispatch(identity: identity(), name: "Priya")
        var jon = Dispatch(identity: identity(), name: "Jon")
        var you = Dispatch(identity: identity(), name: "Sam")
        let birdhouse = Birdhouse(birdhouseName: "Ski trip", you: Person(id: "you", name: "Sam", palette: .coral, isYou: true),
                                  others: [], talkerID: nil)
        func deliver(_ p: Packet, from link: PeerID, at s: TimeInterval) {
            for e in you.receive(p, from: link, now: t.addingTimeInterval(s)).events { birdhouse.apply(e) }
        }
        func status(_ name: String) -> String? {
            guard let p = birdhouse.others.first(where: { $0.name == name }) else { return nil }
            return NearbyEntry.live(for: p, via: p.via.flatMap { v in birdhouse.others.first { $0.peer == v } }).statusText
        }

        deliver(try jon.presence(now: t), from: jon.me, at: 0)
        #expect(status("Jon") == "Direct")

        let relayed = try #require(jon.receive(try priya.presence(now: t), from: priya.me, now: t).relay)
        deliver(relayed, from: jon.me, at: 0)
        #expect(status("Priya") == "Through Jon's phone")

        deliver(try priya.presence(now: t.addingTimeInterval(3)), from: priya.me, at: 3)
        #expect(status("Priya") == "Direct")
    }

    @Test("Through a phone that is nobody on your list")
    func unknownRelay() {
        var p = Person(id: "priya", name: "Priya", palette: .lilac)
        p.hops = 1
        #expect(NearbyEntry.live(for: p, via: nil).statusText == "Through another phone")
    }
}
