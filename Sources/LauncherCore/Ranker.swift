import Foundation

/// Ranks items by how often and how recently they were used. Each use adds 1 to a score that halves
/// every `halfLife`, so an app used daily last month fades behind one used daily this week.
public final class Ranker {
    struct Usage: Codable {
        var score: Double
        var last: Date
    }

    public static let halfLife: TimeInterval = 14 * 86400
    /// Score for a usage value of 1; a match at a word start is worth about 3.
    static let weight = 2.0

    private var usage: [String: Usage]
    private let url: URL?

    /// `url` nil keeps usage in memory only (tests and benchmarks).
    public init(url: URL?) {
        self.url = url
        if let url, let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([String: Usage].self, from: data) {
            usage = saved
        } else {
            usage = [:]
        }
    }

    public static var defaultURL: URL {
        if let path = ProcessInfo.processInfo.environment["LAUNCHER_USAGE"] { return URL(fileURLWithPath: path) }
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Launcher/usage.json")
    }

    func decayed(_ u: Usage, now: Date) -> Double {
        u.score * pow(0.5, now.timeIntervalSince(u.last) / Self.halfLife)
    }

    public func boost(_ item: Item, now: Date = Date()) -> Double {
        guard item.remember, let u = usage[item.id] else { return 0 }
        return Self.weight * log2(1 + decayed(u, now: now))
    }

    public func record(_ item: Item, now: Date = Date()) {
        guard item.remember else { return }
        let old = usage[item.id].map { decayed($0, now: now) } ?? 0
        usage[item.id] = Usage(score: old + 1, last: now)
        save()
    }

    private func save() {
        guard let url else { return }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(usage).write(to: url, options: .atomic)
        } catch {
            FileHandle.standardError.write("launcher: could not save usage: \(error)\n".data(using: .utf8)!)
        }
    }
}
