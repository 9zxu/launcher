import Carbon.HIToolbox

/// A global hotkey through Carbon's RegisterEventHotKey, which needs no privacy permission
/// (unlike an event tap). The key is consumed: the frontmost app does not see it.
/// Registration does not reliably report another app holding the same combination: it succeeded while
/// Clipy held ⌘⇧V. Free the combination in the other app first.
public final class Hotkey {
    public struct Modifiers: OptionSet {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let command = Modifiers(rawValue: UInt32(cmdKey))
        public static let shift = Modifiers(rawValue: UInt32(shiftKey))
        public static let option = Modifiers(rawValue: UInt32(optionKey))
        public static let control = Modifiers(rawValue: UInt32(controlKey))
    }

    public enum Key: UInt32 {
        case space = 49 // kVK_Space
        case c = 8 // kVK_ANSI_C
        case d = 2 // kVK_ANSI_D
        case v = 9 // kVK_ANSI_V
        case tab = 48 // kVK_Tab
        case escape = 53 // kVK_Escape
    }

    private static var handlers: [UInt32: () -> Void] = [:]
    private static var nextID: UInt32 = 1
    private static var handlerInstalled = false

    private var ref: EventHotKeyRef?
    private let id: UInt32

    /// nil when the combination could not be registered (the OSStatus is printed to stderr).
    public init?(_ key: Key, _ modifiers: Modifiers, action: @escaping () -> Void) {
        Self.installHandler()
        id = Self.nextID
        Self.nextID += 1
        let hotKeyID = EventHotKeyID(signature: OSType(0x4C4E_4348), id: id) // 'LNCH'
        let status = RegisterEventHotKey(key.rawValue, modifiers.rawValue, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else {
            FileHandle.standardError.write("launcher: hotkey \(key) \(modifiers.rawValue) not registered (\(status))\n".data(using: .utf8)!)
            return nil
        }
        Self.handlers[id] = action
    }

    deinit {
        if let ref { UnregisterEventHotKey(ref) }
        Self.handlers[id] = nil
    }

    private static func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
            var hk = EventHotKeyID()
            let err = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            guard err == noErr, let action = Hotkey.handlers[hk.id] else { return OSStatus(eventNotHandledErr) }
            action()
            return noErr
        }, 1, &spec, nil, nil)
    }
}
