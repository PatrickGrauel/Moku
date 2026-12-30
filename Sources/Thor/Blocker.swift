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

    init(model: AppModel) {
        self.model = model
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { if let app { self?.check(app) } }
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
        guard Date() > quietUntil else { return }
        quietUntil = Date().addingTimeInterval(2)
        model.countBlockedAttempt()
        onBlock(app.localizedName ?? "That app")
    }
}
