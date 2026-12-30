import Foundation

/// Plain JSON files in one folder.
public struct Store {
    let folder: URL
    public init(folder: URL) throws {
        self.folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func url(_ name: String) -> URL { folder.appendingPathComponent(name + ".json") }

    /// An unreadable file is moved aside, never silently overwritten.
    private func load<T: Decodable>(_ name: String) -> T? {
        let file = url(name)
        guard let data = try? Data(contentsOf: file) else { return nil }
        if let value = try? JSONDecoder().decode(T.self, from: data) { return value }
        let backup = folder.appendingPathComponent("\(name)-unreadable-\(Int(Date().timeIntervalSince1970)).json")
        try? FileManager.default.moveItem(at: file, to: backup)
        return nil
    }

    private func save<T: Encodable>(_ value: T, _ name: String) throws {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try e.encode(value).write(to: url(name), options: .atomic)
    }

    public func settings() -> Settings { load("settings") ?? .standard }
    public func save(_ s: Settings) throws { try save(s, "settings") }
    public func records() -> [Record] { load("history") ?? [] }
    public func save(_ r: [Record]) throws { try save(r, "history") }
    public func plan() -> Plan { load("plan") ?? Plan() }
    public func save(_ p: Plan) throws { try save(p, "plan") }
    public func notes() -> [Note] { load("later") ?? [] }
    public func save(_ n: [Note]) throws { try save(n, "later") }
    public func activity() -> ActivityLog { load("activity") ?? ActivityLog() }
    public func save(_ a: ActivityLog) throws { try save(a, "activity") }
    public func session() -> Session? { load("session") }
    public func save(_ s: Session?) throws {
        if let s { try save(s, "session") }
        else if FileManager.default.fileExists(atPath: url("session").path) {
            try FileManager.default.removeItem(at: url("session"))
        }
    }
}
