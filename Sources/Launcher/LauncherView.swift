import AppKit
import LauncherCore
import SwiftUI

struct LauncherView: View {
    @ObservedObject var model: LauncherModel
    static let width: CGFloat = 680
    static let rowHeight: CGFloat = 44
    static let visibleRows = 9

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: model.mode?.name == "Clipboard" ? "doc.on.clipboard" : "magnifyingglass")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(.secondary)
                SearchField(model: model)
            }
            .padding(.horizontal, 18)
            .frame(height: 56)
            if !model.items.isEmpty {
                Divider()
                results
            }
        }
        .frame(width: Self.width)
        .background(VisualEffect())
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12)))
    }

    @ViewBuilder private var results: some View {
        if model.items.count <= Self.visibleRows {
            VStack(spacing: 0) { rows }.padding(6)
        } else {
            scrolling
        }
    }

    private var rows: some View {
        ForEach(Array(model.items.enumerated()), id: \.offset) { i, item in
            Row(item: item, selected: i == model.selected)
                .id(i)
                .contentShape(Rectangle())
                .onTapGesture { model.activate(i) }
        }
    }

    private var scrolling: some View {
        let height = CGFloat(min(model.items.count, Self.visibleRows)) * Self.rowHeight + 12
        return ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) { rows }
                .padding(6)
            }
            .frame(height: height)
            .onChange(of: model.selected) { _, i in proxy.scrollTo(i) }
        }
    }
}

struct Row: View {
    let item: Item
    let selected: Bool

    var body: some View {
        HStack(spacing: 12) {
            icon.frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(.system(size: 14)).lineLimit(1)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: LauncherView.rowHeight)
        .background(selected ? Color.accentColor.opacity(0.28) : .clear,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    @ViewBuilder private var icon: some View {
        switch item.icon {
        case .file(let path):
            Image(nsImage: IconCache.icon(path))
        case .symbol(let name):
            Image(systemName: name).font(.system(size: 18)).foregroundStyle(.secondary)
        case .image(let cg):
            Image(decorative: cg, scale: 2).resizable().aspectRatio(contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 4))
        case .none:
            Color.clear
        }
    }
}

/// Finder icons, rendered once to a 28 pt bitmap the first time a row shows them. Drawing the
/// original multi-resolution icon scales it down again on every redraw.
enum IconCache {
    private static var cache: [String: NSImage] = [:]
    static let side: CGFloat = 28

    static func icon(_ path: String) -> NSImage {
        if let i = cache[path] { return i }
        let src = NSWorkspace.shared.icon(forFile: path)
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        let px = Int(side * scale)
        let rect = NSRect(x: 0, y: 0, width: side, height: side)
        var bitmap: NSImage = src
        if let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0, bitsPerPixel: 0) {
            rep.size = rect.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            src.draw(in: rect)
            NSGraphicsContext.restoreGraphicsState()
            bitmap = NSImage(size: rect.size)
            bitmap.addRepresentation(rep)
        }
        cache[path] = bitmap
        return bitmap
    }
}

/// An NSTextField so that input-method composition (marked text) and the arrow, Return and Esc
/// commands can be told apart: while 注音 is composing, the input method consumes those keys itself
/// and `doCommandBy` is not called.
struct SearchField: NSViewRepresentable {
    let model: LauncherModel

    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: 22)
        f.cell?.usesSingleLineMode = true
        f.cell?.lineBreakMode = .byTruncatingTail
        f.delegate = context.coordinator
        model.field = f
        return f
    }

    func updateNSView(_ f: NSTextField, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        let model: LauncherModel
        init(model: LauncherModel) { self.model = model }

        func controlTextDidChange(_ note: Notification) {
            guard let f = note.object as? NSTextField else { return }
            if let editor = note.userInfo?["NSFieldEditor"] as? NSTextView, editor.hasMarkedText() { return }
            model.setQuery(f.stringValue)
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
            switch sel {
            case #selector(NSResponder.moveUp(_:)): model.move(-1)
            case #selector(NSResponder.moveDown(_:)): model.move(1)
            case #selector(NSResponder.insertNewline(_:)): model.activate()
            case #selector(NSResponder.cancelOperation(_:)): model.onCancel()
            default: return false
            }
            return true
        }
    }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}
