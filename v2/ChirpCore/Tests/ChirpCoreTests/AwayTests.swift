import Foundation
import Testing
@testable import ChirpCore

/// "App closed": a friend who leaves the app says so once (`PacketKind.away`),
/// and the others stop counting them as hearing at once, until they are back.
@Suite struct AwayTests {
    @Test func anAwayMarksThePersonAndSaysSo() throws {
        let a = Phone("Maya"), b = Phone("Jon")
        a.meet(b)
        let away = try a.d.away(now: at(5))
        #expect(away.kind == .away && away.channel == .nearby)
        let got = b.receive(away, at: 5)
        guard case .presence(let p) = got.events.first else { Issue.record("no event"); return }
        #expect(p.id == a.id && p.awaySince == at(5))
        #expect(b.d.roster.person(a.id)?.awaySince == at(5))
    }

    @Test func theirNextPresenceBringsThemBack() throws {
        let a = Phone("Maya"), b = Phone("Jon")
        a.meet(b)
        _ = b.receive(try a.d.away(now: at(5)), at: 5)
        let back = b.receive(a.presence(at: 40), at: 40)
        guard case .presence(let p) = back.events.first else { Issue.record("no event on return"); return }
        #expect(p.awaySince == nil)
        #expect(b.d.roster.person(a.id)?.awaySince == nil)
    }

    @Test func aLatePresenceSentBeforeTheAwayDoesNotBringThemBack() throws {
        let a = Phone("Maya"), b = Phone("Jon")
        a.meet(b)
        let old = a.presence(at: 4)   // sent before the away, arrives after it
        _ = b.receive(try a.d.away(now: at(5)), at: 5)
        _ = b.receive(old, at: 6)
        #expect(b.d.roster.person(a.id)?.awaySince == at(5))
    }

    @Test func awayPeopleStayLongerThanSilentOnesThenGo() throws {
        let a = Phone("Maya"), c = Phone("Priya"), b = Phone("Jon")
        a.meet(b); c.meet(b)
        _ = b.receive(try a.d.away(now: at(1)), at: 1)
        // Priya just went quiet; Maya said she closed the app.
        #expect(b.d.prune(now: at(1 + Roster.staleAfter + 1)) == [c.id])
        #expect(b.d.roster.person(a.id) != nil)
        #expect(b.d.prune(now: at(1 + Roster.awayKept + 1)) == [a.id])
    }

    @Test func anOldOrForgedAwayIsRefused() throws {
        let a = Phone("Maya"), b = Phone("Jon"), m = Phone("Mallory")
        a.meet(b); m.meet(b)
        // Played again two minutes later.
        _ = b.receive(try a.d.away(now: at(0)), at: Away.maxAge + 1)
        #expect(b.d.roster.person(a.id)?.awaySince == nil)
        // Mallory's signed away, with Maya's name on the header.
        let mine = try m.d.away(now: at(2))
        let forged = Packet(kind: .away, origin: a.id, epoch: mine.epoch, sequence: mine.sequence,
                            channel: .nearby, payload: mine.payload)
        _ = b.receive(forged, at: 2)
        #expect(b.d.roster.person(a.id)?.awaySince == nil)
    }

    @Test func anAwayFromSomeoneUnknownChangesNothing() throws {
        let a = Phone("Maya"), b = Phone("Jon")
        _ = a.receive(b.presence())   // Jon never heard Maya's presence
        let got = b.receive(try a.d.away(now: at(1)), at: 1)
        #expect(got.events.isEmpty)
        #expect(b.d.roster.person(a.id) == nil)
    }

    @Test func awayRidesBluetoothAndAtMostOneRelay() {
        #expect(Bluetooth.carried.contains(.away))
        #expect(PacketKind.away.initialTTL == PacketKind.presence.initialTTL)
        #expect(Away.sentAt(Away.body(at: t0) + Data([7]), now: t0) == nil && Away.sentAt(Away.body(at: t0) + Data([0, 0]), now: t0) == nil)
    }
}
