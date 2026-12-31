import Foundation

/// Seven days added up from their timelines, so the week always agrees with the day view.
public struct WeekSummary: Equatable {
    public struct Day: Equatable, Identifiable {
        public var id: Date { date }
        public let date: Date
        public let focus: TimeInterval
        public let sessions: Int
    }
    public struct Pull: Equatable, Identifiable {
        public var id: String { app }
        public let app: String
        public let count: Int
    }
    public struct App: Equatable, Identifiable {
        public var id: String { name }
        public let name: String
        public let seconds: TimeInterval
    }

    /// Older sessions only counted blocked attempts, without the app.
    public static let unnamed = "Not recorded"

    public let interval: DateInterval
    public let days: [Day]
    /// Blocked things opened during sessions, most frequent first.
    public let pulls: [Pull]
    /// Apps outside the study list, between sessions, longest first.
    public let apps: [App]
    /// Focus the week before. For the current week, only up to the same moment. Nil without sessions to compare with.
    public let previousFocus: TimeInterval?

    public var focus: TimeInterval { days.reduce(0) { $0 + $1.focus } }
    public var sessions: Int { days.reduce(0) { $0 + $1.sessions } }
    public var best: Day? { days.filter { $0.focus > 0 }.max { $0.focus < $1.focus } }

    public init(containing date: Date, records: [Record], activity: ActivityLog, now: Date, calendar: Calendar = .current) {
        let week = calendar.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86400)
        interval = week
        let spans = ActivityLog(spans: activity.spans.filter { $0.end > week.start && $0.start < week.end.addingTimeInterval(86400) })
        let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: week.start) }
        let timelines = dates.map { DayTimeline(day: $0, records: records, session: nil, activity: spans, now: now, calendar: calendar) }
        days = zip(dates, timelines).map { Day(date: $0, focus: $1.seconds(.focus), sessions: $1.blocks.filter(\.isSession).count) }

        var counts: [String: Int] = [:]
        for r in records where r.start >= week.start && r.start < week.end {
            for s in r.slips ?? [] { counts[s.app, default: 0] += 1 }
            let missing = r.blockedAttempts - (r.slips?.count ?? 0)
            if missing > 0 { counts[Self.unnamed, default: 0] += missing }
        }
        pulls = counts.map { Pull(app: $0.key, count: $0.value) }.sorted { $0.count == $1.count ? $0.app < $1.app : $0.count > $1.count }

        var times: [String: TimeInterval] = [:]
        for p in timelines.flatMap(\.parts) where p.kind == .other { times[p.name, default: 0] += p.seconds }
        apps = times.map { App(name: $0.key, seconds: $0.value) }.sorted { $0.seconds == $1.seconds ? $0.name < $1.name : $0.seconds > $1.seconds }

        let start = calendar.date(byAdding: .weekOfYear, value: -1, to: week.start) ?? week.start
        let cutoff = week.contains(now) ? calendar.date(byAdding: .weekOfYear, value: -1, to: now) ?? week.start : week.start
        let before = records.filter { $0.start >= start && $0.start < week.start }
        previousFocus = before.isEmpty ? nil : before.reduce(0) {
            $0 + min($1.focusedMinutes * 60, max(0, cutoff.timeIntervalSince($1.start)))
        }
    }
}
