import AppKit
import SwiftUI
import ThorCore

/// Covers every screen when a blocked app is opened, until you go back to work.
/// The menu bar stays visible and other allowed apps stay reachable, so it can't trap you.
@MainActor
final class DriftController {
    private let model: AppModel
    private var panels: [NSPanel] = []
    private var shownAt = Date.distantPast

    init(model: AppModel) { self.model = model }

    var onClose: () -> Void = {}
    var isShown: Bool { !panels.isEmpty }

    private final class KeyPanel: NSPanel {
        var onEscape: () -> Void = {}
        override var canBecomeKey: Bool { true }
        override func cancelOperation(_ sender: Any?) { onEscape() }
    }

    func show(app: String) {
        guard !isShown else { return }
        shownAt = Date()
        let mouse = NSEvent.mouseLocation
        let main = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        for screen in NSScreen.screens {
            let isMain = screen == main
            // Non-activating: it takes the keyboard while your study app stays the active app behind it.
            let p = KeyPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isReleasedWhenClosed = false
            p.level = .floating
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.appearance = model.settings.theme.appearance
            p.onEscape = { [weak self] in self?.close() }
            p.contentView = NSHostingView(rootView: DriftView(model: model, app: app, showsControls: isMain) { [weak self] in self?.close() })
            p.setFrame(screen.frame, display: true)
            p.alphaValue = 0
            if isMain { p.makeKeyAndOrderFront(nil) } else { p.orderFrontRegardless() }
            panels.append(p)
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.35
            for p in panels { p.animator().alphaValue = 1 }
        }
    }

    /// Switching to an allowed app yourself also counts as going back.
    /// The first second is ignored because hiding the blocked app activates another one.
    func allowedAppActivated() {
        if Date().timeIntervalSince(shownAt) > 1 { close() }
    }

    func close() {
        let closing = panels
        panels = []
        onClose()
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.2
            for p in closing { p.animator().alphaValue = 0 }
        }, completionHandler: { for p in closing { p.close() } })
    }
}

struct DriftView: View {
    @ObservedObject var model: AppModel
    let app: String
    let showsControls: Bool
    var back: () -> Void
    @State private var thought = ""
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                backdrop
                Canvas { ctx, s in
                    ctx.fill(Path(ellipseIn: CGRect(x: -s.width * 0.35, y: s.height * 0.80, width: s.width * 1.1, height: s.height)), with: .color(.hillBack))
                    ctx.fill(Path(ellipseIn: CGRect(x: -s.width * 0.1, y: s.height * 0.86, width: s.width * 1.5, height: s.height)), with: .color(.hill))
                }
                TreeView(size: model.stats.treeSize)
                    .frame(width: geo.size.height * 0.62, height: geo.size.height * 0.46)
                    .position(x: geo.size.width * 0.5, y: geo.size.height * 0.705)
                if showsControls, let s = model.session {
                    controls(s).frame(width: 440).padding(.top, geo.size.height * 0.10)
                }
            }
        }
        .ignoresSafeArea()
        .environment(\.theme, model.settings.theme)
        .onAppear { focused = true }
    }

    @ViewBuilder private var backdrop: some View {
        if model.settings.theme == .glass { BlurBehind() }
        else { LinearGradient(colors: [.skyTop, .skyBottom], startPoint: .top, endPoint: .bottom) }
    }

    private func controls(_ s: Session) -> some View {
        VStack(spacing: 14) {
            Text("\(app) can wait.").font(.system(size: 40, weight: .bold)).multilineTextAlignment(.center)
            Text("\(Text(Pace.clock(s.remaining(at: model.now))).fontWeight(.semibold)) left for \(s.target)")
                .font(.title3).monospacedDigit().multilineTextAlignment(.center)
            Button(action: submit) {
                Text(thought.trimmingCharacters(in: .whitespaces).isEmpty ? "Back to work" : "Save and back to work").fontWeight(.semibold)
            }
            .buttonStyle(PrimaryButton()).padding(.top, 8)
            TextField("Something on your mind? Note it for later", text: $thought)
                .field().focused($focused).onSubmit(submit)
        }
        .font(.title3)
    }

    private func submit() {
        model.park(thought)
        back()
    }
}

private struct BlurBehind: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .fullScreenUI
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
