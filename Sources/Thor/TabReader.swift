import AppKit
import ApplicationServices
import ThorCore

/// Reads the address of the visible browser tab through macOS Accessibility.
/// Addresses are only compared with the allowlist, never stored.
@MainActor
final class TabReader {
    /// Browsers judged tab by tab. Any other browser is blocked as a whole.
    static let browsers: Set<String> = ["app.zen-browser.zen"]

    static var hasPermission: Bool { AXIsProcessTrusted() }
    static func askForPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    private let queue = DispatchQueue(label: "thor.tabs", qos: .userInitiated)
    private var busy = false

    /// Calls back on the main queue. Empty if nothing could be read. Skipped while a read is still running.
    func read(_ app: NSRunningApplication, then: @escaping @MainActor ([String]) -> Void) {
        guard !busy else { return }
        busy = true
        let pid = app.processIdentifier
        queue.async {
            let pages = Self.visiblePages(pid: pid)
            DispatchQueue.main.async {
                self.busy = false
                then(pages)
            }
        }
    }

    /// Usually one page; two or more in split view.
    nonisolated static func visiblePages(pid: pid_t) -> [String] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.5)
        guard let window = value(app, kAXFocusedWindowAttribute) else { return [] }
        var budget = 1500
        var pages: [String] = []
        collect(window as! AXUIElement, depth: 0, budget: &budget, into: &pages)
        return pages
    }

    private nonisolated static func value(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }

    private nonisolated static func collect(_ e: AXUIElement, depth: Int, budget: inout Int, into pages: inout [String]) {
        budget -= 1
        guard budget > 0, depth < 20 else { return }
        if value(e, kAXRoleAttribute) as? String == "AXWebArea" {
            // Stop here: anything deeper is an ad or embed inside the page.
            if let u = value(e, kAXURLAttribute) { pages.append((u as? URL)?.absoluteString ?? (u as? String) ?? "") }
            return
        }
        for child in value(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            collect(child, depth: depth + 1, budget: &budget, into: &pages)
        }
    }
}
