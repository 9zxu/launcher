import AppKit
import CoreServices
import LauncherCore

/// Installed apps, found by scanning the standard application folders (the Spotlight index is not used,
/// since it can be turned off). Each app is matched by its display name, its bundle name and, when the
/// app ships one, its Traditional Chinese name (系統設定 for System Settings).
public final class AppsProvider: Provider {
    public struct App {
        public let path: String
        public let name: String
        public let names: [Fuzzy.Target]
    }

    public private(set) var apps: [App] = []
    let roots: [String]
    private var stream: FSEventStreamRef?

    public static var defaultRoots: [String] {
        // CoreServices/Applications holds system tools outside /Applications since macOS 15
        // (Keychain Access, Archive Utility, Directory Utility, ...).
        ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications",
         "/System/Library/CoreServices/Applications", "/System/Library/CoreServices/Finder.app"]
    }

    public init(roots: [String] = AppsProvider.defaultRoots) {
        self.roots = roots
        apps = Self.scan(roots)
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }

    public func items(for query: String) -> [Item] {
        let q = Fuzzy.Query(query)
        if q.isEmpty { return [] }
        var out: [Item] = []
        for app in apps {
            guard let s = app.names.compactMap({ Fuzzy.score(q, $0) }).max() else { continue }
            let alt = app.names.dropFirst().first { $0.text != app.name }?.text
            out.append(Item(id: "app:" + app.path, title: app.name, subtitle: alt ?? Self.folder(app.path),
                            icon: .file(app.path), score: s) {
                NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app.path),
                                                   configuration: NSWorkspace.OpenConfiguration())
            })
        }
        return out
    }

    /// Rescan when anything under the roots changes (an app installed, removed or renamed).
    /// Events are coalesced over 1 s; the scan runs off the main thread.
    public func startWatching() {
        guard stream == nil else { return }
        var ctx = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(),
                                       retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            Unmanaged<AppsProvider>.fromOpaque(info).takeUnretainedValue().rescan()
        }
        stream = FSEventStreamCreate(nil, callback, &ctx, roots as CFArray,
                                     FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 1.0,
                                     FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone))
        guard let stream else { return }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    func rescan() {
        let roots = roots
        DispatchQueue.global(qos: .utility).async {
            let found = Self.scan(roots)
            DispatchQueue.main.async { self.apps = found }
        }
    }

    // MARK: - Scanning

    static func scan(_ roots: [String]) -> [App] {
        var seen = Set<String>()
        var out: [App] = []
        func add(_ path: String) {
            let real = (path as NSString).resolvingSymlinksInPath
            guard seen.insert(real).inserted, let app = load(real) else { return }
            out.append(app)
        }
        let fm = FileManager.default
        for root in roots {
            if root.hasSuffix(".app") { add(root); continue }
            // Apps sit at the top or one folder down (Utilities, vendor folders like "Epson Software").
            for name in (try? fm.contentsOfDirectory(atPath: root)) ?? [] where !name.hasPrefix(".") {
                let path = root + "/" + name
                if name.hasSuffix(".app") { add(path); continue }
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { continue }
                for sub in (try? fm.contentsOfDirectory(atPath: path)) ?? [] where sub.hasSuffix(".app") {
                    add(path + "/" + sub)
                }
            }
        }
        return out.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func load(_ path: String) -> App? {
        let info = NSDictionary(contentsOfFile: path + "/Contents/Info.plist") as? [String: Any]
        let display = FileManager.default.displayName(atPath: path)
        let name = display.hasSuffix(".app") ? String(display.dropLast(4)) : display
        var names = [name]
        for key in ["CFBundleDisplayName", "CFBundleName"] {
            if let n = info?[key] as? String { names.append(n) }
        }
        names.append(((path as NSString).lastPathComponent as NSString).deletingPathExtension)
        if let zh = chineseName(path) { names.append(zh) }
        var unique: [String] = []
        for n in names where !n.isEmpty && !unique.contains(n) { unique.append(n) }
        return App(path: path, name: name, names: unique.map(Fuzzy.Target.init))
    }

    /// CFBundleDisplayName or CFBundleName for zh_TW / zh-Hant, from the compiled loctable Apple's apps
    /// use or from an InfoPlist.strings file.
    static func chineseName(_ path: String) -> String? {
        let res = path + "/Contents/Resources/"
        let locales = ["zh_TW", "zh-Hant", "zh-Hant-TW", "zh_HK"]
        func pick(_ d: [String: Any]?) -> String? {
            (d?["CFBundleDisplayName"] as? String) ?? (d?["CFBundleName"] as? String)
        }
        if let table = NSDictionary(contentsOfFile: res + "InfoPlist.loctable") as? [String: Any] {
            for l in locales { if let n = pick(table[l] as? [String: Any]) { return n } }
        }
        for l in locales {
            if let d = NSDictionary(contentsOfFile: res + l + ".lproj/InfoPlist.strings") as? [String: Any],
               let n = pick(d) { return n }
        }
        return nil
    }

    static func folder(_ path: String) -> String {
        let dir = (path as NSString).deletingLastPathComponent
        return (dir as NSString).abbreviatingWithTildeInPath
    }
}
