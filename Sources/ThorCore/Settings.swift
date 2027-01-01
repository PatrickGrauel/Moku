import Foundation

public struct AllowedApp: Codable, Equatable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

public struct StudyVideo: Codable, Equatable, Identifiable, Hashable {
    public var id: String
    public var title: String
    public init(id: String, title: String) { self.id = id; self.title = title }

    /// Extracts the video ID from a YouTube link. Channels, playlists and other sites return nil.
    public static func videoID(from text: String) -> String? {
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.contains("://") { raw = "https://" + raw }
        guard let c = URLComponents(string: raw), let host = c.host?.lowercased() else { return nil }
        let parts = c.path.split(separator: "/").map(String.init)
        var id: String?
        if host == "youtu.be" {
            id = parts.first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            if parts.first == "watch" {
                id = c.queryItems?.first { $0.name == "v" }?.value
            } else if parts.count >= 2, ["live", "embed", "shorts"].contains(parts[0]) {
                id = parts[1]
            }
        }
        guard let id, id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil else { return nil }
        return id
    }
}

public enum Theme: String, Codable, CaseIterable {
    case auto, white, black, glass
    public var name: String { rawValue.capitalized }
}

/// The menu bar icon's colour. Auto lets macOS pick black or white to suit the menu bar.
public enum IconColor: String, Codable, CaseIterable {
    case auto, white, black, red, yellow
    public var name: String { rawValue.capitalized }
}

public struct Settings: Codable, Equatable {
    public var allowed: [AllowedApp]
    public var videos: [StudyVideo]
    public var examDate: Date?
    public var lastMinutes: Int
    /// nil in files saved before this setting existed; treated as on.
    private var redBox: Bool?
    private var allowedSites: [String]?
    /// Hosts allowed in a browser that Thor can read tab by tab.
    /// Files saved before sites could be edited have none stored and keep the one that was built in then.
    public var sites: [String] {
        get { allowedSites ?? ["atplquestions.com"] }
        set { allowedSites = newValue }
    }
    private var recordApps: Bool?
    /// Whether app names are noted between sessions for the timeline.
    public var recordsApps: Bool {
        get { recordApps ?? true }
        set { recordApps = newValue }
    }
    private var look: Theme?
    /// nil in older files; Auto follows the Mac's appearance.
    public var theme: Theme {
        get { look ?? .auto }
        set { look = newValue }
    }
    private var icon: IconColor?
    /// nil in older files, which keep the automatic colour.
    public var iconColor: IconColor {
        get { icon ?? .auto }
        set { icon = newValue }
    }
    /// Red box around the menu bar time for the whole session, instead of only when it blinks.
    public var alwaysBoxed: Bool {
        get { redBox ?? true }
        set { redBox = newValue }
    }

    public init(allowed: [AllowedApp], videos: [StudyVideo], examDate: Date?, lastMinutes: Int) {
        self.allowed = allowed
        self.videos = videos
        self.examDate = examDate
        self.lastMinutes = lastMinutes
    }

    /// What a new user starts with: nothing personal, only two tools every Mac has.
    public static let standard: Settings = {
        var s = Settings(allowed: [AllowedApp(id: "com.apple.Preview", name: "Preview"), AllowedApp(id: "com.apple.calculator", name: "Calculator")],
                         videos: [], examDate: nil, lastMinutes: 50)
        s.sites = []
        return s
    }()

    /// Always usable, so a session can never lock you out of the Mac itself.
    static let system: Set<String> = [
        "com.apple.finder", "com.apple.dock", "com.apple.loginwindow", "com.apple.systempreferences",
        "com.apple.SecurityAgent", "com.apple.ActivityMonitor", "com.apple.UserNotificationCenter",
        "com.apple.ScreenSaver.Engine",
    ]

    public func allows(_ bundleID: String?) -> Bool {
        guard let bundleID else { return true } // unbundled helpers have no identity to judge
        return Self.system.contains(bundleID) || allowed.contains { $0.id == bundleID }
    }

    public func daysToExam(from now: Date, calendar: Calendar = .current) -> Int? {
        guard let examDate else { return nil }
        let d = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                        to: calendar.startOfDay(for: examDate)).day
        return d.flatMap { $0 >= 0 ? $0 : nil }
    }
}
