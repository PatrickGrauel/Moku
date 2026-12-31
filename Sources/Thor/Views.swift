import SwiftUI
import ThorCore

struct RootView: View {
    @ObservedObject var model: AppModel
    var play: (StudyVideo) -> Void
    @State var showSettings = false
    @State var showDay = false
    @State private var startsWithWeek = false

    var body: some View {
        VStack(spacing: 0) {
            if let e = model.storageError {
                Label(e, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red).padding(12)
            }
            if !model.canReadTabs && model.phase != .review && model.growth == nil { TabAccess().padding([.horizontal, .top], 14).padding(.bottom, 4) }
            if model.phase == .running { RunningView(model: model, play: play).padding(18) }
            else if model.phase == .review || model.growth != nil { ReviewView(model: model) }
            else {
                if showSettings { SettingsView(model: model) { showSettings = false }.padding(18) }
                else if showDay { DayView(model: model, close: { showDay = false }, showsWeek: startsWithWeek).padding(18) }
                else { HomeView(model: model, openSettings: { showSettings = true }, openDay: { startsWithWeek = false; showDay = true },
                                openWeek: { startsWithWeek = true; showDay = true }) }
            }
        }
        .frame(width: 372)
        .fixedSize(horizontal: false, vertical: true)
        .background(model.settings.theme.background.ignoresSafeArea())
        .environment(\.theme, model.settings.theme)
    }
}

/// Shown until macOS lets Thor see which Zen tab is open. Until then Zen is blocked as a whole.
struct TabAccess: View {
    var body: some View {
        HStack(spacing: 10) {
            Text("Zen is fully blocked until Moku may see which tab is open.")
                .font(.callout).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Allow") { TabReader.askForPermission() }.buttonStyle(SoftButton()).frame(width: 72)
        }
        .padding(10)
        .background(Color.otherFill.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct RunningView: View {
    @ObservedObject var model: AppModel
    var play: (StudyVideo) -> Void
    @State private var reason = ""

    var body: some View {
        if let s = model.session {
            VStack(spacing: 16) {
                Text(s.target).font(.heading(18)).multilineTextAlignment(.center).lineLimit(2)
                CountdownRing(session: s, now: model.now).frame(width: 208, height: 208)
                HStack(spacing: 18) {
                    Label(s.blockedAttempts == 0 ? "No distractions" : "\(s.blockedAttempts) blocked", systemImage: "shield")
                    if let next = model.nextTask { Label("Next: \(next.title)", systemImage: "arrow.turn.down.right").lineLimit(1) }
                }
                .font(.callout).foregroundStyle(.secondary)

                if let left = model.exitSecondsLeft { exit(left) }
                else {
                    VStack(spacing: 8) {
                        Button { model.finishEarly() } label: { Label("I'm done", systemImage: "checkmark").fontWeight(.semibold) }
                            .buttonStyle(PrimaryButton())
                        ForEach(model.settings.videos) { v in
                            Button { play(v) } label: { Label(v.title, systemImage: "play.rectangle").lineLimit(1) }.buttonStyle(SoftButton())
                        }
                        Button("Stop without finishing") { model.requestExit() }
                            .buttonStyle(.plain).font(.callout).foregroundStyle(.secondary).padding(.top, 4)
                    }
                }
            }
        }
    }

    private func exit(_ left: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Why are you stopping?").font(.headline)
            TextField("At least \(AppModel.minimumReason) characters", text: $reason).field()
            HStack(spacing: 8) {
                Button(left > 0 ? "Stop in \(left)s" : "Stop session") { model.abandon(reason: reason) }
                    .buttonStyle(SoftButton()).monospacedDigit()
                    .disabled(left > 0 || reason.trimmingCharacters(in: .whitespacesAndNewlines).count < AppModel.minimumReason)
                Button("Keep going") { reason = ""; model.cancelExit() }.buttonStyle(PrimaryButton())
            }
        }
    }
}

/// The remaining time as one brush stroke. The end lifts off the paper, so it thins and splits into bristles.
struct Enso: Shape {
    var part: Double
    var width = 15.0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard part > 0 else { return path }
        let c = CGPoint(x: rect.midX, y: rect.midY), radius = min(rect.width, rect.height) / 2 - width * 0.15
        let bristles = 13, sweep = max(part * 2 * .pi, 0.06)
        // Near the end the stroke tapers less, so the last minutes stay readable.
        let short = min(1, sweep / 1.2)
        for i in 0..<bristles {
            let across = Double(i) / Double(bristles - 1) - 0.5
            // Fixed per bristle, so the stroke keeps its character while it shrinks.
            let ragged = abs(sin(Double(i) * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)
            let start = (0.02 + 0.30 * across * across + 0.012 * ragged) * short, end = sweep - min(sweep * 0.3, 0.55 * ragged * (0.4 + abs(across)))
            guard end > start else { continue }
            let steps = max(6, Int((end - start) * 24))
            var outer: [CGPoint] = [], inner: [CGPoint] = []
            for k in 0...steps {
                let a = start + (end - start) * Double(k) / Double(steps)
                let press = 0.80 + 0.20 * sin(a * 0.9 + 0.7)
                let lift = min(1, (end - a) / (0.35 * short) + 0.12 + 0.4 * (1 - short)), dry = 1 - 0.45 * max(0, min(1, (a - sweep + 1.5) / 1.5)) * ragged
                let half = width / Double(bristles) * 0.62 * press * lift * dry
                let r = radius + across * width * press + sin(a * 2) * 0.8
                let x = sin(a), y = -cos(a)
                outer.append(CGPoint(x: c.x + x * (r + half), y: c.y + y * (r + half)))
                inner.append(CGPoint(x: c.x + x * (r - half), y: c.y + y * (r - half)))
            }
            path.addLines(outer + inner.reversed()); path.closeSubpath()
        }
        return path
    }
}

/// A stamped seal (hanko), pressed slightly off straight.
struct Seal<Mark: View>: View {
    var size: CGFloat
    @ViewBuilder var mark: Mark
    var body: some View {
        mark.foregroundStyle(Color.paperLight).frame(width: size, height: size)
            .background(Color.seal, in: RoundedRectangle(cornerRadius: size * 0.2))
            .rotationEffect(.degrees(-4))
    }
}

struct CountdownRing: View {
    let session: Session, now: Date

    var body: some View {
        let left = session.remaining(at: now)
        let part = session.duration > 0 ? left / session.duration : 0
        let color = Pace.urgency(session, at: now).ring
        ZStack {
            Circle().stroke(.primary.opacity(0.08), lineWidth: 1.5)
            Enso(part: part).fill(color)
            // Checkpoints where the menu bar blinks.
            ForEach([25, 50, 75], id: \.self) { c in
                Capsule().fill(.primary.opacity(0.35)).frame(width: 2, height: 7).offset(y: -82)
                    .rotationEffect(.degrees(360 - Double(c) * 3.6))
            }
            VStack(spacing: 2) {
                Text(Pace.clock(left)).font(.heading(44)).monospacedDigit()
                    .minimumScaleFactor(0.6).lineLimit(1).padding(.horizontal, 24)
                Text("until \(session.deadline.formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary)
            }
        }
        .padding(5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Pace.clock(left)) left")
    }
}

/// The tree card without text, tall enough to watch it grow.
struct TreeScene: View {
    @ObservedObject var model: AppModel
    @Environment(\.theme) private var theme

    var body: some View {
        ZStack {
            if theme != .glass { LinearGradient(colors: [.skyTop, .skyMiddle, .skyBottom], startPoint: .top, endPoint: .bottom) }
            Hills(season: Season(model.now), sun: 0.70)
            LivingTree(size: model.stats.treeSize, season: Season(model.now), growth: model.growth, isVisible: model.isPopoverOpen)
        }
        .frame(height: 230).clipped()
    }
}

/// Asks how the session went, then shows what it did for the tree. One view, so the tree never leaves the screen.
struct ReviewView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            TreeScene(model: model)
            Group {
                if let g = model.growth { FinishedPanel(model: model, growth: g) }
                else if let s = model.session { question(s) }
            }
            .padding(18)
        }
    }

