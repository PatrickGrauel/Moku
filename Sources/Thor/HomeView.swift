import SwiftUI
import ThorCore

struct HomeView: View {
    @ObservedObject var model: AppModel
    var openSettings: () -> Void
    var openDay: () -> Void
    @State private var selected: UUID?
    @State private var draft = ""
    @State private var drag: (id: UUID, from: Int, offset: CGFloat)?
    private static let rowStep: CGFloat = 38

    private var current: StudyTask? {
        model.plan.open.first { $0.id == selected } ?? model.plan.open.first
    }

    var body: some View {
        VStack(spacing: 0) {
            TreeCard(stats: model.stats, now: model.now, daysToExam: model.settings.daysToExam(from: model.now))
            VStack(spacing: 12) {
                let day = model.timeline(for: model.now)
                if !day.isEmpty { DayStrip(day: day, open: openDay).padding(.bottom, 4) }
                header
                if !model.plan.tasks.isEmpty { list }
                if let d = model.deleted {
                    HStack {
                        Text("Removed \(d.task.title)").lineLimit(1).foregroundStyle(.secondary)
                        Spacer()
                        Button("Undo") { withAnimation { model.undoDelete() } }
                            .buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.leafInk)
                    }
                    .font(.callout)
                    .task(id: d.task.id) {
                        try? await Task.sleep(for: .seconds(8))
                        if !Task.isCancelled { withAnimation { model.deleted = nil } }
                    }
                }
                addField
                startButton
                if !model.notes.isEmpty { later }
            }
            .padding(16)
        }
        .overlay(alignment: .topTrailing) {
            Menu {
                Button("Settings", action: openSettings)
                Divider()
                Button("Quit Thor") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold)).frame(width: 28, height: 28).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Settings and quit")
            .padding(8)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Today").font(.title3.bold())
            Spacer()
            if !model.plan.open.isEmpty {
                Text("\(Plan.duration(model.plan.minutesLeft)) left, done by \(model.plan.finish(startingAt: model.now).formatted(date: .omitted, time: .shortened))")
                    .font(.callout).foregroundStyle(.secondary).monospacedDigit()
            } else if model.plan.doneCount > 0 {
                Text("\(model.plan.doneCount) of \(model.plan.doneCount) done").font(.callout).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var list: some View {
        let rows = VStack(spacing: 2) {
            ForEach(model.plan.tasks) { t in
                TaskRow(task: t, selected: t.id == current?.id,
                        select: { selected = t.id },
                        toggle: { withAnimation(.easeOut(duration: 0.2)) { model.toggleDone(t) } },
                        setMinutes: { m in model.plan.update(t.id) { $0.minutes = m } },
                        moveUp: { withAnimation { model.plan.moveToTop(t.id) }; selected = t.id },
                        delete: { withAnimation { model.delete(t) } },
                        rename: { model.edit(t, to: $0) },
                        dragged: { dragRow(t.id, by: $0) },
                        dropped: { withAnimation(.easeOut(duration: 0.15)) { drag = nil } },
                        lifted: drag?.id == t.id)
                    .offset(y: drag?.id == t.id ? drag?.offset ?? 0 : 0)
                    .zIndex(drag?.id == t.id ? 1 : 0)
                    // The lifted row follows the pointer exactly; only its neighbours animate.
                    .transaction { if drag?.id == t.id { $0.animation = nil } }
            }
        }
        .padding(.horizontal, -8)
        if model.plan.tasks.count > 7 {
            ScrollView { rows.padding(.horizontal, 8) }.frame(height: 7 * 38).padding(.horizontal, -8)
        } else { rows }
    }

    private func dragRow(_ id: UUID, by distance: CGFloat) {
        guard let index = model.plan.tasks.firstIndex(where: { $0.id == id }) else { return }
        let from = drag?.id == id ? drag!.from : index
        let to = min(max(0, from + Int((distance / Self.rowStep).rounded())), model.plan.tasks.count - 1)
        if to != index { withAnimation(.easeOut(duration: 0.15)) { model.plan.move(id, to: to) } }
        drag = (id, from, distance - CGFloat(to - from) * Self.rowStep)
    }

    private var later: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("For later").font(.headline).padding(.top, 4)
            ForEach(model.notes) { n in
                HStack(spacing: 4) {
                    Text(n.text).lineLimit(2)
                    Spacer()
                    IconButton(symbol: "plus", label: "Add to today") { withAnimation { model.addToToday(n) } }
                    IconButton(symbol: "xmark", label: "Remove note") { withAnimation { model.notes.removeAll { $0.id == n.id } } }
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var addField: some View {
        HStack(spacing: 8) {
            Image(systemName: "plus").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(model.plan.tasks.isEmpty ? "What needs to get done today?" : "Add a task, e.g. Mock exam 75m", text: $draft)
                .textFieldStyle(.plain)
                .onSubmit { withAnimation(.easeOut(duration: 0.2)) { if model.addTask(draft) { draft = "" } } }
        }
        .field()
    }

    @ViewBuilder private var startButton: some View {
        if let t = current {
            Button { model.start(t) } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                    Text("Start \(Plan.duration(t.minutes))").fontWeight(.semibold)
                    Spacer(minLength: 4)
                    Text("until \(model.now.addingTimeInterval(Double(t.minutes) * 60).formatted(date: .omitted, time: .shortened))")
                        .monospacedDigit().fixedSize()
                }
            }
            .buttonStyle(PrimaryButton())
            .accessibilityLabel("Start \(t.title), \(Plan.duration(t.minutes))")
        } else if model.plan.doneCount > 0 {
            Label("All done. Enjoy your evening.", systemImage: "checkmark.seal.fill")
                .foregroundStyle(Color.leafInk).padding(.vertical, 6)
        }
    }
}

struct TaskRow: View {
    let task: StudyTask
    let selected: Bool
    var select: () -> Void, toggle: () -> Void
    var setMinutes: (Int) -> Void
    var moveUp: () -> Void, delete: () -> Void
    var rename: (String) -> Void
    var dragged: (CGFloat) -> Void
    var dropped: () -> Void
    var lifted = false
    @State var hovering = false
    @State var editing = false
    @State private var text = ""
    @FocusState private var focused: Bool

