import AppKit
import SwiftUI
import ThorCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var model: AppModel!
    private var blocker: Blocker!
    private let video = VideoWindow()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var popoverClosedAt = Date.distantPast
    /// An invisible window under the menu bar item that the popover hangs from. Attached to the item
    /// itself, macOS draws a pill around it while the popover is open, which frames the red box.
    private lazy var anchor: NSPanel = {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = NSView()
        return p
    }()
    private let menuBarImages = Dictionary(uniqueKeysWithValues: IconColor.allCases.map { ($0, KiMark.menuBarImage($0.nsColor)) })
    private var drift: DriftController!
    private var timer: Timer?
    private var blinkOn = false
    private var lastPhase = AppModel.Phase.idle
    private var clearedFor: Date?
    private var lastSample = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        let env = ProcessInfo.processInfo.environment
        // The app was called Thor before; its data stays where it is.
        var folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Thor")
        #if DEBUG
        if let dir = env["THOR_DATA_DIR"] { folder = URL(fileURLWithPath: dir) }
        #endif
        do { model = AppModel(store: try Store(folder: folder)) }
        catch {
            let alert = NSAlert(error: error)
            alert.runModal()
            NSApp.terminate(nil)
            return
        }
        blocker = Blocker(model: model)
        drift = DriftController(model: model)
        blocker.onBlock = { [weak self] name in
            self?.popover.performClose(nil)
            self?.drift.show(app: name)
        }
        blocker.onAllowed = { [weak self] in
            if self?.drift.isShown == true { self?.drift.allowedAppActivated() }
        }
        drift.onClose = { [weak self] in self?.blocker.driftClosed() }
        blocker.isDrifting = { [weak self] in self?.drift.isShown ?? false }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.sendAction(on: .leftMouseDown)
        (item.button?.cell as? NSButtonCell)?.highlightsBy = []
        popover.behavior = .transient
        popover.delegate = self
        let host = NSHostingController(rootView: RootView(model: model) { [weak self] v in
            self?.popover.performClose(nil)
            self?.video.show(v)
        })
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host

        let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        tick()
        #if DEBUG
        if let out = env["THOR_DRIFT"] { snapshotDrift(to: URL(fileURLWithPath: out)) }
        if let out = env["THOR_SNAPSHOT"] { snapshot(to: URL(fileURLWithPath: out)) }
        if let out = env["THOR_VIDEO_TEST"] { testVideo(to: URL(fileURLWithPath: out)) }
        #endif
    }

    /// Quitting is blocked mid-session, but never the Mac's own logout or shutdown.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model != nil, model.phase == .running else { return .terminateNow }
        let reason = NSAppleEventManager.shared().currentAppleEvent?.attributeDescriptor(forKeyword: AEKeyword(kAEQuitReason))
        return reason == nil ? .terminateCancel : .terminateNow
    }

    private func tick() {
        model.tick()
        let phase = model.phase
        if phase != .running && drift.isShown { drift.close() }
        if phase != lastPhase {
            if phase == .review {
                video.close()
                openPopover()
            }
            lastPhase = phase
        }
        if phase == .running {
            // By session, not by phase: the next one can start before a tick has seen the break in between.
            if clearedFor != model.session?.start { clearedFor = model.session?.start; blocker.sessionStarted() }
            blocker.sweep()
        }
        sampleActivity()
        blinkOn.toggle()
        updateTitle(phase)
        let look = model.settings.theme.appearance
        if popover.appearance?.name != look?.name { popover.appearance = look }
    }

    /// Notes the app in front every five seconds. Three minutes without mouse or keyboard count as idle.
    private func sampleActivity() {
        guard Date().timeIntervalSince(lastSample) >= 5 else { return }
        lastSample = Date()
        guard model.shouldRecordActivity, let any = CGEventType(rawValue: ~0),
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: any) < 180,
              let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
              app.processIdentifier != getpid(), let name = app.localizedName else { return }
        model.recordActivity(app: name, isStudyApp: model.settings.allows(app.bundleIdentifier))
    }

    func applicationWillTerminate(_ notification: Notification) { model?.saveActivity() }

    private func updateTitle(_ phase: AppModel.Phase) {
        guard let button = item.button else { return }
        guard let s = model.session, phase != .idle else {
            button.attributedTitle = NSAttributedString(string: "")
            button.image = menuBarImages[model.settings.iconColor]
            return
        }
        button.image = nil
        var text = " " + Pace.clock(s.remaining(at: model.now)) + " "
        if let c = Pace.checkpoint(s, at: model.now) { text = " \(c)% gone, move on \(Pace.clock(s.remaining(at: model.now))) " }
        if phase == .review { text = " Time's up " }
        let color = phase == .review ? NSColor.systemRed : Pace.urgency(s, at: model.now).nsColor
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .semibold), .foregroundColor: color]
        // While blinking, the box flashes on and off. Otherwise it's steady, or absent if switched off.
        // "Time's up" flashes until you answer whether the task is done.
        let blinking = phase == .review || Pace.shouldBlink(s, at: model.now)
        if blinking ? blinkOn : model.settings.alwaysBoxed {
            attrs[.backgroundColor] = NSColor.systemRed
            attrs[.foregroundColor] = NSColor.white
        }
        button.attributedTitle = NSAttributedString(string: text, attributes: attrs)
    }

    @objc private func togglePopover() {
        if popover.isShown { popover.performClose(nil) }
        // The same click may have just closed it by landing outside the popover.
        else if Date().timeIntervalSince(popoverClosedAt) > 0.3 { openPopover() }
    }

    func popoverWillClose(_ notification: Notification) { popoverClosedAt = Date() }
    func popoverWillShow(_ notification: Notification) { model.isPopoverOpen = true }
    func popoverDidClose(_ notification: Notification) {
        anchor.orderOut(nil)
        model.isPopoverOpen = false
        model.dismissGrowth()
    }

    private func openPopover() {
        guard let button = item.button, !popover.isShown else { return }
        if let frame = button.window?.frame, let view = anchor.contentView {
            anchor.setFrame(frame, display: false)
            anchor.orderFrontRegardless()
            popover.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }
        if !popover.isShown { popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY) }
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }
}