    private func question(_ s: Session) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(model.finishedEarly == nil ? "Time's up" : "Done early").font(.heading(21))
                Spacer()
                if model.finishedEarly != nil { Button("Back to timer") { model.resumeSession() }.buttonStyle(.plain).foregroundStyle(.secondary) }
            }
            Text("Did you finish \(Text(s.target).fontWeight(.semibold))?")
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
                Button { model.complete(.hit) } label: { Label("Yes, check it off", systemImage: "checkmark").fontWeight(.semibold) }
                    .buttonStyle(PrimaryButton())
                HStack(spacing: 8) {
                    Button("Partly") { model.complete(.partly) }.buttonStyle(SoftButton())
                    Button("Not yet") { model.complete(.missed) }.buttonStyle(SoftButton())
                }
            }
        }
    }
}

struct FinishedPanel: View {
    @ObservedObject var model: AppModel
    let growth: Growth
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// An unfinished task comes first again; otherwise the next one on the list.
    private var next: (task: StudyTask, again: Bool)? {
        if !growth.finished, let t = model.plan.open.first(where: { $0.id == growth.taskID }) { return (t, true) }
        return model.plan.open.first.map { ($0, false) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) { VStack(alignment: .leading, spacing: 3) {
                Text(growth.minutes < 1 ? "Under 1 min" : "+\(Plan.duration(Int(growth.minutes.rounded())))").font(.heading(21))
                TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion || !model.isPopoverOpen || growth.isOver(at: model.now))) { t in
                    let part = reduceMotion || !model.isPopoverOpen ? 1 : growth.progress(at: t.date)
                    today(growth.minutesToday - growth.minutes * (1 - part))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(Plan.duration(Int(growth.minutesToday.rounded()))) focused today")
            }
            Spacer()
            if growth.finished { Seal(size: 46) { Text(verbatim: "済").font(.heading(32)) }.accessibilityHidden(true) }
            }
            VStack(spacing: 8) {
                if let next {
                    Button { model.start(next.task) } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "play.fill")
                            Text("\(next.again ? "Continue" : "Start") \(next.task.title)").fontWeight(.semibold).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(Plan.duration(next.task.minutes)).monospacedDigit().fixedSize()
                        }
                    }
                    .buttonStyle(PrimaryButton())
                    Button("Take a break") { model.dismissGrowth() }.buttonStyle(SoftButton())
                } else {
                    Label("All done. Enjoy your evening.", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(Color.indigoInk).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
                    Button("Back to today") { model.dismissGrowth() }.buttonStyle(SoftButton())
                }
            }
        }
    }

    private func today(_ minutes: Double) -> some View {
        Text("\(Plan.duration(Int(max(0, minutes).rounded()))) focused today").foregroundStyle(.secondary).monospacedDigit()
    }
}

