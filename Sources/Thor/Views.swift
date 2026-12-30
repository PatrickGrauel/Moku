import SwiftUI
import ThorCore

struct RootView: View {
    @ObservedObject var model: AppModel
    var play: (StudyVideo) -> Void
    @State var showSettings = false
    @State var showDay = false

    var body: some View {
        VStack(spacing: 0) {
            if let e = model.storageError {
                Label(e, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.red).padding(12)
            }
            if !model.canReadTabs && model.phase != .review { TabAccess().padding([.horizontal, .top], 14).padding(.bottom, 4) }
            switch model.phase {
            case .running: RunningView(model: model, play: play).padding(18)
            case .review: ReviewView(model: model).padding(18)
            case .idle:
                if showSettings { SettingsView(model: model) { showSettings = false }.padding(18) }
                else if showDay { DayView(model: model) { showDay = false }.padding(18) }
                else { HomeView(model: model, openSettings: { showSettings = true }, openDay: { showDay = true }) }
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
            Text("Zen is fully blocked until Thor may see which tab is open.")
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
                Text(s.target).font(.title3.bold()).multilineTextAlignment(.center).lineLimit(2)
                CountdownRing(session: s, now: model.now).frame(width: 208, height: 208)
                HStack(spacing: 18) {
                    Label(s.blockedAttempts == 0 ? "No distractions" : "\(s.blockedAttempts) blocked", systemImage: "bolt.shield")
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

struct CountdownRing: View {
    let session: Session, now: Date
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let left = session.remaining(at: now)
        let part = session.duration > 0 ? left / session.duration : 0
        let color = Pace.urgency(session, at: now).ring
        ZStack {
            Circle().stroke(.primary.opacity(0.09), lineWidth: 10)
            Circle().trim(from: 0, to: part)
                .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.5), value: part)
            // Checkpoints where the menu bar blinks.
            ForEach([25, 50, 75], id: \.self) { c in
                Capsule().fill(.primary.opacity(0.35)).frame(width: 2, height: 7).offset(y: -88)
                    .rotationEffect(.degrees(360 - Double(c) * 3.6))
            }
            VStack(spacing: 2) {
                Text(Pace.clock(left)).font(.system(size: 46, weight: .semibold, design: .rounded)).monospacedDigit()
                    .minimumScaleFactor(0.6).lineLimit(1).padding(.horizontal, 24)
                Text("until \(session.deadline.formatted(date: .omitted, time: .shortened))").foregroundStyle(.secondary)
            }
        }
        .padding(5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Pace.clock(left)) left")
    }
}

struct ReviewView: View {
    @ObservedObject var model: AppModel
    var body: some View {
        if let s = model.session {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(model.finishedEarly == nil ? "Time's up" : "Done early").font(.title2.bold())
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
                if let next = model.nextTask {
                    Label("Next: \(next.title), \(Plan.duration(next.minutes))", systemImage: "arrow.turn.down.right")
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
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
                Text("Settings").font(.title2.bold())
                Spacer()
                Button("Done", action: close).buttonStyle(.plain).fontWeight(.semibold).foregroundStyle(Color.leafInk)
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
                } label: { Label("Add an open app", systemImage: "plus").foregroundStyle(Color.leafInk) }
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
                    Button("Delete recorded apps") { model.clearActivity() }.buttonStyle(.plain).foregroundStyle(Color.leafInk)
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
