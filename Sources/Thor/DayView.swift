import SwiftUI
import ThorCore

extension DayTimeline.Kind {
    var name: String {
        switch self { case .focus: "Focused"; case .study: "Study apps, no timer"; case .other: "Other apps"; case .idle: "Idle" }
    }
    var color: Color {
        switch self {
        case .focus: .focusFill
        case .study: .focusFill.opacity(0.45)
        case .other: .otherFill
        case .idle: .primary.opacity(0.22)
        }
    }
    /// Height carries the same meaning as colour, so the bar also reads without it.
    var height: CGFloat {
        switch self { case .focus: 1; case .study: 0.7; case .other: 0.55; case .idle: 0.12 }
    }
}

func short(_ seconds: TimeInterval) -> String {
    seconds > 0 && seconds < 60 ? "under 1 min" : Plan.duration(Int((seconds / 60).rounded()))
}
private func clock(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

struct DayBar: View {
    let day: DayTimeline
    var hovered: Date?

    var body: some View {
        Canvas { ctx, size in
            guard let start = day.start, let end = day.end, end > start else { return }
            let scale = size.width / end.timeIntervalSince(start)
            for p in day.parts {
                let x = p.start.timeIntervalSince(start) * scale
                let w = p.seconds * scale
                // A 2-point gap between neighbours, unless the piece is too thin to spare it.
                let rect = CGRect(x: x, y: size.height * (1 - p.kind.height), width: max(1, w > 5 ? w - 2 : w), height: size.height * p.kind.height)
                let isHovered = hovered.map { $0 >= p.start && $0 < p.end } ?? true
                ctx.opacity = isHovered ? 1 : 0.45
                ctx.fill(Path(roundedRect: rect, cornerRadius: min(3, rect.width / 2, rect.height / 2)), with: .color(p.kind.color))
            }
        }
    }
}

/// One line on the main screen that opens the full day.
struct DayStrip: View {
    let day: DayTimeline
    var open: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                DayBar(day: day).frame(height: 18)
                HStack {
                    Text("\(short(day.seconds(.focus))) focused\(day.seconds(.other) >= 60 ? ", \(short(day.seconds(.other))) in other apps" : "")")
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                }
                .font(.callout).foregroundStyle(hovering ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
        .accessibilityHint("Shows your day as a timeline")
    }
}

struct DayView: View {
    @ObservedObject var model: AppModel
    var close: () -> Void
    @State var showsWeek = false
    @State private var offset = 0
    @State private var hovered: Date?

    private let calendar = Calendar.current
    private var day: Date { calendar.date(byAdding: .day, value: offset, to: model.now) ?? model.now }
    private var earliest: Date? { model.records.map(\.start).min() }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if showsWeek {
                WeekView(week: model.week(containing: day), now: model.now, recordsApps: model.settings.recordsApps) { date in
                    offset = calendar.dateComponents([.day], from: calendar.startOfDay(for: model.now), to: date).day ?? 0
                    showsWeek = false
                }
            } else {
                let t = model.timeline(for: day)
                if t.isEmpty {
                    Text("No sessions on this day.").foregroundStyle(.secondary).padding(.vertical, 24).frame(maxWidth: .infinity)
                } else {
                    totals(t)
                    chart(t)
                    blocks(t)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 2) {
            IconButton(symbol: "chevron.left", label: showsWeek ? "Previous week" : "Previous day") { step(-1) }
                .disabled(earliest.map { periodStart(day) <= $0 } ?? true)
            Text(title).font(.heading(17)).lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 4)
            IconButton(symbol: "chevron.right", label: showsWeek ? "Next week" : "Next day") { step(1) }
                .disabled(periodStart(day) >= periodStart(model.now))
            Spacer(minLength: 4)
            Picker("Period", selection: $showsWeek) { Text("Day").tag(false); Text("Week").tag(true) }
                .pickerStyle(.segmented).labelsHidden().fixedSize().padding(.trailing, 8)
            Button("Done", action: close).buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.indigoInk).fixedSize()
        }
    }

    private func periodStart(_ d: Date) -> Date {
        showsWeek ? calendar.dateInterval(of: .weekOfYear, for: d)?.start ?? d : calendar.startOfDay(for: d)
    }

    /// Never past today, so switching back to days lands on a real one.
    private func step(_ by: Int) {
        offset = min(0, offset + by * (showsWeek ? 7 : 1))
        hovered = nil
    }

    private var title: String {
        guard showsWeek else {
            return offset == 0 ? "Today" : offset == -1 ? "Yesterday" : day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        }
        let start = periodStart(day), current = periodStart(model.now)
        if start == current { return "This week" }
        if calendar.date(byAdding: .weekOfYear, value: 1, to: start) == current { return "Last week" }
        let end = calendar.date(byAdding: .day, value: 6, to: start) ?? start
        return (start..<end).formatted(.interval.day().month(.abbreviated))
    }

    /// Doubles as the legend.
    private func totals(_ t: DayTimeline) -> some View {
        HStack(alignment: .top, spacing: 18) {
            ForEach(DayTimeline.Kind.allCases.filter { $0 == .focus || t.seconds($0) >= 60 }, id: \.self) { k in
                VStack(alignment: .leading, spacing: 3) {
                    Text(short(t.seconds(k))).font(.headline).monospacedDigit()
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        RoundedRectangle(cornerRadius: 2).fill(k.color).frame(width: 9, height: 9)
                        Text(k.name).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func chart(_ t: DayTimeline) -> some View {
        VStack(spacing: 5) {
            GeometryReader { geo in
                DayBar(day: t, hovered: hovered)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        guard case .active(let p) = phase, let s = t.start, let e = t.end else { hovered = nil; return }
                        hovered = s.addingTimeInterval(e.timeIntervalSince(s) * min(0.9999, max(0, p.x / geo.size.width)))
                    }
            }
            .frame(height: 52)
            HStack {
                if let h = hovered, let p = t.parts.first(where: { h >= $0.start && h < $0.end }) {
                    Text(p.name).foregroundStyle(.primary).lineLimit(1)
                    Spacer()
                    Text("\(clock(p.start)) to \(clock(p.end)), \(short(p.seconds))").fixedSize()
                } else if let s = t.start, let e = t.end {
                    Text(clock(s)); Spacer(); Text(clock(e))
                }
            }
            .font(.callout).foregroundStyle(.secondary).monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Timeline. Details are in the list below.")
    }

    @ViewBuilder private func blocks(_ t: DayTimeline) -> some View {
        let list = VStack(spacing: 0) { ForEach(t.blocks) { BlockRow(block: $0) } }
        if t.blocks.count > 6 { ScrollView { list }.frame(height: 330).defaultScrollAnchor(offset == 0 ? .bottom : .top) } else { list }
    }
}

struct BlockRow: View {
    let block: DayTimeline.Block

    private var kind: DayTimeline.Kind { block.isSession ? .focus : block.totals.first?.kind ?? .idle }

    private var detail: String? {
        if block.isSession {
            var bits: [String] = []
            switch block.outcome {
            case .hit: bits.append("Finished")
            case .partly: bits.append("Partly done")
            case .missed: bits.append("Not finished")
            case .abandoned: bits.append("Stopped early")
            case nil: break
            }
            if !block.slips.isEmpty {
                let counts = Dictionary(grouping: block.slips, by: \.app).mapValues(\.count)
                let names: [String] = counts.keys.sorted().map { app in
                    let n = counts[app] ?? 1
                    return n > 1 ? "\(app) \(n) times" : app
                }
                bits.append("tried " + names.joined(separator: ", "))
            }
            return bits.isEmpty ? nil : bits.joined(separator: ", ")
        }
        let top = block.totals.filter { $0.seconds >= 30 }
        let rest = top.dropFirst(3).reduce(0) { $0 + $1.seconds }
        var names: [String] = top.prefix(3).map { "\($0.name) \(short($0.seconds))" }
        if rest >= 30 { names.append("others \(short(rest))") }
        return names.joined(separator: ", ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Text(clock(block.start)).font(.callout).foregroundStyle(.secondary).monospacedDigit().frame(width: 44, alignment: .leading).padding(.top, 8)
            RoundedRectangle(cornerRadius: 2).fill(kind.color).frame(width: 4)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(block.title).fontWeight(block.isSession ? .semibold : .regular).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(short(block.seconds)).monospacedDigit().fixedSize()
                }
                if let detail { Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(2) }
            }
            .padding(.vertical, 7)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 1)
        .accessibilityElement(children: .combine)
    }
}