struct SettingsView: View {
    @ObservedObject var model: AppModel
    var close: () -> Void
    @State private var link = ""
    @State private var title = ""
    @State private var site = ""

    private var candidates: [AllowedApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && !model.settings.allows($0.bundleIdentifier) }
            .compactMap { a in a.bundleIdentifier.map { AllowedApp(id: $0, name: a.localizedName ?? $0) } }
            .sorted { $0.name < $1.name }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Settings").font(.heading(21))
                Spacer()
                Button("Done", action: close).buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.indigoInk)
            }
            ScrollView {
            VStack(alignment: .leading, spacing: 18) {
            section("Theme") {
                Picker("Theme", selection: $model.settings.theme) {
                    ForEach(Theme.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
            }
            section("Allowed during a session") {
                ForEach(model.settings.allowed) { a in
                    row(a.name) { model.settings.allowed.removeAll { $0.id == a.id } }
                }
                Menu {
                    ForEach(candidates) { a in Button(a.name) { model.settings.allowed.append(a) } }
                } label: { Label("Add an open app", systemImage: "plus").foregroundStyle(Color.indigoInk) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().padding(.top, 4)
            }
            section("Websites allowed in Zen") {
                ForEach(model.settings.sites, id: \.self) { s in
                    row(s) { model.settings.sites.removeAll { $0 == s } }
                }
                TextField("Add a website, e.g. easa.europa.eu", text: $site).field().padding(.top, 4).onSubmit(addSite)
                if !site.isEmpty && !Sites.canAllow(site) {
                    Text("Enter a website address. Add YouTube as single videos below.").font(.callout).foregroundStyle(.secondary)
                }
            }
            section("Study videos") {
                ForEach(model.settings.videos) { v in
                    row(v.title) { model.settings.videos.removeAll { $0.id == v.id } }
                }
                TextField("YouTube link", text: $link).field().padding(.top, 4)
                if StudyVideo.videoID(from: link) != nil {
                    HStack(spacing: 8) {
                        TextField("Name", text: $title).field()
                        Button("Add", action: addVideo).buttonStyle(SoftButton()).frame(width: 70)
                    }
                } else if !link.isEmpty {
                    Text("Paste the link of a single YouTube video.").font(.callout).foregroundStyle(.secondary)
                }
            }
            section("Menu bar timer") {
                Toggle("Red box for the whole session", isOn: $model.settings.alwaysBoxed).toggleStyle(.checkbox)
                Text("When off, the box only flashes at checkpoints and in the last minute.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            section("Timeline") {
                Toggle("Record which apps I use between sessions", isOn: $model.settings.recordsApps).toggleStyle(.checkbox)
                Text("App names only, kept on this Mac for 30 days.").font(.callout).foregroundStyle(.secondary)
                if !model.activity.spans.isEmpty {
                    Button("Delete recorded apps") { model.clearActivity() }.buttonStyle(.plain).foregroundStyle(Color.indigoInk)
                }
            }
            section("Exam") {
                Toggle("Show days to exam", isOn: Binding(
                    get: { model.settings.examDate != nil },
                    set: { model.settings.examDate = $0 ? Date().addingTimeInterval(30 * 86400) : nil }))
                    .toggleStyle(.checkbox)
                if let d = model.settings.examDate {
                    DatePicker("Date", selection: Binding(get: { d }, set: { model.settings.examDate = $0 }), displayedComponents: .date)
                }
            }
            }
            .padding(.trailing, 12)
            }
            .frame(height: 520)
            .padding(.trailing, -12)
        }
    }

    private func addSite() {
        guard Sites.canAllow(site), let host = Sites.host(from: site) else { return }
        if !model.settings.sites.contains(host) { model.settings.sites.append(host) }
        site = ""
    }

    private func addVideo() {
        guard let id = StudyVideo.videoID(from: link) else { return }
        model.settings.videos.removeAll { $0.id == id }
        model.settings.videos.append(StudyVideo(id: id, title: title.isEmpty ? "Study video" : title))
        link = ""; title = ""
    }

    private func section<C: View>(_ name: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.headline).padding(.bottom, 2)
            content()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ name: String, remove: @escaping () -> Void) -> some View {
        HStack { Text(name); Spacer(); IconButton(symbol: "minus.circle", label: "Remove \(name)", action: remove) }
    }
}
