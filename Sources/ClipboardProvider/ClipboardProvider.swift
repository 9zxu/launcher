import AppKit
import ClipboardCore
import LauncherCore

/// Clipboard history as rows, newest first. A query keeps texts that contain it (case-insensitive);
/// "image" or "圖" keeps images. Choosing a row puts it back on the clipboard and pastes it;
/// ⌘S on an image row hands it to `save`.
public final class ClipboardProvider: Provider {
    let history: ClipboardHistory
    /// Called after the entry is on the clipboard; the launcher sends ⌘V from here.
    let paste: () -> Void
    /// The ⌘S action of image rows; without it images cannot be saved from the list.
    let save: ((ClipboardHistory.Entry) -> Void)?

    public init(history: ClipboardHistory, paste: @escaping () -> Void = Paste.commandV,
                save: ((ClipboardHistory.Entry) -> Void)? = nil) {
        self.history = history
        self.paste = paste
        self.save = save
    }

    public func items(for query: String) -> [Item] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let wantsImages = !q.isEmpty && ("image".hasPrefix(q.lowercased()) || q == "圖")
        let now = Date()
        return history.entries.compactMap { e in
            let title: String, icon: Item.Icon
            switch e.content {
            case .text(let s):
                if !q.isEmpty, s.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) == nil { return nil }
                title = Self.preview(s)
                icon = .symbol("doc.text")
            case .image(_, _, let thumb, let px):
                if !q.isEmpty && !wantsImages { return nil }
                title = "Image \(Int(px.width))×\(Int(px.height))"
                icon = thumb.map(Item.Icon.image) ?? .symbol("photo")
            }
            var sub = Self.ago(e.date, now: now)
            if let app = e.app { sub += "  ·  " + app }
            var saveImage: (() -> Void)?
            if case .image = e.content, let save {
                saveImage = { save(e) }
                sub += "  ·  ⌘S save"
            }
            return Item(id: "clip:\(e.id)", title: title, subtitle: sub, icon: icon, remember: false,
                        save: saveImage) { [history, paste] in
                history.copyToPasteboard(e)
                paste()
            }
        }
    }

    /// First line, whitespace collapsed, at most 120 characters; notes how many lines follow.
    public static func preview(_ s: String) -> String {
        let lines = s.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var first = lines.first ?? ""
        first = first.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if first.count > 120 { first = String(first.prefix(120)) + "…" }
        if lines.count > 1 { first += "  (+\(lines.count - 1) lines)" }
        return first
    }

    static func ago(_ d: Date, now: Date) -> String {
        let s = Int(now.timeIntervalSince(d))
        switch s {
        case ..<60: return "just now"
        case ..<3600: return "\(s / 60) min ago"
        case ..<86400: return "\(s / 3600) h ago"
        default: return "\(s / 86400) d ago"
        }
    }
}
