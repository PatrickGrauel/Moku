import XCTest
@testable import ThorCore

final class CoreTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    func session(blocked: Int = 0) -> Session { Session(target: "40 Air Law", start: t0, minutes: 50, blockedAttempts: blocked) }
    func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    func testClockAndDeadline() {
        XCTAssertEqual(Pace.clock(session().remaining(at: t0)), "50:00")
        XCTAssertEqual(Pace.clock(3661), "1:01:01")
        XCTAssertEqual(session().remaining(at: at(80)), 0)
        XCTAssertFalse(session().isOver(at: at(49.9)))
        XCTAssertTrue(session().isOver(at: at(50)))
    }
    func testUrgencyAndBlink() {
        let s = session()
        XCTAssertEqual(Pace.urgency(s, at: at(10)), .calm)
        XCTAssertEqual(Pace.urgency(s, at: at(40)), .soon)
        XCTAssertEqual(Pace.urgency(s, at: at(46)), .critical)
        XCTAssertFalse(Pace.shouldBlink(s, at: t0))
        XCTAssertEqual(Pace.checkpoint(s, at: at(25).addingTimeInterval(3)), 50)
        XCTAssertFalse(Pace.shouldBlink(s, at: at(26)))
        XCTAssertTrue(Pace.shouldBlink(s, at: at(49.5)))
    }
    func testGrowthRewardsFocusAndNeverShrinks() {
        let hit = Record(session: session(), end: at(50), outcome: .hit)
        XCTAssertEqual(hit.growth, 25)
        XCTAssertLessThan(Record(session: session(blocked: 4), end: at(50), outcome: .hit).growth, hit.growth)
        XCTAssertLessThan(Record(session: session(), end: at(50), outcome: .missed).growth, hit.growth)
        XCTAssertLessThan(Record(session: session(), end: at(1), outcome: .hit).growth, 2)
        XCTAssertEqual(Record(session: session(blocked: 99), end: t0, outcome: .abandoned).growth, 1)
    }
    func testTreeOnlyGrows() {
        let r = Outcome.allCases.map { Record(session: session(blocked: 9), end: at(5), outcome: $0) }
        var last = 0.0
        for i in 1...r.count { let s = Stats(Array(r.prefix(i))).treeSize; XCTAssertGreaterThan(s, last); last = s }
        XCTAssertEqual(Stats([]).stage, "Seed")
    }
    func testGrowthPlaysFromBeforeToAfter() {
        let r = Record(session: session(), end: at(50), outcome: .hit)
        let g = Growth(before: Stats([]), after: Stats([r]), record: r, taskID: nil, at: at(50))
        XCTAssertEqual(g.before, 0); XCTAssertGreaterThan(g.after, 0); XCTAssertEqual(g.minutesToday, 50)
        XCTAssertEqual(g.progress(at: at(50)), 0); XCTAssertEqual(g.glow(at: at(50)), 1)
        var last = 0.0
        for i in 1...50 { let p = g.progress(at: at(50).addingTimeInterval(Double(i) / 10)); XCTAssertGreaterThanOrEqual(p, last); last = p }
        XCTAssertEqual(last, 1); XCTAssertEqual(g.glow(at: at(51)), 0); XCTAssertTrue(g.isOver(at: at(51)))
    }
    func testSeasonsFollowTheMonth() {
        let c = Calendar(identifier: .gregorian)
        let all = [1, 2, 3, 5, 6, 8, 9, 11, 12].map { Season(c.date(from: DateComponents(year: 2026, month: $0, day: 15))!, calendar: c) }
        XCTAssertEqual(all, [.winter, .winter, .spring, .spring, .summer, .summer, .autumn, .autumn, .winter])
    }
    func testAllowlist() {
        var s = Settings.standard
        s.allowed += [AllowedApp(id: "com.spotify.client", name: "Spotify"), AllowedApp(id: "com.anthropic.claudefordesktop", name: "Claude")]
        for id in ["com.spotify.client", "com.anthropic.claudefordesktop", "com.apple.finder"] { XCTAssertTrue(s.allows(id)) }
        for id in ["app.zen-browser.zen", "com.google.Chrome", "com.apple.Safari", "net.whatsapp.WhatsApp"] { XCTAssertFalse(s.allows(id)) }
    }
    func testVideoLinks() {
        for u in ["https://www.youtube.com/watch?v=abcdefghijk&t=30s", "youtu.be/abcdefghijk?si=x",
                  "https://m.youtube.com/live/abcdefghijk"] { XCTAssertEqual(StudyVideo.videoID(from: u), "abcdefghijk") }
        for u in ["https://www.youtube.com/", "https://youtube.com/@channel", "https://evil-youtube.com/watch?v=abcdefghijk",
                  "https://youtube.com/watch?v=\");alert(1)", ""] { XCTAssertNil(StudyVideo.videoID(from: u), u) }
    }
    func testStoreRoundTripAndCorruptFile() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = try Store(folder: dir)
        try store.save(session()); XCTAssertEqual(store.session(), session())
        try store.save(nil as Session?); XCTAssertNil(store.session())
        try Data("oops".utf8).write(to: dir.appendingPathComponent("history.json"))
        XCTAssertEqual(store.records(), [])
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertTrue(files.contains { $0.hasPrefix("history-unreadable") })
    }
    func testTaskParsing() {
        let a = StudyTask.parse("- Mock exam POF 75m", defaultMinutes: 50)
        XCTAssertEqual(a?.title, "Mock exam POF"); XCTAssertEqual(a?.minutes, 75)
        let b = StudyTask.parse("Annex 14", defaultMinutes: 50)
        XCTAssertEqual(b?.title, "Annex 14"); XCTAssertEqual(b?.minutes, 50)
        XCTAssertNil(StudyTask.parse("   ", defaultMinutes: 50))
        XCTAssertEqual(StudyTask.parse("Long 900 min", defaultMinutes: 50)?.minutes, 180)
    }
    func testPlanTotalsAndCarryOver() {
        var p = Plan(tasks: [StudyTask(title: "A", minutes: 60), StudyTask(title: "B", minutes: 25)])
        XCTAssertEqual(p.finish(startingAt: t0), at(85))
        p.update(p.tasks[0].id) { $0.doneAt = t0 }
        XCTAssertEqual(p.minutesLeft, 25); XCTAssertEqual(p.doneCount, 1)
        p.clearFinished(before: t0); XCTAssertEqual(p.tasks.count, 2)
        p.clearFinished(before: t0.addingTimeInterval(86400 * 2)); XCTAssertEqual(p.tasks.map(\.title), ["B"])
        XCTAssertEqual(Plan.duration(255), "4 h 15 min")
    }
    func testOldSessionFileStillLoads() throws {
        let old = #"{"target":"x","start":0,"deadline":60,"blockedAttempts":1}"#
        XCTAssertNil(try JSONDecoder().decode(Session.self, from: Data(old.utf8)).taskID)
    }
    func testRedBoxSetting() throws {
        let old = #"{"allowed":[],"videos":[],"lastMinutes":50}"#
        var s = try JSONDecoder().decode(Settings.self, from: Data(old.utf8))
        XCTAssertTrue(s.alwaysBoxed)
        XCTAssertEqual(s.theme, .auto)
        s.theme = .glass
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s)).theme, .glass)
        s.alwaysBoxed = false
        XCTAssertFalse(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s)).alwaysBoxed)
    }
    func testTimelineShowsWhatFilledTheGap() {
        // 15 min focus, 10 min gap (6 chess, 4 idle), back to work for 5 so far.
        var first = session(); first.slips = [Slip(date: at(5), app: "Zen")]
        let r = Record(session: first, end: at(15), outcome: .partly)
        let log = ActivityLog(spans: [ActivitySpan(app: "Mail", isStudyApp: false, start: at(-20), end: at(-5)),
                                      ActivitySpan(app: "Chess", isStudyApp: false, start: at(14), end: at(21))])
        let running = Session(target: "Performance", start: at(25), minutes: 50)
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        let d = DayTimeline(day: t0, records: [r], session: running, activity: log, now: at(30), calendar: utc)
        XCTAssertEqual(d.blocks.map(\.isSession), [true, false, true])
        XCTAssertEqual(d.seconds(.focus), 20 * 60); XCTAssertEqual(d.seconds(.other), 6 * 60); XCTAssertEqual(d.seconds(.idle), 4 * 60)
        XCTAssertEqual(d.blocks[1].totals.map(\.name), ["Chess", "Idle"])
        XCTAssertEqual(d.blocks[0].slips.count, 1)
        XCTAssertEqual(d.start, t0); XCTAssertEqual(d.end, at(30))
    }
    func testTimelineEndsWhenTheStudyDayIsOver() {
        let r = Record(session: session(), end: at(50), outcome: .hit)
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!
        func end(_ m: Double) -> Date? { DayTimeline(day: t0, records: [r], session: nil, activity: ActivityLog(), now: at(m), calendar: utc).end }
        XCTAssertEqual(end(80), at(80)); XCTAssertEqual(end(200), at(50))
        XCTAssertTrue(DayTimeline(day: t0, records: [], session: nil, activity: ActivityLog(), now: t0, calendar: utc).isEmpty)
    }
    func testWeekAddsUpItsDays() {
        // t0 is a Friday, 08:00 UTC. Weeks start on Monday here.
        var utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "UTC")!; utc.firstWeekday = 2
        func record(_ day: Double, _ hour: Double, slips: [String] = [], blocked: Int? = nil) -> Record {
            let start = t0.addingTimeInterval((day * 24 + hour) * 3600)
            var s = Session(target: "A", start: start, minutes: 50, blockedAttempts: blocked ?? slips.count)
            s.slips = slips.isEmpty ? nil : slips.map { Slip(date: start, app: $0) }
            return Record(session: s, end: s.deadline, outcome: .hit)
        }
        let records = [record(-8, 0), record(-7, 0), record(-7, 3), // last week: Thursday, Friday, Friday later on
                       record(-1, 0, slips: ["WhatsApp", "Zen"]), record(-1, 1, slips: ["WhatsApp"]), record(0, 0, blocked: 2)]
        let gap = t0.addingTimeInterval(-24 * 3600 + 50 * 60)
        let log = ActivityLog(spans: [ActivitySpan(app: "Mail", isStudyApp: false, start: gap, end: gap.addingTimeInterval(240)),
                                      ActivitySpan(app: "Claude", isStudyApp: true, start: gap.addingTimeInterval(240), end: gap.addingTimeInterval(600))])
        let w = WeekSummary(containing: t0, records: records, activity: log, now: at(60), calendar: utc)
        XCTAssertEqual(w.days.map(\.sessions), [0, 0, 0, 2, 1, 0, 0]); XCTAssertEqual(w.focus, 150 * 60)
        XCTAssertEqual(w.best?.date, w.days[3].date)
        XCTAssertEqual(w.pulls.map(\.app), [WeekSummary.unnamed, "WhatsApp", "Zen"]); XCTAssertEqual(w.pulls.map(\.count), [2, 2, 1])
        XCTAssertEqual(w.apps, [WeekSummary.App(name: "Mail", seconds: 240)])
        XCTAssertEqual(w.previousFocus, 100 * 60) // the later Friday session hadn't happened by this point
        let last = WeekSummary(containing: t0.addingTimeInterval(-7 * 86400), records: records, activity: log, now: at(60), calendar: utc)
        XCTAssertEqual(last.focus, 150 * 60); XCTAssertNil(last.previousFocus); XCTAssertTrue(last.pulls.isEmpty)
    }
    func testActivitySamplesMergeAndLeaveIdleGaps() {
        var log = ActivityLog()
        for s in stride(from: 0.0, through: 60, by: 5) { log.sample(app: "Zen", isStudyApp: false, at: t0.addingTimeInterval(s)) }
        log.sample(app: "Claude", isStudyApp: true, at: t0.addingTimeInterval(65))
        XCTAssertEqual(log.spans.count, 2); XCTAssertEqual(log.spans[0].end, t0.addingTimeInterval(65))
        log.sample(app: "Claude", isStudyApp: true, at: t0.addingTimeInterval(600))
        XCTAssertEqual(log.spans.count, 3)
    }
    func testMoveTask() {
        var p = Plan(tasks: ["A", "B", "C"].map { StudyTask(title: $0, minutes: 25) })
        p.move(p.tasks[0].id, to: 2); XCTAssertEqual(p.tasks.map(\.title), ["B", "C", "A"])
        p.move(p.tasks[2].id, to: -4); XCTAssertEqual(p.tasks.map(\.title), ["A", "B", "C"])
        p.move(p.tasks[1].id, to: 99); XCTAssertEqual(p.tasks.map(\.title), ["A", "C", "B"])
    }
    func testNewUsersStartNeutralAndOldFilesKeepTheirSite() throws {
        let new = Settings.standard
        XCTAssertEqual(new.allowed.map(\.name), ["Preview", "Calculator"])
        XCTAssertTrue(new.videos.isEmpty); XCTAssertTrue(new.sites.isEmpty)
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(new)), new)
        // Saved before sites were stored.
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"allowed":[{"id":"a.b","name":"B"}],"videos":[],"lastMinutes":50}"#.utf8))
        XCTAssertEqual(old.sites, ["atplquestions.com"]); XCTAssertEqual(old.allowed.map(\.name), ["B"])
    }
    func testIconColorIsKeptAndOldFilesStayAutomatic() throws {
        let old = try JSONDecoder().decode(Settings.self, from: Data(#"{"allowed":[],"videos":[],"lastMinutes":50}"#.utf8))
        XCTAssertEqual(old.iconColor, .auto); XCTAssertEqual(Settings.standard.iconColor, .auto)
        for c in IconColor.allCases {
            var s = old
            s.iconColor = c
            XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(s)).iconColor, c)
        }
    }
    func testPages() {
        var s = Settings.standard
        s.sites = ["atplquestions.com"]; s.videos = [StudyVideo(id: "zR__MlCbZAQ", title: "Study")]
        for ok in ["https://app.atplquestions.com/quiz?id=3", "http://atplquestions.com", "about:newtab", "file:///a.pdf",
                   "https://www.youtube.com/watch?v=zR__MlCbZAQ&t=60s", "https://youtu.be/zR__MlCbZAQ"] { XCTAssertTrue(s.allowsPage(ok), ok) }
        for no in ["https://www.youtube.com/", "https://www.youtube.com/watch?v=abcdefghijk", "https://www.chess.com/play",
                   "https://notatplquestions.com", "https://atplquestions.com.evil.net", "https://x.com/?u=atplquestions.com"] { XCTAssertFalse(s.allowsPage(no), no) }
        XCTAssertEqual(Sites.host(from: " https://www.EASA.europa.eu/x "), "easa.europa.eu")
        XCTAssertFalse(Sites.canAllow("youtube.com")); XCTAssertFalse(Sites.canAllow("hello")); XCTAssertTrue(Sites.canAllow("claude.ai"))
    }
}
