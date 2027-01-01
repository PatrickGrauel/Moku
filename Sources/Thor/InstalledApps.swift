import AppKit
import ThorCore

/// Finds apps to offer in Settings, so they don't have to be open to be added.
enum InstalledApps {
    private static let folders = [
        "/Applications", "/System/Applications", "/System/Cryptexes/App/System/Applications",
        NSHomeDirectory() + "/Applications",
    ]

    /// Apps in the usual folders and one level below, such as Utilities. Sorted by name.
    static func all() -> [AllowedApp] {
        let files = FileManager.default
        func contents(_ path: String) -> [String] {
            ((try? files.contentsOfDirectory(atPath: path)) ?? []).filter { !$0.hasPrefix(".") }.map { path + "/" + $0 }
        }
        var found: [String: AllowedApp] = [:]
        for path in folders.flatMap(contents).flatMap({ $0.hasSuffix(".app") ? [$0] : contents($0).filter { $0.hasSuffix(".app") } }) {
            guard let id = Bundle(path: path)?.bundleIdentifier, found[id] == nil else { continue }
            var name = files.displayName(atPath: path)
            if name.hasSuffix(".app") { name.removeLast(4) }
            found[id] = AllowedApp(id: id, name: name)
        }
        return found.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @MainActor static func open() -> [AllowedApp] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { a in a.bundleIdentifier.map { AllowedApp(id: $0, name: a.localizedName ?? $0) } }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    @MainActor static func icon(_ id: String) -> NSImage? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id).map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
}
