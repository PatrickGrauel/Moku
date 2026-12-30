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
        return !model.settings.allows(app.bundleIdentifier)
    }

    private func check(_ app: NSRunningApplication) {
        guard model.phase == .running else { return }
        guard isBlocked(app) else {
            if app.processIdentifier != getpid() { lastAllowed = app }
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
