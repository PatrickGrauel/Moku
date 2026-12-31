import AppKit
import ThorCore

@MainActor
final class AppModel: ObservableObject {
    enum Phase: Equatable { case idle, running, review }

    @Published private(set) var session: Session?
    @Published private(set) var records: [Record]
    @Published var settings: Settings { didSet { attempt { try store.save(settings) } } }
    @Published var plan: Plan { didSet { if plan != oldValue { attempt { try store.save(plan) } } } }
    @Published var notes: [Note] { didSet { if notes != oldValue { attempt { try store.save(notes) } } } }
    @Published private(set) var activity: ActivityLog
    private var activitySavedAt = Date.distantPast
    /// Whether macOS lets Thor see which tab is open.
    @Published private(set) var canReadTabs = TabReader.hasPermission
    @Published var deleted: (task: StudyTask, index: Int)?
    @Published private(set) var now = Date()
    @Published private(set) var finishedEarly: Date?
    @Published private(set) var exitUnlocksAt: Date?
    /// The session just reviewed, while its growth is on screen.
    @Published private(set) var growth: Growth?
    @Published var isPopoverOpen = false
    @Published var storageError: String?

    let store: Store
    static let exitDelay: TimeInterval = 60
    static let minimumReason = 10

    init(store: Store) {
        self.store = store
        settings = store.settings()
        records = store.records()
        plan = store.plan()
        notes = store.notes()
        activity = store.activity()
        session = store.session()
    }

    var phase: Phase {
        guard let session else { return .idle }
        return finishedEarly != nil || session.isOver(at: now) ? .review : .running
    }
    var stats: Stats { Stats(records) }
    var exitSecondsLeft: Int? { exitUnlocksAt.map { max(0, Int($0.timeIntervalSince(now).rounded(.up))) } }

    func tick() {
        now = Date()
        let access = TabReader.hasPermission
        if access != canReadTabs { canReadTabs = access }
        if phase != .running { exitUnlocksAt = nil }
        if phase == .idle { plan.clearFinished(before: now) }
    }

    func start(_ task: StudyTask) {
        guard session == nil, !task.isDone else { return }
        deleted = nil
        growth = nil
        now = Date()
        saveActivity()
        session = Session(target: task.title, start: now, minutes: task.minutes, taskID: task.id)
        saveSession()
    }

    func addTask(_ text: String) -> Bool {
        guard let task = StudyTask.parse(text, defaultMinutes: settings.lastMinutes) else { return false }
        plan.tasks.append(task)
        return true
    }

    func park(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { notes.append(Note(text)) }
    }

    func addToToday(_ note: Note) {
        if addTask(note.text) { notes.removeAll { $0.id == note.id } }
    }

    /// Accepts the same text as adding: "Mock exam 75m" also changes the time.
    func edit(_ task: StudyTask, to text: String) {
        guard let new = StudyTask.parse(text, defaultMinutes: task.minutes) else { return }
        plan.update(task.id) { $0.title = new.title; $0.minutes = new.minutes }
    }

    func delete(_ task: StudyTask) {
        guard let i = plan.tasks.firstIndex(where: { $0.id == task.id }) else { return }
        deleted = (plan.tasks.remove(at: i), i)
    }

    func undoDelete() {
        guard let (task, i) = deleted else { return }
        plan.tasks.insert(task, at: min(i, plan.tasks.count))
        deleted = nil
    }

    func toggleDone(_ task: StudyTask) {
        plan.update(task.id) { $0.doneAt = $0.isDone ? nil : Date() }
    }

    /// The task after the one in progress.
    var nextTask: StudyTask? { plan.open.first { $0.id != session?.taskID } }

    func timeline(for day: Date) -> DayTimeline {
        DayTimeline(day: day, records: records, session: session, activity: activity, now: now)
    }

    func week(containing day: Date) -> WeekSummary {
        WeekSummary(containing: day, records: records, activity: activity, now: now)
    }

    /// Only between sessions, only after the day's first one, and not once the study day is over.
    var shouldRecordActivity: Bool {
        guard settings.recordsApps, phase != .running else { return false }
        let ends = records.suffix(20).map { $0.start.addingTimeInterval($0.focusedMinutes * 60) } + (session.map { [$0.deadline] } ?? [])
        guard let last = ends.max(), Calendar.current.isDate(last, inSameDayAs: now) else { return false }
        return now.timeIntervalSince(last) <= DayTimeline.dayEndsAfter
    }

    func recordActivity(app: String, isStudyApp: Bool) {
        activity.sample(app: app, isStudyApp: isStudyApp, at: now)
        if now.timeIntervalSince(activitySavedAt) > 60 { saveActivity() }
    }

    func saveActivity() {
        activitySavedAt = now
        attempt { try store.save(activity) }
    }

    func clearActivity() { activity = ActivityLog(); saveActivity() }

    func countBlockedAttempt(app: String) {
        session?.blockedAttempts += 1
        session?.slips = (session?.slips ?? []) + [Slip(date: Date(), app: app)]
        saveSession()
    }

    func finishEarly() { finishedEarly = Date() }
    func resumeSession() { finishedEarly = nil }
    func requestExit() { exitUnlocksAt = Date().addingTimeInterval(Self.exitDelay) }
    func cancelExit() { exitUnlocksAt = nil }

    func abandon(reason: String) {
        guard exitSecondsLeft == 0, reason.trimmingCharacters(in: .whitespacesAndNewlines).count >= Self.minimumReason else { return }
        close(.abandoned, end: Date(), reason: reason)
    }

    func complete(_ outcome: Outcome) {
        guard phase == .review else { return }
        let before = stats, taskID = session?.taskID
        close(outcome, end: finishedEarly ?? Date())
        if let record = records.last { growth = Growth(before: before, after: stats, record: record, taskID: taskID, at: Date()) }
    }

    func dismissGrowth() { growth = nil }

    private func close(_ outcome: Outcome, end: Date, reason: String? = nil) {
        guard let s = session else { return }
        records.append(Record(session: s, end: end, outcome: outcome, exitReason: reason))
        attempt { try store.save(records) }
        plan.update(s.taskID) {
            $0.focusedMinutes += s.elapsed(at: end) / 60
            if outcome == .hit { $0.doneAt = Date() }
        }
        session = nil
        finishedEarly = nil
        exitUnlocksAt = nil
        saveSession()
    }

    private func saveSession() { attempt { try store.save(session) } }

    private func attempt(_ work: () throws -> Void) {
        do { try work(); storageError = nil }
        catch { storageError = "Couldn't save: \(error.localizedDescription)" }
    }
}
