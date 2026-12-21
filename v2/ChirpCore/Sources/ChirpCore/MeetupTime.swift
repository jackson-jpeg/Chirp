import Foundation

/// Words for a meet-up's time, and the time a "3:30" pick means.
public enum MeetupTime {
    /// "in 25 min", "in 1 h 5 min", "now", "10 min ago" (rounded to the minute).
    public static func relative(_ at: Date, now: Date) -> String {
        let minutes = Int((at.timeIntervalSince(now) / 60).rounded())
        if minutes == 0 { return "now" }
        let n = abs(minutes)
        let words = n < 60 ? "\(n) min" : (n % 60 == 0 ? "\(n / 60) h" : "\(n / 60) h \(n % 60) min")
        return minutes > 0 ? "in \(words)" : "\(words) ago"
    }

    /// A time picked as hour and minute: today, or tomorrow when that time
    /// today is more than `grace` gone (a 1 AM pick at 11 PM is tomorrow's).
    public static func next(hour: Int, minute: Int, now: Date, calendar: Calendar = .current,
                            grace: TimeInterval = 15 * 60) -> Date {
        let today = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) ?? now
        if today < now.addingTimeInterval(-grace) {
            return calendar.date(byAdding: .day, value: 1, to: today) ?? today
        }
        return today
    }

    /// The composer's first suggestion: half an hour from now, on a 5-minute mark.
    public static func suggestion(now: Date, calendar: Calendar = .current) -> Date {
        let t = now.addingTimeInterval(30 * 60)
        // Seconds dropped first (`date(bySetting: .second ...)` would jump to the next minute).
        let floored = calendar.date(from: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: t)) ?? t
        let m = calendar.component(.minute, from: floored)
        let up = (5 - m % 5) % 5
        return calendar.date(byAdding: .minute, value: up, to: floored) ?? floored
    }
}
