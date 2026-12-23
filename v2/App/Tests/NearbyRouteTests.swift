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

@Suite("Nearby's sky card seats people heard on the air")
struct NearbySeatTests {
    private func live(_ name: String, hops: Int = 0, closed: Bool = false) -> NearbyEntry {
        var p = Person(id: name, name: name, palette: .green, peer: PeerID(signingPublicKey: Data(name.utf8)))
        p.hops = hops
        p.appClosed = closed
        return NearbyEntry.live(for: p, via: nil)
    }

    @Test("Direct on the wire, relayed beyond, closed apps and extras off the card")
    func seats() {
        let seated = NearbyEntry.seated([live("Maya"), live("Priya", hops: 1), live("Jon", closed: true),
                                         live("Ana"), live("Bo"), live("Cy")])
        let x = Dictionary(uniqueKeysWithValues: seated.map { ($0.person.name, $0.sceneCenter?.x) })
        #expect(x["Maya"] == 96 && x["Ana"] == 146 && x["Bo"] == 196)
        #expect(x["Priya"] == 266)
        #expect(x["Jon"]! == nil)   // closed the app
        #expect(x["Cy"]! == nil)    // three direct seats only; the list has them
    }

    @Test("One or two friends spread along the wire")
    func spread() {
        #expect(NearbyEntry.seated([live("Maya")]).first?.sceneCenter?.x == 128)
        #expect(NearbyEntry.seated([live("Maya"), live("Jon")]).map { $0.sceneCenter?.x } == [108, 176])
    }

    @Test("The design's own seats stay as drawn")
    func fixtureUntouched() {
        let maya = NearbyEntry.demo(for: Birdhouse.maya)
        #expect(NearbyEntry.seated([maya]).first?.sceneCenter == maya.sceneCenter)
    }

    @Test("Long names are cut on the card")
    func shortNames() {
        #expect(NearbyScene.short("Maya") == "Maya")
        #expect(NearbyScene.short("Alexandra") == "Alexan…")
    }
}
