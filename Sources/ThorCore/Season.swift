import Foundation

/// Meteorological seasons, northern hemisphere.
public enum Season: CaseIterable {
    case spring, summer, autumn, winter

    public init(_ date: Date, calendar: Calendar = .current) {
        switch calendar.component(.month, from: date) {
        case 3...5: self = .spring
        case 6...8: self = .summer
        case 9...11: self = .autumn
        default: self = .winter
        }
    }
}
