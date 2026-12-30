import AppKit
import ThorCore

/// Hides any app that isn't on the allowlist when it comes to the front.
/// It hides rather than quits, so unsaved work is never lost.
@MainActor
final class Blocker {
    private let model: AppModel
    private var observer: NSObjectProtocol?
    private var quietUntil = Date.distantPast
    private var lastAllowed: NSRunningApplication?
    private let tabs = TabReader()
    private var lastTabRead = Date.distantPast
    private var tabGraceUntil = Date.distantPast
    /// Time to switch or close the tab after going back, before the reminder may return.
    static let tabGrace: TimeInterval = 10
    var onBlock: (String) -> Void = { _ in }
    var onAllowed: () -> Void = {}
    /// While the drift screen is up, keep hiding but don't count the same slip twice.
    var isDrifting: () -> Bool = { false }

    init(model: AppModel) {
        self.model = model
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, let app else { return }
                self.check(app)
                if app.processIdentifier != getpid(), !self.isBlocked(app) { self.onAllowed() }
            }
        }
    }

    /// Clear the desk at the start. None of this counts as an attempt.
    func sessionStarted() {
        quietUntil = Date().addingTimeInterval(3)
        for app in NSWorkspace.shared.runningApplications where isBlocked(app) { app.hide() }
    }

    /// Catches anything the activation event missed.
    func sweep() {
        if let app = NSWorkspace.shared.frontmostApplication { check(app) }
    }

    private func isBlocked(_ app: NSRunningApplication) -> Bool {
        guard app.activationPolicy == .regular, app.processIdentifier != getpid() else { return false }
        #if DEBUG
        // Lets a development build test blocking without touching other open apps.
        if let only = ProcessInfo.processInfo.environment["THOR_ONLY_BLOCK"], app.bundleIdentifier != only { return false }
        #endif
        return !model.settings.allows(app.bundleIdentifier) && !isJudgedByTab(app)
    }

    /// A browser that isn't fully allowed, but whose tabs Thor can tell apart.
    private func isJudgedByTab(_ app: NSRunningApplication) -> Bool {
        guard let id = app.bundleIdentifier, TabReader.browsers.contains(id) else { return false }
        return model.canReadTabs && !model.settings.allows(id)
    }

    func driftClosed() { tabGraceUntil = Date().addingTimeInterval(Self.tabGrace) }

    /// Never hides the browser: that would also take away the study tabs.
    private func checkTab(_ app: NSRunningApplication) {
        guard Date().timeIntervalSince(lastTabRead) >= 0.9, Date() > tabGraceUntil, !isDrifting() else { return }
        lastTabRead = Date()
        tabs.read(app) { [weak self] pages in
            guard let self, self.model.phase == .running, !self.isDrifting(), app.isActive, Date() > self.quietUntil,
                  let page = pages.first(where: { !self.model.settings.allowsPage($0) }) else { return }
            self.model.countBlockedAttempt(app: app.localizedName ?? "Browser")
            self.onBlock(Sites.host(from: page) ?? "This tab")
        }
    }

    private func check(_ app: NSRunningApplication) {
        guard model.phase == .running else { return }
        guard isBlocked(app) else {
            if app.processIdentifier != getpid() { lastAllowed = app }
            if isJudgedByTab(app) { checkTab(app) }
            return
        }
        app.hide()
        if let lastAllowed, !lastAllowed.isTerminated { lastAllowed.activate() }
        // One switch can raise several events, and hiding may surface another blocked app.
        guard Date() > quietUntil, !isDrifting() else { return }
        quietUntil = Date().addingTimeInterval(2)
        let name = app.localizedName ?? "That app"
        model.countBlockedAttempt(app: name)
        onBlock(name)
    }
}