#if DEBUG
extension AppDelegate {
    /// Renders the current screen without needing screen-recording permission.
    func snapshot(to url: URL) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            let view = NSHostingView(rootView: RootView(model: model, play: { _ in }, showSettings: ProcessInfo.processInfo.environment["THOR_SETTINGS"] != nil, settingsTab: SettingsTab(rawValue: ProcessInfo.processInfo.environment["THOR_SETTINGS"] ?? "") ?? .allowed, showDay: ProcessInfo.processInfo.environment["THOR_DAY"] != nil).background(Color(nsColor: .windowBackgroundColor)))
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: view.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.contentView = view
            if let look = ProcessInfo.processInfo.environment["THOR_LOOK"] { w.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
            view.layoutSubtreeIfNeeded()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])!.write(to: url)
                self.blinkOn = true
                self.updateTitle(self.model.phase)
                if let b = self.item.button, let r = b.bitmapImageRepForCachingDisplay(in: b.bounds) {
                    b.cacheDisplay(in: b.bounds, to: r)
                    try? r.representation(using: .png, properties: [:])!.write(to: url.deletingPathExtension().appendingPathExtension("bar.png"))
                    print("BAR", b.attributedTitle.string, b.bounds.size)
                }
                exit(0)
            }
        }
    }

    /// Draws the drift screen into a file; no window is ever shown.
    func snapshotDrift(to url: URL) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            let view = NSHostingView(rootView: DriftView(model: model, app: "Zen", showsControls: true) {})
            view.frame = NSRect(x: 0, y: 0, width: 1470, height: 920)
            let w = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
            w.isReleasedWhenClosed = false
            w.appearance = model.settings.theme.appearance
            w.contentView = view
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)!
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])!.write(to: url)
                exit(0)
            }
        }
    }

    /// Plays the first allowed video muted, then records player state and a picture.
    func testVideo(to url: URL) {
        guard let v = model.settings.videos.first else { exit(2) }
        video.show(v)
        for delay in [1.0, 2, 3, 4] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.video.web?.evaluateJavaScript("player.mute()") }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 14) {
            let js = "JSON.stringify({state:window.thorState,id:player.getVideoData().video_id,title:player.getVideoData().title,time:player.getCurrentTime()})"
            self.video.web?.evaluateJavaScript(js) { value, error in
                print("VIDEO", value ?? "nil", error?.localizedDescription ?? "")
                self.video.web?.takeSnapshot(with: nil) { image, _ in
                    if let t = image?.tiffRepresentation, let r = NSBitmapImageRep(data: t) {
                        try? r.representation(using: .png, properties: [:])!.write(to: url)
                    }
                    exit(0)
                }
            }
        }
    }
}
#endif
