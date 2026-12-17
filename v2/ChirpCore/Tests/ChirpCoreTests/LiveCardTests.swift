import Foundation
import Testing
@testable import ChirpCore

/// `#expect` cannot call a mutating method on a local value.
private final class Pacer {
    var p = LiveCardPacer()
    func shouldPush(_ c: LiveCard, now: Date) -> Bool { p.shouldPush(c, now: now) }
}

@Suite struct LiveCardTests {
    private let maya = newIdentity().peerID
    private let stranger = newIdentity().peerID
    private func person(_ p: PeerID) -> (name: String, palette: UInt8)? { p == maya ? ("Maya", 2) : nil }
    private let start = LiveCard(birdhouse: "Ski trip", onLine: 3)

    @Test func beforeAnyoneSpeaksItShowsTheBirdhouse() {
        #expect(start.headline == "Ski trip" && start.count == "3 on the line")
        #expect(LiveCard(birdhouse: "Camp", onLine: 0).count == "Just you")
    }

    @Test func aFloorRequestShowsWhoIsTalkingAndAReleaseKeepsThemAsLast() throws {
        let talking = try #require(start.applying(.floor(.request(sender: maya, name: "Maya", claimedAt: t0), channel: .nearby), person: person))
        #expect(talking.headline == "Maya is talking" && talking.palette == 2 && talking.talking)
        let done = try #require(talking.applying(.floor(.release(sender: maya), channel: .nearby), person: person))
        #expect(done.headline == "Maya" && !done.talking)
        #expect(done.applying(.floor(.release(sender: maya), channel: .nearby), person: person) == nil)
    }

    @Test func aTextBecomesTheLineClippedAtAWord() throws {
        let long = String(repeating: "powder day ", count: 20)
        let t = StoredText(id: UUID(), channel: UUID(), sender: maya.hex, senderName: "Maya", sentAt: t0,
                           text: long, outgoing: false, deliveredTo: [])
        let card = try #require(start.applying(.text(t), person: person))
        let line = try #require(card.line)
        #expect(line.count <= LiveCard.maxLine && line.hasSuffix("\u{2026}") && line.hasPrefix("powder day"))
        #expect(!line.contains("\u{2014}"))
    }

    @Test func aFlaggedTextIsHiddenOnTheCardLikeInChat() throws {
        let t = StoredText(id: UUID(), channel: UUID(), sender: maya.hex, senderName: "Maya", sentAt: t0,
                           text: "what the fuck", outgoing: false, deliveredTo: [])
        let card = try #require(start.applying(.text(t), person: person))
        #expect(card.line == LiveCard.hiddenLine)
        let fine = StoredText(id: UUID(), channel: UUID(), sender: maya.hex, senderName: "Maya", sentAt: t0,
                              text: "Let's hit the slopes", outgoing: false, deliveredTo: [])
        #expect(try #require(start.applying(.text(fine), person: person)).line == "Let's hit the slopes")
    }

    @Test func aFlaggedHelpNoteKeepsTheHelpSignal() throws {
        let card = try #require(start.applying(.help(HelpCall(at: t0, note: "what the fuck"), from: maya, channel: .nearby), person: person))
        #expect(card.line == "Needs help: hidden note")
    }

    @Test func strangersAndMyOwnTextsNeverReachTheCard() {
        #expect(start.applying(.floor(.request(sender: stranger, name: "Mallory", claimedAt: t0), channel: .nearby), person: person) == nil)
        let mine = StoredText(id: UUID(), channel: UUID(), sender: maya.hex, senderName: "Maya", sentAt: t0,
                              text: "hi", outgoing: true, deliveredTo: [])
        #expect(start.applying(.text(mine), person: person) == nil)
        #expect(start.applying(.ping(from: maya), person: person) == nil)
    }

    @Test func helpShowsOnTheCard() throws {
        let card = try #require(start.applying(.help(HelpCall(at: t0, note: "ankle"), from: maya, channel: .nearby), person: person))
        #expect(card.line == "Needs help: ankle")
    }

    @Test func theCardRoundTripsAsActivityState() throws {
        let card = LiveCard(birdhouse: "Ski trip", onLine: 2, speaker: "Maya", palette: 2, line: "Lodge", talking: true)
        #expect(try JSONDecoder().decode(LiveCard.self, from: JSONEncoder().encode(card)) == card)
    }

    @Test func pushesAreSpacedButWhoIsTalkingGoesAtOnce() {
        let pacer = Pacer()
        let a = LiveCard(birdhouse: "Ski trip", onLine: 3, speaker: "Maya", line: "one")
        var b = a; b.line = "two"
        var c = b; c.talking = true
        #expect(pacer.shouldPush(a, now: t0))
        #expect(!pacer.shouldPush(a, now: at(10)))                 // unchanged
        #expect(pacer.shouldPush(b, now: at(10)))
        var d = b; d.line = "three"
        #expect(!pacer.shouldPush(d, now: at(11)))                 // too soon
        #expect(pacer.shouldPush(c, now: at(11)))                  // talking changed
        var e = c; e.onLine = 4
        #expect(pacer.shouldPush(e, now: at(11 + LiveCardPacer.interval)))
    }
}

@Suite struct LiveCardPlanTests {
    private let ski = Channel(id: .random(), name: "Ski trip", seed: Data(repeating: 1, count: Channel.seedLength))
    private let camp = Channel(id: .random(), name: "Camp", seed: Data(repeating: 2, count: Channel.seedLength))

    @Test func noBirdhouseOrNoRadioMeansNoCard() {
        #expect(LiveCardPlan.plan(demo: nil, birdhouse: nil, radioOn: true) == .none)
        #expect(LiveCardPlan.plan(demo: nil, birdhouse: ski, radioOn: false) == .none)
        #expect(LiveCardPlan.plan(demo: nil, birdhouse: .nearby, radioOn: true) == .none)
    }

    @Test func aBirdhouseWithTheRadioOnShowsItsName() {
        #expect(LiveCardPlan.plan(demo: nil, birdhouse: ski, radioOn: true) == .show(birdhouse: ski.id, name: "Ski trip"))
    }

    @Test func switchingBirdhousesChangesWhatTheCardFollows() {
        let a = LiveCardPlan.plan(demo: nil, birdhouse: ski, radioOn: true)
        let b = LiveCardPlan.plan(demo: nil, birdhouse: camp, radioOn: true)
        #expect(a != b)
    }

    @Test func demoModeShowsTheCardWithoutTheRadio() {
        #expect(LiveCardPlan.plan(demo: DemoBirdhouse.channel, birdhouse: ski, radioOn: false)
                == .show(birdhouse: DemoBirdhouse.channel.id, name: DemoBirdhouse.channel.name))
    }

    @Test func eventsCarryTheirChannel() {
        let maya = newIdentity().peerID
        let t = StoredText(id: UUID(), channel: ski.id.uuid, sender: maya.hex, senderName: "Maya", sentAt: t0,
                           text: "hi", outgoing: false, deliveredTo: [])
        #expect(LiveCard.channel(of: .text(t)) == ski.id)
        #expect(LiveCard.channel(of: .floor(.release(sender: maya), channel: .nearby)) == .nearby)
        #expect(LiveCard.channel(of: .help(HelpCall(at: t0, note: ""), from: maya, channel: camp.id)) == camp.id)
        #expect(LiveCard.channel(of: .ping(from: maya)) == nil)
    }
}
