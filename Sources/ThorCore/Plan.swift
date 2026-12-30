import Foundation

public struct StudyTask: Codable, Equatable, Identifiable {
    public var id: UUID
    public var title: String
    public var minutes: Int
    public var doneAt: Date?
    public var focusedMinutes: Double

    public init(title: String, minutes: Int) {
        id = UUID()
        self.title = title
        self.minutes = min(180, max(5, minutes))
        focusedMinutes = 0
    }

    public var isDone: Bool { doneAt != nil }

    /// "Mock exam POF 75m" becomes a 75-minute task. Without a time, `defaultMinutes` is used.
    public static func parse(_ text: String, defaultMinutes: Int) -> StudyTask? {
        var title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var minutes = defaultMinutes
        if let r = title.range(of: #"\s+\d{1,3}\s*(m|min|mins|minutes)$"#, options: [.regularExpression, .caseInsensitive]) {
            minutes = Int(title[r].filter(\.isNumber)) ?? defaultMinutes
            title.removeSubrange(r)
        }
        title = title.replacingOccurrences(of: #"^[-•*]\s+"#, with: "", options: .regularExpression)
        return title.isEmpty ? nil : StudyTask(title: title, minutes: minutes)
    }
}

/// A thought caught during a session, to deal with afterwards.
public struct Note: Codable, Equatable, Identifiable {
    public var id = UUID()
    public var text: String
    public init(_ text: String) { self.text = text }
}

/// Today's list. Unfinished tasks carry over; finished ones clear the next day.
public struct Plan: Codable, Equatable {
    public var tasks: [StudyTask]
    public init(tasks: [StudyTask] = []) { self.tasks = tasks }

    public var open: [StudyTask] { tasks.filter { !$0.isDone } }
    public var doneCount: Int { tasks.count - open.count }
    public var minutesLeft: Int { open.reduce(0) { $0 + $1.minutes } }

    public func finish(startingAt now: Date) -> Date { now.addingTimeInterval(Double(minutesLeft) * 60) }

    public mutating func clearFinished(before now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        tasks.removeAll { $0.doneAt.map { $0 < today } ?? false }
    }

    public mutating func update(_ id: UUID?, _ change: (inout StudyTask) -> Void) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        change(&tasks[i])
    }

    public mutating func move(_ id: UUID, to index: Int) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        let task = tasks.remove(at: i)
        tasks.insert(task, at: min(max(0, index), tasks.count))
    }

    public mutating func moveToTop(_ id: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks.insert(tasks.remove(at: i), at: 0)
    }

    public static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        return h == 0 ? "\(m) min" : m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }
}
