import AppKit
import ApplicationServices

/// The placements macOS (15 and later) offers under Window › Move & Resize in apps with a standard
/// Window menu. They are triggered by pressing that menu item through the Accessibility API, so the
/// system does the layout (margins, animation, Return to Previous Size) and no frame math lives here.
public enum Placement: String, CaseIterable {
    case fill, left, right, top, bottom, topLeft, topRight, bottomLeft, bottomRight

    /// Menu item titles under the Window menu, in English (the menu language when the system's first
    /// language is English).
    var path: [String] {
        switch self {
        case .fill: ["Fill"]
        case .left: ["Move & Resize", "Left"]
        case .right: ["Move & Resize", "Right"]
        case .top: ["Move & Resize", "Top"]
        case .bottom: ["Move & Resize", "Bottom"]
        case .topLeft: ["Move & Resize", "Top Left"]
        case .topRight: ["Move & Resize", "Top Right"]
        case .bottomLeft: ["Move & Resize", "Bottom Left"]
        case .bottomRight: ["Move & Resize", "Bottom Right"]
        }
    }

    /// The default shortcut macOS shows on the item (fn ⌃ + key), used to find it when the titles are
    /// localized. Quarters have no default shortcut.
    var shortcut: (virtualKey: Int?, char: String?)? {
        switch self {
        case .fill: (nil, "F")
        case .left: (123, nil)
        case .right: (124, nil)
        case .bottom: (125, nil)
        case .top: (126, nil)
        default: nil
        }
    }

    /// AXMenuItemCmdModifiers for fn ⌃: control (4) + no command (8) + function (16).
    static let fnControl = 28
}

public enum NativeWindowMenu {
    public enum Failure: Error, Equatable {
        case notTrusted
        case noWindowMenu
        case itemNotFound
        case disabled
        case axError(Int32)
    }

    /// Whether this process may use the Accessibility API. With `prompt`, macOS shows its permission
    /// dialog when it is not.
    public static func isTrusted(prompt: Bool) -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: prompt] as CFDictionary)
    }

    public static func apply(_ placement: Placement, toAppWith pid: pid_t) -> Result<Void, Failure> {
        guard isTrusted(prompt: false) else { return .failure(.notTrusted) }
        let app = AXUIElementCreateApplication(pid)
        guard let bar: AXUIElement = attribute(app, kAXMenuBarAttribute) else { return .failure(.noWindowMenu) }
        guard let windowMenu = menu(of: children(bar).first { title($0) == "Window" })
            ?? children(bar).compactMap({ menu(of: $0) }).first(where: { find(placement, in: $0) != nil })
        else { return .failure(.noWindowMenu) }
        guard let item = find(placement, in: windowMenu) else { return .failure(.itemNotFound) }
        if let enabled: Bool = attribute(item, kAXEnabledAttribute), !enabled { return .failure(.disabled) }
        let err = AXUIElementPerformAction(item, kAXPressAction as CFString)
        return err == .success ? .success(()) : .failure(.axError(err.rawValue))
    }

    /// The item by its English titles, else (halves and Fill) by its default shortcut anywhere one
    /// level below the Window menu.
    static func find(_ placement: Placement, in windowMenu: AXUIElement) -> AXUIElement? {
        var node: AXUIElement? = windowMenu
        for (n, name) in placement.path.enumerated() {
            guard let current = node, let hit = children(current).first(where: { title($0) == name }) else { node = nil; break }
            node = n == placement.path.count - 1 ? hit : menu(of: hit)
        }
        if let node { return node }
        guard let key = placement.shortcut else { return nil }
        let candidates = children(windowMenu) + children(windowMenu).compactMap { menu(of: $0) }.flatMap { children($0) }
        return candidates.first { item in
            let mods: Int? = attribute(item, kAXMenuItemCmdModifiersAttribute)
            guard mods == Placement.fnControl else { return false }
            if let vk = key.virtualKey {
                let itemKey: Int? = attribute(item, kAXMenuItemCmdVirtualKeyAttribute)
                return itemKey == vk
            }
            let itemChar: String? = attribute(item, kAXMenuItemCmdCharAttribute)
            return itemChar == key.char
        }
    }

    static func attribute<T>(_ e: AXUIElement, _ name: String) -> T? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &value) == .success else { return nil }
        return value as? T
    }

    static func children(_ e: AXUIElement) -> [AXUIElement] {
        attribute(e, kAXChildrenAttribute) ?? []
    }

    static func title(_ e: AXUIElement) -> String? {
        attribute(e, kAXTitleAttribute)
    }

    /// A menu bar item or menu item's submenu.
    static func menu(of e: AXUIElement?) -> AXUIElement? {
        guard let e else { return nil }
        return children(e).first { (attribute($0, kAXRoleAttribute) as String?) == kAXMenuRole }
    }
}
