import Foundation
import Testing
import ChirpCore
@testable import Chirp

/// The lead's three changes after the first-five walk (2026-12-24): the birdhouse arrives
/// named, and talking to nobody says so.
@Suite("The first five minutes")
struct FirstFiveTests {
    @Test("The suggested birdhouse name is a real name, so Next works at once")
    func suggestedName() {
        let n = NameBirdhouseView.suggestedName
        #expect(!BirdhouseInvite.cleanName(n).isEmpty)
        #expect(BirdhouseInvite.cleanName(n) == n)
        #expect(n.count <= BirdhouseInvite.maxNameLength)
        #expect(!n.contains("\u{2014}"))
    }

    @Test("Letting go with nobody there: one warm line")
    func spokeToNobody() {
        let words = TalkView.afterTalkingAlone(spokeToNobody: true, hearing: 0, inDemo: false)
        #expect(words == "Nobody heard that one yet. Invite a friend and say it again.")
        #expect(!(words ?? "").contains("\u{2014}"))
    }

    @Test("Silent before any hold, once someone hears, and in the demo")
    func quietOtherwise() {
        #expect(TalkView.afterTalkingAlone(spokeToNobody: false, hearing: 0, inDemo: false) == nil)
        #expect(TalkView.afterTalkingAlone(spokeToNobody: true, hearing: 1, inDemo: false) == nil)
        #expect(TalkView.afterTalkingAlone(spokeToNobody: true, hearing: 0, inDemo: true) == nil)
    }
}
