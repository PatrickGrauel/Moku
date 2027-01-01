import XCTest
import ThorCore
@testable import Thor

@MainActor
final class FlowTests: XCTestCase {
    private func model(_ dir: URL) throws -> AppModel { AppModel(store: try Store(folder: dir)) }
    private var dir: URL!
    override func setUp() { dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testFinishingChecksOffTheTaskAndSurvivesRelaunch() throws {
        var m = try model(dir)
        XCTAssertTrue(m.addTask("Mock exam 75m")); XCTAssertTrue(m.addTask("Sheet 25m"))
        m.start(m.plan.tasks[0])
        XCTAssertEqual(m.phase, .running); XCTAssertEqual(m.nextTask?.title, "Sheet")
        m = try model(dir) // relaunch mid-session
        XCTAssertEqual(m.phase, .running); XCTAssertEqual(m.session?.duration, 75 * 60)
        m.finishEarly(); XCTAssertEqual(m.phase, .review)
        m.complete(.hit); XCTAssertEqual(m.phase, .idle)
        m = try model(dir)
        XCTAssertEqual(m.plan.open.map(\.title), ["Sheet"]); XCTAssertEqual(m.records.count, 1)
    }
    func testParkedThoughtsSurviveAndCanBecomeTasks() throws {
        var m = try model(dir)
        m.park("  "); XCTAssertTrue(m.notes.isEmpty)
        m.park("Call the flight school 15m"); m.park("Buy milk")
        m = try model(dir); XCTAssertEqual(m.notes.count, 2)
        m.addToToday(m.notes[0])
        XCTAssertEqual(m.plan.open.first?.minutes, 15); XCTAssertEqual(m.notes.map(\.text), ["Buy milk"])
    }
    func testEditRemoveAndUndo() throws {
        var m = try model(dir); for t in ["A 25m", "B 50m", "C 60m"] { _ = m.addTask(t) }
        m.edit(m.plan.tasks[1], to: "Mock exam Performance")
        XCTAssertEqual(m.plan.tasks[1].title, "Mock exam Performance"); XCTAssertEqual(m.plan.tasks[1].minutes, 50)
        m.edit(m.plan.tasks[1], to: "Performance 75m"); XCTAssertEqual(m.plan.tasks[1].minutes, 75)
        m.edit(m.plan.tasks[1], to: "  "); XCTAssertEqual(m.plan.tasks[1].title, "Performance")
        m.delete(m.plan.tasks[1]); XCTAssertEqual(m.plan.tasks.map(\.title), ["A", "C"])
        m.undoDelete(); XCTAssertEqual(m.plan.tasks.map(\.title), ["A", "Performance", "C"])
        m.delete(m.plan.tasks[0]); m = try model(dir)
        XCTAssertEqual(m.plan.tasks.map(\.title), ["Performance", "C"])
    }
    func testUnfinishedTaskStaysOpen() throws {
        let m = try model(dir); _ = m.addTask("A")
        m.start(m.plan.tasks[0]); m.finishEarly(); m.complete(.partly)
        XCTAssertEqual(m.plan.open.count, 1)
    }
    func testStoppingNeedsTheWaitAndAReason() throws {
        let m = try model(dir); _ = m.addTask("A"); m.start(m.plan.tasks[0])
        m.abandon(reason: "a perfectly good reason"); XCTAssertEqual(m.phase, .running)
        m.requestExit(); m.abandon(reason: "a perfectly good reason"); XCTAssertEqual(m.phase, .running)
    }
    func testFinishingShowsGrowthUntilTheNextStart() throws {
        let m = try model(dir); _ = m.addTask("A 25m"); _ = m.addTask("B 25m")
        let first = m.plan.tasks[0]
        m.start(first); m.finishEarly(); XCTAssertNil(m.growth)
        m.complete(.partly)
        XCTAssertEqual(m.phase, .idle)
        XCTAssertEqual(m.growth?.before, 0); XCTAssertEqual(m.growth?.after, m.stats.treeSize)
        XCTAssertEqual(m.growth?.finished, false); XCTAssertEqual(m.growth?.taskID, first.id)
        m.start(m.plan.tasks[1]); XCTAssertNil(m.growth)
        m.finishEarly(); m.complete(.hit); XCTAssertEqual(m.growth?.finished, true)
        m.dismissGrowth(); XCTAssertNil(m.growth)
    }
    func testNoGrowthWhileTheSessionStillRuns() throws {
        let m = try model(dir); _ = m.addTask("A"); m.start(m.plan.tasks[0])
        m.finishEarly(); m.resumeSession(); m.complete(.hit)
        XCTAssertEqual(m.phase, .running); XCTAssertNil(m.growth)
    }
    func testInstalledAppsAreFoundOnceWithPlainNames() {
        let apps = InstalledApps.all()
        XCTAssertTrue(apps.contains { $0.id == "com.apple.calculator" })
        XCTAssertTrue(apps.contains { $0.id == "com.apple.ActivityMonitor" }, "Apps in Utilities are missing")
        XCTAssertEqual(Set(apps.map(\.id)).count, apps.count)
        XCTAssertFalse(apps.contains { $0.name.hasSuffix(".app") })
    }
}
