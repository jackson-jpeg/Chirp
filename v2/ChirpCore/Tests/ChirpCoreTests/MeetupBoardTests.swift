import Foundation
import Testing
@testable import ChirpCore

@Suite struct MeetupBoardTests {
    let ch = ChannelID(UUID())
    let id = UUID()

    private func spot(_ place: String = "Bottom of the blue gondola", at: Date = t0.addingTimeInterval(25 * 60),
                      id: UUID? = nil) -> Meetup {
        .spot(id: id ?? self.id, place: place, latitude: nil, longitude: nil, at: at)
    }

    @Test func aSpotCountsItsSetterAsOnTheirWay() {
        var b = MeetupBoard()
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        let s = b.current(now: t0)
        #expect(s?.place == "Bottom of the blue gondola" && s?.setBy == peer(1) && s?.channel == ch)
        #expect(b.answer(of: peer(1)) == .onMyWay)
        #expect(b.answer(of: peer(2)) == nil)
    }

    @Test func theLatestAnswerFromEachPersonCounts() {
        var b = MeetupBoard()
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        b.apply(.reply(id: id, answer: .onMyWay), from: peer(2), channel: ch, now: t0)
        b.apply(.reply(id: id, answer: .runningLate), from: peer(3), channel: ch, now: t0)
        b.apply(.reply(id: id, answer: .cantMakeIt), from: peer(2), channel: ch, now: t0)   // changed their mind
        #expect(b.answer(of: peer(2)) == .cantMakeIt && b.answer(of: peer(3)) == .runningLate)
    }

    @Test func answersToAnotherSpotAndTheSettersOwnAreDropped() {
        var b = MeetupBoard()
        b.apply(.reply(id: id, answer: .onMyWay), from: peer(2), channel: ch, now: t0)   // before the spot
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        b.apply(.reply(id: UUID(), answer: .onMyWay), from: peer(2), channel: ch, now: t0)
        b.apply(.reply(id: id, answer: .cantMakeIt), from: peer(1), channel: ch, now: t0)
        #expect(b.answer(of: peer(2)) == nil)
        #expect(b.answer(of: peer(1)) == .onMyWay)
    }

    @Test func onlyTheSetterCanChangeASpotAndAnswersStayThroughAnEdit() {
        var b = MeetupBoard()
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        b.apply(.reply(id: id, answer: .onMyWay), from: peer(2), channel: ch, now: t0)
        b.apply(spot("Somewhere else"), from: peer(2), channel: ch, now: t0)   // same id, not theirs
        #expect(b.current(now: t0)?.place == "Bottom of the blue gondola")
        let later = t0.addingTimeInterval(60 * 60)
        b.apply(spot("Lodge deck", at: later), from: peer(1), channel: ch, now: t0)
        #expect(b.current(now: t0)?.place == "Lodge deck" && b.current(now: t0)?.at == later)
        #expect(b.answer(of: peer(2)) == .onMyWay)
    }

    @Test func aNewSpotReplacesTheOldAndClearsEveryAnswer() {
        var b = MeetupBoard()
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        b.apply(.reply(id: id, answer: .onMyWay), from: peer(2), channel: ch, now: t0)
        b.apply(spot("Big tent", id: UUID()), from: peer(3), channel: ch, now: t0)
        #expect(b.current(now: t0)?.setBy == peer(3) && b.current(now: t0)?.place == "Big tent")
        #expect(b.answer(of: peer(2)) == nil && b.answer(of: peer(3)) == .onMyWay)
    }

    @Test func aMeetupIsOverTwoHoursAfterItsTime() {
        var b = MeetupBoard()
        b.apply(spot(at: t0), from: peer(1), channel: ch, now: t0)
        #expect(b.current(now: t0.addingTimeInterval(MeetupBoard.lingers)) != nil)
        #expect(b.current(now: t0.addingTimeInterval(MeetupBoard.lingers + 1)) == nil)
    }

    @Test func iSetOneThenChangeItAndTheIdStays() throws {
        var b = MeetupBoard()
        let firstMade = b.set(me: peer(9), place: "  Lodge\ndeck ", at: t0, on: ch, now: t0)
        let first = try #require(firstMade)
        guard case .spot(let id1, let place, _, _, _) = first else { Issue.record("not a spot"); return }
        #expect(place == "Lodge deck")
        let secondMade = b.set(me: peer(9), place: "Lift 4", at: t0, on: ch, now: t0)
        let second = try #require(secondMade)
        guard case .spot(let id2, _, _, _, _) = second else { Issue.record("not a spot"); return }
        #expect(id1 == id2 && b.current(now: t0)?.place == "Lift 4")
        #expect(b.set(me: peer(9), place: " \n ", at: t0, on: ch, now: t0) == nil)
    }

    @Test func settingOverSomeoneElsesSpotMakesANewOne() throws {
        var b = MeetupBoard()
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        let mineMade = b.set(me: peer(9), place: "Lift 4", at: t0, on: ch, now: t0)
        let mine = try #require(mineMade)
        guard case .spot(let newID, _, _, _, _) = mine else { Issue.record("not a spot"); return }
        #expect(newID != id && b.current(now: t0)?.setBy == peer(9))
    }

    @Test func myAnswerGoesToTheCurrentSpotAndTheSetterHasNone() {
        var b = MeetupBoard()
        #expect(b.answer(me: peer(9), .onMyWay, now: t0) == nil)
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        #expect(b.answer(me: peer(9), .runningLate, now: t0) == .reply(id: id, answer: .runningLate))
        #expect(b.answer(of: peer(9)) == .runningLate)
        #expect(b.answer(me: peer(1), .cantMakeIt, now: t0) == nil)
    }

    @Test func blockingDropsTheirAnswerAndTheirSpot() {
        var b = MeetupBoard()
        b.apply(spot(), from: peer(1), channel: ch, now: t0)
        b.apply(.reply(id: id, answer: .onMyWay), from: peer(2), channel: ch, now: t0)
        b.forget(peer(2))
        #expect(b.answer(of: peer(2)) == nil && b.current(now: t0) != nil)
        b.forget(peer(1))
        #expect(b.current(now: t0) == nil)
    }

    @Test func aLongPlaceIsCutToWholeCharactersThatFitTheWire() {
        let long = String(repeating: "é", count: 100)   // 200 bytes
        let cut = MeetupBoard.clean(long)
        #expect(cut.utf8.count <= Meetup.maxPlaceBytes && cut.allSatisfy { $0 == "é" })
        let m = Meetup.spot(id: id, place: cut, latitude: nil, longitude: nil, at: t0)
        #expect(Meetup.decode(m.encode()) == m)
    }
}
