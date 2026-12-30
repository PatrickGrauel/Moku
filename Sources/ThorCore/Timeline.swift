import Foundation

/// A blocked app opened during a session.
public struct Slip: Codable, Equatable {
    public var date: Date
    public var app: String
    public init(date: Date, app: String) { self.date = date; self.app = app }
}

/// A stretch of time one app was in front, between sessions. App names only.
public struct ActivitySpan: Codable, Equatable {
    public var app: String
    public var isStudyApp: Bool
    public var start: Date
    public var end: Date
    public init(app: String, isStudyApp: Bool, start: Date, end: Date) {
        self.app = app; self.isStudyApp = isStudyApp; self.start = start; self.end = end
    }
}

public struct ActivityLog: Codable, Equatable {
    public private(set) var spans: [ActivitySpan]
    public init(spans: [ActivitySpan] = []) { self.spans = spans }

    static let keepDays = 30.0

    /// Called every few seconds. A pause in samples (sleep, no input) leaves a gap, which shows as idle.
    public mutating func sample(app: String, isStudyApp: Bool, at now: Date) {
        if let last = spans.last, now >= last.end, now.timeIntervalSince(last.end) <= 20 {
            spans[spans.count - 1].end = now
            if last.app == app { return }
        }
        spans.append(ActivitySpan(app: app, isStudyApp: isStudyApp, start: now, end: now))
        spans.removeAll { now.timeIntervalSince($0.end) > Self.keepDays * 86400 }
    }
}

/// One day, from the first session on: sessions, and what filled the time between them.
public struct DayTimeline: Equatable {
    public enum Kind: String, CaseIterable { case focus, study, other, idle }

    public struct Part: Equatable {
        public var kind: Kind
        public var name: String
        public var start: Date
        public var end: Date
        public var seconds: TimeInterval { end.timeIntervalSince(start) }
    }

    /// A session, or the whole gap between two sessions.
    public struct Block: Equatable, Identifiable {
        public var id: Date { start }
        public var isSession: Bool
        public var title: String
        public var start: Date
        public var end: Date
        public var outcome: Outcome?
        public var slips: [Slip]
        public var parts: [Part]
        public var seconds: TimeInterval { end.timeIntervalSince(start) }

        /// Time per app, longest first.
        public var totals: [(name: String, kind: Kind, seconds: TimeInterval)] {
            Dictionary(grouping: parts) { $0.name }
                .map { ($0.key, $0.value[0].kind, $0.value.reduce(0) { $0 + $1.seconds }) }
                .sorted { $0.2 == $1.2 ? $0.0 < $1.0 : $0.2 > $1.2 }
        }
    }

    public private(set) var blocks: [Block] = []

    /// After this long without a session, the study day counts as over and your evening isn't tracked.
    public static let dayEndsAfter: TimeInterval = 90 * 60
    static let smallestGap: TimeInterval = 60

    public var isEmpty: Bool { blocks.isEmpty }
    public var start: Date? { blocks.first?.start }
    public var end: Date? { blocks.last?.end }
    public var parts: [Part] { blocks.flatMap(\.parts) }
    public func seconds(_ kind: Kind) -> TimeInterval { parts.filter { $0.kind == kind }.reduce(0) { $0 + $1.seconds } }

    public init(day: Date, records: [Record], session: Session?, activity: ActivityLog, now: Date, calendar: Calendar = .current) {
        var sessions = records.filter { calendar.isDate($0.start, inSameDayAs: day) }.map {
            Self.session($0.target, $0.start, $0.start.addingTimeInterval($0.focusedMinutes * 60), $0.outcome, $0.slips ?? [])
        }
        if let s = session, calendar.isDate(s.start, inSameDayAs: day) {
            sessions.append(Self.session(s.target, s.start, max(s.start, min(now, s.deadline)), nil, s.slips ?? []))
        }
        sessions.sort { $0.start < $1.start }
        for s in sessions {
            if let previous = blocks.last { addGap(previous.end, s.start, activity) }
            blocks.append(s)
        }
        if let last = blocks.last, calendar.isDate(day, inSameDayAs: now), session.map({ $0.isOver(at: now) }) ?? true,
           now.timeIntervalSince(last.end) <= Self.dayEndsAfter {
            addGap(last.end, now, activity)
        }
    }

    private static func session(_ title: String, _ start: Date, _ end: Date, _ outcome: Outcome?, _ slips: [Slip]) -> Block {
        Block(isSession: true, title: title, start: start, end: end, outcome: outcome, slips: slips,
              parts: [Part(kind: .focus, name: title, start: start, end: end)])
    }

    private mutating func addGap(_ from: Date, _ to: Date, _ activity: ActivityLog) {
        guard to.timeIntervalSince(from) >= Self.smallestGap else { return }
        var parts: [Part] = []
        func add(_ kind: Kind, _ name: String, _ a: Date, _ b: Date) {
            guard b > a else { return }
            if let last = parts.last, last.kind == kind, last.name == name { parts[parts.count - 1].end = b }
            else { parts.append(Part(kind: kind, name: name, start: a, end: b)) }
        }
        var cursor = from
        for span in activity.spans where span.end > from && span.start < to {
            let a = max(cursor, span.start), b = min(to, span.end)
            guard b > a else { continue }
            add(.idle, "Idle", cursor, a)
            add(span.isStudyApp ? .study : .other, span.app, a, b)
            cursor = b
        }
        add(.idle, "Idle", cursor, to)
        blocks.append(Block(isSession: false, title: "Between sessions", start: from, end: to, outcome: nil, slips: [], parts: parts))
    }
}
