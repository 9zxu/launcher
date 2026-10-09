import AppKit
import LauncherCore
import WindowCore

/// Commands that place the front window with macOS's own Window › Move & Resize items.
public final class WindowProvider: Provider {
    struct Command {
        let placement: Placement
        let title: String
        let keywords: [Fuzzy.Target]
    }

    static let commands: [Command] = [
        (Placement.fill, "Fill", ["full", "fill", "maximize"]),
        (.left, "Left Half", ["left"]),
        (.right, "Right Half", ["right"]),
        (.top, "Top Half", ["up", "top"]),
        (.bottom, "Bottom Half", ["down", "bottom"]),
        (.topLeft, "Top Left Quarter", ["upleft", "topleft"]),
        (.topRight, "Top Right Quarter", ["upright", "topright"]),
        (.bottomLeft, "Bottom Left Quarter", ["downleft", "bottomleft"]),
        (.bottomRight, "Bottom Right Quarter", ["downright", "bottomright"]),
    ].map { Command(placement: $0.0, title: $0.1, keywords: $0.2.map(Fuzzy.Target.init)) }

    /// The app whose window to move: the one that was frontmost when the panel opened.
    let target: () -> NSRunningApplication?

    public init(target: @escaping () -> NSRunningApplication?) {
        self.target = target
    }

    public func items(for query: String) -> [Item] {
        let q = Fuzzy.Query(query)
        if q.isEmpty { return [] }
        let app = target()
        return Self.commands.compactMap { cmd in
            guard let s = cmd.keywords.compactMap({ Fuzzy.score(q, $0) }).max() else { return nil }
            return Item(id: "window:" + cmd.placement.rawValue, title: cmd.title,
                        subtitle: "Window › Move & Resize" + (app?.localizedName.map { "  ·  \($0)" } ?? ""),
                        icon: .symbol(Self.symbol(cmd.placement)), score: s) { [target] in
                guard let app = target() else { NSSound.beep(); return }
                switch NativeWindowMenu.apply(cmd.placement, toAppWith: app.processIdentifier) {
                case .success: break
                case .failure(.notTrusted): _ = NativeWindowMenu.isTrusted(prompt: true)
                case .failure: NSSound.beep()
                }
            }
        }
    }

    static func symbol(_ p: Placement) -> String {
        switch p {
        case .fill: "rectangle.inset.filled"
        case .left: "rectangle.lefthalf.inset.filled"
        case .right: "rectangle.righthalf.inset.filled"
        case .top: "rectangle.tophalf.inset.filled"
        case .bottom: "rectangle.bottomhalf.inset.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        }
    }
}
