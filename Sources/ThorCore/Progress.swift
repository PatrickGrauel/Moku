import Foundation

public enum Outcome: String, Codable, CaseIterable { case hit, partly, missed, abandoned }

public struct Record: Codable, Equatable, Identifiable {
    public var id: UUID
    public var target: String
    public var start: Date
    public var plannedMinutes: Double
    public var focusedMinutes: Double
    public var blockedAttempts: Int
    public var outcome: Outcome
    public var exitReason: String?
    public var slips: [Slip]?

    public init(session: Session, end: Date, outcome: Outcome, exitReason: String? = nil) {
        id = UUID()
        target = session.target
        start = session.start
        plannedMinutes = session.duration / 60
        focusedMinutes = session.elapsed(at: end) / 60
        blockedAttempts = session.blockedAttempts
        slips = session.slips
        self.outcome = outcome
        self.exitReason = exitReason
    }

    /// Always at least 1: the tree slows down on bad days but never shrinks.
    public var growth: Double {
        let time = focusedMinutes / 5
        if outcome == .abandoned { return max(1, time / 2) }
        // Finishing early is fine, but claiming a target after a fraction of the time earns less.
        let effort = plannedMinutes > 0 ? min(1, focusedMinutes / (plannedMinutes / 2)) : 0
        let bonus: Double = outcome == .hit ? 10 : outcome == .partly ? 4 : 0
        return max(1, time + (5 + bonus) * effort - Double(min(blockedAttempts, 5)))
    }
}

public struct Stats {
    public let records: [Record]
    public init(_ records: [Record]) { self.records = records }

    public var points: Double { records.reduce(0) { $0 + $1.growth } }
    /// 0...1, approaching 1. About 20 good 50-minute sessions reach 63 %.
    public var treeSize: Double { 1 - exp(-points / 500) }

    public var stage: String {
        switch treeSize {
        case 0: return "Seed"
        case ..<0.08: return "Sprout"
        case ..<0.25: return "Sapling"
        case ..<0.55: return "Young tree"
        case ..<0.85: return "Strong tree"
        default: return "Great oak"
        }
    }

    public func minutes(onDayOf date: Date, calendar: Calendar = .current) -> Double {
        records.filter { calendar.isDate($0.start, inSameDayAs: date) }.reduce(0) { $0 + $1.focusedMinutes }
    }

    public var hitRate: Double? {
        records.isEmpty ? nil : Double(records.filter { $0.outcome == .hit }.count) / Double(records.count)
    }
}
