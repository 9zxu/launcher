import AppKit
import ImageIO

/// Clipboard history kept in memory only: nothing is written to disk, so it is gone when the process
/// quits or the Mac restarts. Items that password managers mark as concealed or transient
/// (https://nspasteboard.org) are never recorded.
///
/// macOS has no notification for pasteboard changes, so the owner calls `poll()` on a timer.
/// This type owns no timer itself.
public final class ClipboardHistory {
    public enum Content {
        case text(String)
        /// Original bytes as copied, their pasteboard type, a small thumbnail and the pixel size.
        case image(Data, type: NSPasteboard.PasteboardType, thumbnail: CGImage?, pixels: CGSize)
    }

    public struct Entry {
        public let id: Int
        public let content: Content
        public let date: Date
        /// Frontmost app when the copy was seen.
        public let app: String?

        var bytes: Int {
            switch content {
            case .text(let s): s.utf8.count
            case .image(let d, _, _, _): d.count
            }
        }
    }

    public static let skippedTypes: [NSPasteboard.PasteboardType] = [
        .init("org.nspasteboard.ConcealedType"), .init("org.nspasteboard.TransientType"),
    ]
    static let imageTypes: [NSPasteboard.PasteboardType] = [.png, .init("public.jpeg"), .tiff]

    /// Newest first.
    public private(set) var entries: [Entry] = []
    public let maxTexts: Int
    public let maxImageBytes: Int
    let pasteboard: NSPasteboard
    private var lastChange: Int
    private var nextID = 1

    public init(pasteboard: NSPasteboard = .general, maxTexts: Int = 200, maxImageBytes: Int = 64 << 20) {
        self.pasteboard = pasteboard
        self.maxTexts = maxTexts
        self.maxImageBytes = maxImageBytes
        // What is on the clipboard at launch was copied before; it is not recorded.
        lastChange = pasteboard.changeCount
    }

    /// Records the clipboard if it changed since the last call. Returns whether an entry was added
    /// or moved to the top.
    @discardableResult
    public func poll(app: String? = NSWorkspace.shared.frontmostApplication?.localizedName) -> Bool {
        let change = pasteboard.changeCount
        guard change != lastChange else { return false }
        lastChange = change
        let types = pasteboard.types ?? []
        if types.contains(where: Self.skippedTypes.contains) { return false }
        // Text wins when both are present: apps such as Office put a picture of copied text next to it.
        if let s = pasteboard.string(forType: .string) {
            guard !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
            add(.text(s), app: app)
            return true
        }
        for t in Self.imageTypes where types.contains(t) {
            guard let data = pasteboard.data(forType: t) else { continue }
            add(Self.image(data, type: t), app: app)
            return true
        }
        return false
    }

    func add(_ content: Content, app: String?) {
        if let i = entries.firstIndex(where: { Self.same($0.content, content) }) {
            let old = entries.remove(at: i)
            entries.insert(Entry(id: old.id, content: old.content, date: Date(), app: app ?? old.app), at: 0)
            return
        }
        entries.insert(Entry(id: nextID, content: content, date: Date(), app: app), at: 0)
        nextID += 1
        trim()
    }

    /// Drops the oldest texts beyond `maxTexts` and the oldest images beyond `maxImageBytes`.
    func trim() {
        var texts = 0, imageBytes = 0
        entries = entries.filter { e in
            switch e.content {
            case .text:
                texts += 1
                return texts <= maxTexts
            case .image:
                imageBytes += e.bytes
                return imageBytes <= maxImageBytes
            }
        }
    }

    public func remove(id: Int) {
        entries.removeAll { $0.id == id }
    }

    public func clear() {
        entries = []
    }

    /// Puts an entry back on the clipboard. The next poll then moves it to the top.
    public func copyToPasteboard(_ entry: Entry) {
        pasteboard.clearContents()
        switch entry.content {
        case .text(let s): pasteboard.setString(s, forType: .string)
        case .image(let d, let t, _, _): pasteboard.setData(d, forType: t)
        }
    }

    /// Writes an image entry's original bytes to `dir` as "Clipboard <date> at <time>.<ext>", adding
    /// " 2", " 3"… instead of replacing an existing file. Returns nil for text entries.
    public static func write(_ entry: Entry, to dir: URL, now: Date = Date()) throws -> URL? {
        guard case .image(let data, let type, _, _) = entry.content else { return nil }
        let ext = switch type {
        case .png: "png"
        case .tiff: "tiff"
        default: "jpg"
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let base = "Clipboard " + f.string(from: now)
        for n in 1...999 {
            let url = dir.appendingPathComponent(n == 1 ? "\(base).\(ext)" : "\(base) \(n).\(ext)")
            do {
                try data.write(to: url, options: .withoutOverwriting)
                return url
            } catch CocoaError.fileWriteFileExists {
                continue
            }
        }
        throw CocoaError(.fileWriteFileExists)
    }

    public var imageBytes: Int {
        entries.reduce(0) { if case .image = $1.content { $0 + $1.bytes } else { $0 } }
    }

    static func same(_ a: Content, _ b: Content) -> Bool {
        switch (a, b) {
        case (.text(let x), .text(let y)): x == y
        case (.image(let x, _, _, _), .image(let y, _, _, _)): x.count == y.count && x == y
        default: false
        }
    }

    static func image(_ data: Data, type: NSPasteboard.PasteboardType) -> Content {
        var thumb: CGImage?
        var pixels = CGSize.zero
        if let src = CGImageSourceCreateWithData(data as CFData, nil) {
            if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] {
                pixels = CGSize(width: props[kCGImagePropertyPixelWidth] as? Int ?? 0,
                                height: props[kCGImagePropertyPixelHeight] as? Int ?? 0)
            }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: 96,
            ]
            thumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
        }
        return .image(data, type: type, thumbnail: thumb, pixels: pixels)
    }
}

/// Sends ⌘V to whatever has keyboard focus. Posting events needs the Accessibility permission;
/// without it the events are dropped and the item simply stays on the clipboard.
public enum Paste {
    public static func commandV() {
        let src = CGEventSource(stateID: .hidSystemState)
        let v: CGKeyCode = 9 // kVK_ANSI_V
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: v, keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cghidEventTap)
        }
    }
}
