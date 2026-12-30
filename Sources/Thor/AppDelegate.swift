import AppKit
import SwiftUI
import ThorCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var model: AppModel!
    private var blocker: Blocker!
    private let video = VideoWindow()
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var banner: NSPanel?
    private var bannerToken = 0
    private var timer: Timer?
    private var blinkOn = false
    private var lastPhase = AppModel.Phase.idle

    func applicationDidFinishLaunching(_ notification: Notification) {
        let env = ProcessInfo.processInfo.environment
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
        blocker.onBlock = { [weak self] name in self?.showBanner(blocked: name) }

        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        popover.behavior = .transient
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
        if phase != lastPhase {
            if phase == .running && lastPhase == .idle { blocker.sessionStarted() }
            if phase == .review { video.close(); openPopover() }
            lastPhase = phase
        }
        if phase == .running { blocker.sweep() }
        blinkOn.toggle()
        updateTitle(phase)
        let look = model.settings.theme.appearance
        if popover.appearance?.name != look?.name { popover.appearance = look }
    }

    private func updateTitle(_ phase: AppModel.Phase) {
        guard let button = item.button else { return }
        guard let s = model.session, phase != .idle else {
            button.attributedTitle = NSAttributedString(string: "")
            button.image = NSImage(systemSymbolName: "bolt.shield", accessibilityDescription: "Thor")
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
        let blinking = phase == .review || Pace.shouldBlink(s, at: model.now)
        if blinking ? blinkOn : model.settings.alwaysBoxed {
            attrs[.backgroundColor] = NSColor.systemRed
            attrs[.foregroundColor] = NSColor.white
        }
        button.attributedTitle = NSAttributedString(string: text, attributes: attrs)
    }

    @objc private func togglePopover() { popover.isShown ? popover.performClose(nil) : openPopover() }

    private func openPopover() {
        guard let button = item.button, !popover.isShown else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        NSApp.activate()
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showBanner(blocked name: String) {
        guard let s = model.session, let screen = NSScreen.main else { return }
        banner?.close()
        let view = NSHostingView(rootView: BannerView(app: name, target: s.target, left: Pace.clock(s.remaining(at: Date()))))
        view.setFrameSize(view.fittingSize)
        let p = NSPanel(contentRect: view.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isReleasedWhenClosed = false
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.ignoresMouseEvents = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.contentView = view
        p.setFrameOrigin(NSPoint(x: screen.visibleFrame.midX - view.frame.width / 2,
                                 y: screen.visibleFrame.maxY - view.frame.height - 24))
        p.orderFrontRegardless()
        banner = p
        bannerToken += 1
        let token = bannerToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.bannerToken == token { self?.banner?.close(); self?.banner = nil }
        }
    }
}

struct BannerView: View {
    let app: String, target: String, left: String
    var body: some View {
        VStack(spacing: 4) {
            Text("\(app) can wait. \(left) left.").font(.title3.bold()).monospacedDigit()
            Text(target).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 24).padding(.vertical, 14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}

#if DEBUG
extension AppDelegate {
    /// Renders the current screen without needing screen-recording permission.
    func snapshot(to url: URL) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            let view = NSHostingView(rootView: RootView(model: model, play: { _ in }, showSettings: ProcessInfo.processInfo.environment["THOR_SETTINGS"] != nil).background(Color(nsColor: .windowBackgroundColor)))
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
