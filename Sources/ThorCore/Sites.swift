import Foundation

public enum Sites {
    /// "https://app.atplquestions.com/x" or "atplquestions.com" becomes a plain host. Nil if it isn't a website.
    public static func host(from text: String) -> String? {
        var raw = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !raw.contains("://") { raw = "https://" + raw }
        guard let u = URLComponents(string: raw), u.scheme == "https" || u.scheme == "http",
              var host = u.host, host.contains("."), !host.contains(" ") else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    static func isYouTube(_ host: String) -> Bool {
        host == "youtu.be" || host == "youtube.com" || host.hasSuffix(".youtube.com")
    }

    /// YouTube is allowed per video, so it can't be added as a whole site.
    public static func canAllow(_ text: String) -> Bool { host(from: text).map { !isYouTube($0) } ?? false }
}

extension Settings {
    /// Websites, including their subdomains, and single study videos. Blank tabs and local files always pass.
    public func allowsPage(_ address: String) -> Bool {
        guard let scheme = URLComponents(string: address)?.scheme?.lowercased(), ["http", "https"].contains(scheme) else { return true }
        guard let host = Sites.host(from: address) else { return false }
        if Sites.isYouTube(host) {
            guard let id = StudyVideo.videoID(from: address) else { return false }
            return videos.contains { $0.id == id }
        }
        return sites.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}