    private func beginEditing() { text = task.title; editing = true }
    private func save() {
        guard editing else { return }
        editing = false
        rename(text)
    }

    var body: some View {
        HStack(spacing: 9) {
            Button(action: toggle) {
                Image(systemName: task.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17)).foregroundStyle(task.isDone || selected ? Color.leafInk : .secondary)
                    .frame(width: 24, height: 28).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isDone ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")

            if editing {
                TextField("Task", text: $text).textFieldStyle(.plain).focused($focused)
                    .frame(minHeight: 28)
                    .onSubmit(save)
                    .onExitCommand { editing = false }
                    .onAppear { text = task.title; focused = true }
                    .onChange(of: focused) { if !focused { save() } }
                Button("Save", action: save).buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.leafInk)
            } else {
                Text(task.title)
                    .fontWeight(selected ? .semibold : .regular)
                    .strikethrough(task.isDone)
                    .foregroundStyle(task.isDone ? .secondary : .primary)
                    .lineLimit(1).truncationMode(.tail)
                    .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                    .contentShape(Rectangle())
                    .help(task.title)
                    .onTapGesture { if !task.isDone { select() } }
                    .gesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
                        .onChanged { dragged($0.translation.height) }
                        .onEnded { _ in dropped() })
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { if !task.isDone { select() } }
            .accessibilityAddTraits(selected ? .isSelected : [])
            .simultaneousGesture(TapGesture(count: 2).onEnded { if !task.isDone { beginEditing() } })

            if hovering && !lifted {
                HStack(spacing: 0) {
                    if !task.isDone { IconButton(symbol: "pencil", label: "Edit", action: beginEditing) }
                    IconButton(symbol: "trash", label: "Remove", action: delete)
                }
            }

            Menu {
                Section("Duration") {
                    ForEach([15, 25, 45, 50, 60, 75, 90, 120], id: \.self) { m in
                        Button { setMinutes(m) } label: { if m == task.minutes { Label(Plan.duration(m), systemImage: "checkmark") } else { Text(Plan.duration(m)) } }
                    }
                }
                Divider()
                if !task.isDone {
                    Button("Edit", action: beginEditing)
                    Button("Move to top", action: moveUp)
                }
                Button("Remove", role: .destructive, action: delete)
            } label: {
                HStack(spacing: 4) {
                    Text(task.isDone ? "\(Int(task.focusedMinutes.rounded())) min focused" : Plan.duration(task.minutes)).monospacedDigit()
                    Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
                }
                .font(.callout).foregroundStyle(.secondary).frame(minHeight: 28).contentShape(Rectangle())
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Options for \(task.title)")
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(selected ? Color.leafInk.opacity(0.13) : .primary.opacity(hovering ? 0.05 : 0),
                    in: RoundedRectangle(cornerRadius: 9))
        .background {
            if lifted { RoundedRectangle(cornerRadius: 9).fill(.regularMaterial).shadow(color: .black.opacity(0.3), radius: 6, y: 2) }
        }
        .onHover { hovering = $0 }
    }
}

struct TreeCard: View {
    let stats: Stats, now: Date
    let daysToExam: Int?
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            // Glass lets the desktop be the sky.
            if theme != .glass { LinearGradient(colors: [.skyTop, .skyBottom], startPoint: .top, endPoint: .bottom) }
            Canvas { ctx, s in
                ctx.fill(Path(ellipseIn: CGRect(x: -s.width * 0.35, y: s.height * 0.70, width: s.width * 1.1, height: s.height)), with: .color(.hillBack.opacity(theme == .glass ? 0.45 : 1)))
                ctx.fill(Path(ellipseIn: CGRect(x: -s.width * 0.1, y: s.height * 0.80, width: s.width * 1.5, height: s.height)), with: .color(.hill.opacity(theme == .glass ? 0.6 : 1)))
            }
            TreeView(size: stats.treeSize).frame(width: 190).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 22)
            VStack(alignment: .leading, spacing: 3) {
                Text(stats.stage).font(.title2.bold())
                Text("\(Int(stats.minutes(onDayOf: now))) min focused today")
                if let h = stats.hitRate { Text("\(Int((h * 100).rounded()))% of sessions finished") }
                if let d = daysToExam { Text(d == 0 ? "Exam today" : "\(d) day\(d == 1 ? "" : "s") to exam").fontWeight(.semibold) }
            }
            .font(.callout).padding(16).frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(height: 156).clipped()
    }
}
