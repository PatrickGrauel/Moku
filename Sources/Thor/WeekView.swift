import SwiftUI
import ThorCore

struct WeekView: View {
    let week: WeekSummary
    let now: Date
    let recordsApps: Bool
    var openDay: (Date) -> Void
    @State private var hovered: Date?
    private let calendar = Calendar.current

    var body: some View {
        if week.sessions == 0 {
            Text("No sessions in this week.").foregroundStyle(.secondary).padding(.vertical, 24).frame(maxWidth: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(short(week.focus)) focused").font(.heading(25)).monospacedDigit()
                    if let comparison { Text(comparison).font(.callout).foregroundStyle(.secondary) }
                }
                chart
                pulls
                apps
            }
        }
    }

    private var comparison: String? {
        guard let before = week.previousFocus else { return nil }
        let than = week.interval.contains(now) ? "by this point last week" : "the week before"
        let difference = week.focus - before
        if abs(difference) < 60 { return week.interval.contains(now) ? "Same as this point last week" : "Same as the week before" }
        return "\(short(abs(difference))) \(difference > 0 ? "more" : "less") than \(than)"
    }

    // MARK: Days

    private var chart: some View {
        let top = max(week.best?.focus ?? 0, 1)
        return VStack(spacing: 5) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(week.days) { d in
                    Button { openDay(d.date) } label: {
                        UnevenRoundedRectangle(topLeadingRadius: 4, topTrailingRadius: 4)
                            .fill(Color.focusFill)
                            .frame(width: 24, height: d.focus > 0 ? max(2, 104 * d.focus / top) : 0)
                            .opacity(hovered == nil || hovered == d.date ? 1 : 0.45)
                            .frame(maxWidth: .infinity, minHeight: 104, alignment: .bottom).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(d.sessions == 0)
                    .onHover { inside in
                        if inside { hovered = d.sessions > 0 ? d.date : nil } else if hovered == d.date { hovered = nil }
                    }
                    .accessibilityLabel("\(name(d.date)), \(d.sessions == 0 ? "no sessions" : "\(short(d.focus)), \(sessions(d.sessions))")")
                    .accessibilityHint("Opens this day")
                }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(.primary.opacity(0.14)).frame(height: 1) }
            HStack(spacing: 0) {
                ForEach(week.days) { d in
                    let today = calendar.isDate(d.date, inSameDayAs: now)
                    Text(d.date.formatted(.dateTime.weekday(.abbreviated))).fontWeight(today ? .semibold : .regular)
                        .foregroundStyle(today ? .primary : .secondary).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            HStack {
                if let h = hovered, let d = week.days.first(where: { $0.date == h }) {
                    Text("\(name(d.date)), \(sessions(d.sessions))"); Spacer(); Text(short(d.focus))
                } else if let b = week.best {
                    Text("Best day: \(name(b.date)), \(short(b.focus))"); Spacer()
                }
            }
            .foregroundStyle(.secondary).monospacedDigit()
        }
        .font(.callout)
    }

    private func name(_ d: Date) -> String { calendar.isDate(d, inSameDayAs: now) ? "Today" : d.formatted(.dateTime.weekday(.wide)) }
    private func sessions(_ n: Int) -> String { "\(n) session\(n == 1 ? "" : "s")" }

    // MARK: Lists

    private static let maxDots = 14

    @ViewBuilder private var pulls: some View {
        let total = week.pulls.reduce(0) { $0 + $1.count }
        let most = week.pulls.first?.count ?? 0
        section("Pulled you away", total == 0 ? "" : "\(total) time\(total == 1 ? "" : "s") in \(sessions(week.sessions))") {
            if total == 0 { Text("Nothing did.").foregroundStyle(.secondary) }
            ForEach(week.pulls.prefix(5)) { p in
                row(p.app, "\(p.count)") {
                    // One dot per time, as long as they all fit.
                    if most <= Self.maxDots {
                        HStack(spacing: 4) { ForEach(0..<p.count, id: \.self) { _ in Circle().fill(Color.otherFill).frame(width: 8, height: 8) } }
                    } else { bar(Double(p.count) / Double(most)) }
                }
            }
        }
    }

    @ViewBuilder private var apps: some View {
        let listed = week.apps.filter { $0.seconds >= 60 }
        let total = week.apps.reduce(0) { $0 + $1.seconds }
        section("Between sessions", listed.isEmpty ? "" : "\(short(total)) in other apps") {
            if listed.isEmpty {
                Text(now.timeIntervalSince(week.interval.end) > 23 * 86400 ? "App names are only kept for 30 days."
                     : recordsApps ? "No time in other apps." : "Recording apps is switched off in Settings.").foregroundStyle(.secondary)
            }
            ForEach(listed.prefix(5)) { a in row(a.name, short(a.seconds)) { bar(a.seconds / listed[0].seconds) } }
        }
    }

    private func bar(_ part: Double) -> some View {
        GeometryReader { geo in
            UnevenRoundedRectangle(bottomTrailingRadius: 4, topTrailingRadius: 4).fill(Color.otherFill).frame(width: max(2, geo.size.width * part))
        }
        .frame(height: 10)
    }

    private func section<C: View>(_ title: String, _ detail: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline)
                Spacer()
                Text(detail).font(.callout).foregroundStyle(.secondary).monospacedDigit()
            }
            .padding(.bottom, 2)
            content()
        }
    }

    private func row<C: View>(_ name: String, _ value: String, @ViewBuilder mark: () -> C) -> some View {
        HStack(spacing: 10) {
            Text(name).lineLimit(1).frame(width: 84, alignment: .leading).help(name)
            mark().frame(maxWidth: .infinity, alignment: .leading)
            Text(value).monospacedDigit().lineLimit(1).fixedSize().frame(width: 72, alignment: .trailing)
        }
        .frame(minHeight: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(value)")
    }
}
