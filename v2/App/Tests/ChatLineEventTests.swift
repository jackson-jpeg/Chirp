import Foundation
import Testing
import ChirpCore
@testable import Chirp

/// Chat's pills: who came onto the line and who went out of range.
@Suite("Chat's line events")
@MainActor
struct ChatLineEventTests {
    let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    let nine41 = Date(timeIntervalSince1970: 9 * 3600 + 41 * 60)

    @Test("Words, as the design writes them")
    func words() {
        let j = LineEvent(kind: .joined, personID: "p", name: "Priya", at: nine41)
        #expect(j.words(calendar: utc) == "Priya joined the line · 9:41")
        let o = LineEvent(kind: .outOfRange, personID: "j", name: "Jon", at: nine41.addingTimeInterval(21 * 60))
        #expect(o.words(calendar: utc) == "Jon went out of range · 10:02")
        let c = LineEvent(kind: .closedApp, personID: "m", name: "Maya", at: nine41)
        #expect(c.words(calendar: utc) == "Maya closed the app · 9:41")
    }

    func texts(_ said: [(String, Date)], channel: ChannelID) -> [StoredText] {
        var ledger = TextLedger()
        let me = PeerID(hex: String(repeating: "ab", count: 16))!
        for (words, at) in said {
            ledger.recordOutgoing(TextBody(sentAt: at, text: words), channel: channel, me: me, myName: "Me")
        }
        return ledger.texts
    }

    func birdhouse() -> Birdhouse {
        Birdhouse(birdhouseName: "Test", you: Person(id: "me", name: "Me", palette: .yellow), others: [], talkerID: nil)
    }

    @Test("Between the texts, by time; none before the first text")
    func interleaved() {
        let ch = ChannelID.nearby
        let b = birdhouse()
        let p = Person(id: "p", name: "Priya", palette: .lilac)
        b.note(.joined, p, at: nine41.addingTimeInterval(-60))   // before any text: left out
        b.note(.joined, p, at: nine41.addingTimeInterval(30))
        b.note(.outOfRange, p, at: nine41.addingTimeInterval(120))
        let texts = texts([("one", nine41), ("two", nine41.addingTimeInterval(60))], channel: ch)
        let items = ChatItem.from(texts, events: b.lineEvents, channel: ch, birdhouse: b)
        let kinds = items.map { item -> String in
            switch item {
            case .event(_, let t): return t.contains("joined") ? "joined" : "out"
            case .message(let m): if case .text(let t) = m.kind { return t }; return "?"
            }
        }
        #expect(kinds == ["one", "joined", "two", "out"])
    }

    @Test("No texts, no pills: Chat keeps its empty state")
    func emptyStaysEmpty() {
        let b = birdhouse()
        b.note(.joined, Person(id: "p", name: "Priya", palette: .lilac))
        #expect(ChatItem.from([], events: b.lineEvents, channel: .nearby, birdhouse: b).isEmpty)
    }

    @Test("Blocking someone takes their pills away; the list is capped")
    func blockAndCap() {
        let b = birdhouse()
        let p = Person(id: "p", name: "Priya", palette: .lilac)
        for _ in 0..<(Birdhouse.lineEventsKept + 5) { b.note(.joined, p) }
        #expect(b.lineEvents.count == Birdhouse.lineEventsKept)
        b.block("p")
        #expect(b.lineEvents.isEmpty)
        b.block("x")   // leave the stored list as it was for other tests
        UserDefaults.standard.removeObject(forKey: "blockedIDs")
    }
}
