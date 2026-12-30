import Foundation

/// A running focus session. Times are wall-clock, so the deadline survives sleep and relaunch.
public struct Session: Codable, Equatable {
    public var target: String
    public var start: Date
    public var deadline: Date
    public var blockedAttempts: Int
    public var taskID: UUID?
    public var slips: [Slip]?

    public init(target: String, start: Date, minutes: Int, blockedAttempts: Int = 0, taskID: UUID? = nil) {
        self.taskID = taskID
        self.target = target
        self.start = start
        self.deadline = start.addingTimeInterval(Double(minutes) * 60)
        self.blockedAttempts = blockedAttempts
    }

    public var duration: TimeInterval { deadline.timeIntervalSince(start) }
    public func remaining(at now: Date) -> TimeInterval { max(0, deadline.timeIntervalSince(now)) }
    public func elapsed(at now: Date) -> TimeInterval { min(duration, max(0, now.timeIntervalSince(start))) }
    public func isOver(at now: Date) -> Bool { now >= deadline }
}

public enum Urgency: Equatable { case calm, soon, critical }

public enum Pace {
    static let checkpointBlink: TimeInterval = 10

    public static func urgency(_ s: Session, at now: Date) -> Urgency {
        let left = s.remaining(at: now)
        if left <= min(300, s.duration * 0.1) { return .critical }
        if left <= s.duration * 0.25 { return .soon }
        return .calm
    }

    /// Blink briefly at 25/50/75 % ("move on") and continuously through the last minute.
    public static func shouldBlink(_ s: Session, at now: Date) -> Bool {
        if s.remaining(at: now) <= 60 { return true }
        return checkpoint(s, at: now) != nil
    }

    /// The checkpoint percentage just reached, while its blink is showing.
    public static func checkpoint(_ s: Session, at now: Date) -> Int? {
        let elapsed = now.timeIntervalSince(s.start)
        return [25, 50, 75].first {
            let t = s.duration * Double($0) / 100
            return elapsed >= t && elapsed < t + checkpointBlink
        }
    }

    public static func clock(_ seconds: TimeInterval) -> String {
        let t = Int(seconds.rounded(.up))
        return t >= 3600
            ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60)
            : String(format: "%02d:%02d", t / 60, t % 60)
    }
}
