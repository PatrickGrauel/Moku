import Foundation

/// What one finished session did for the tree, and how that is played back.
public struct Growth: Equatable {
    public let before: Double, after: Double
    public let minutes: Double, minutesToday: Double
    public let finished: Bool
    public let taskID: UUID?
    public let start: Date

    static let delay: TimeInterval = 0.25, growing: TimeInterval = 2.6, settling: TimeInterval = 1.8

    public init(before: Stats, after: Stats, record: Record, taskID: UUID?, at start: Date) {
        self.before = before.treeSize
        self.after = after.treeSize
        minutes = record.focusedMinutes
        minutesToday = after.minutes(onDayOf: record.start) // a session past midnight belongs to the day it began
        self.taskID = taskID
        finished = record.outcome == .hit
        self.start = start
    }

    /// 0...1, quick at first and slowing down.
    public func progress(at now: Date) -> Double {
        let t = min(1, max(0, (now.timeIntervalSince(start) - Self.delay) / Self.growing))
        return 1 - pow(1 - t, 2.2)
    }
    /// How strongly new leaves still stand out.
    public func glow(at now: Date) -> Double {
        min(1, max(0, 1 - (now.timeIntervalSince(start) - Self.delay - Self.growing) / Self.settling))
    }
    public func isOver(at now: Date) -> Bool { now.timeIntervalSince(start) > Self.delay + Self.growing + Self.settling }
}
