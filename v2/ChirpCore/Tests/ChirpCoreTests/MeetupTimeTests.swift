import Foundation
import Testing
@testable import ChirpCore

@Suite struct MeetupTimeTests {
    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    @Test func relativeWords() {
        #expect(MeetupTime.relative(t0.addingTimeInterval(25 * 60), now: t0) == "in 25 min")
        #expect(MeetupTime.relative(t0.addingTimeInterval(65 * 60), now: t0) == "in 1 h 5 min")
        #expect(MeetupTime.relative(t0.addingTimeInterval(120 * 60), now: t0) == "in 2 h")
        #expect(MeetupTime.relative(t0.addingTimeInterval(20), now: t0) == "now")
        #expect(MeetupTime.relative(t0.addingTimeInterval(-10 * 60), now: t0) == "10 min ago")
    }

    @Test func aPickedTimeIsTodayOrTomorrow() throws {
        let now = try #require(utc.date(from: DateComponents(year: 2027, month: 1, day: 5, hour: 23, minute: 0)))
        let later = MeetupTime.next(hour: 23, minute: 30, now: now, calendar: utc)
        #expect(utc.component(.day, from: later) == 5 && utc.component(.minute, from: later) == 30)
        let justGone = MeetupTime.next(hour: 22, minute: 50, now: now, calendar: utc)   // within grace
        #expect(utc.component(.day, from: justGone) == 5)
        let tomorrow = MeetupTime.next(hour: 1, minute: 0, now: now, calendar: utc)
        #expect(utc.component(.day, from: tomorrow) == 6 && utc.component(.hour, from: tomorrow) == 1)
    }

    @Test func theSuggestionIsHalfAnHourOnAFiveMinuteMark() throws {
        let now = try #require(utc.date(from: DateComponents(year: 2027, month: 1, day: 5, hour: 10, minute: 2, second: 40)))
        let s = MeetupTime.suggestion(now: now, calendar: utc)
        #expect(utc.component(.hour, from: s) == 10 && utc.component(.minute, from: s) == 35
                && utc.component(.second, from: s) == 0)
    }
}
