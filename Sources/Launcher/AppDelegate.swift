import AppKit
import AppsProvider
import CalcProvider
import ClipboardCore
import ClipboardProvider
import HotkeyKit
import LauncherCore
import SwiftUI
import WindowProvider

/// The composition root: builds the modes from their providers and owns everything global
/// (hotkeys, the panel, the clipboard timer). Features live in the libraries.
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = LauncherModel()
    let apps = AppsProvider()
    let history = ClipboardHistory()
    private(set) var searchMode: Mode!
    private(set) var clipboardMode: Mode!
    var panel: LauncherPanel!
    private var host: NSHostingController<LauncherView>!
    private var hotkeys: [Hotkey] = []
    private var clipboardTimer: Timer?
    private var sizeObserver: NSKeyValueObservation?
    /// Frontmost app when the panel opened: window commands act on it.
    private var previousApp: NSRunningApplication?

    func applicationDidFinishLaunching(_ note: Notification) {
        model.ranker = Ranker(url: Ranker.defaultURL)
        model.onActivate = { [weak self] item in self?.activate(item) }
        model.onCancel = { [weak self] in self?.hide() }
        model.onSave = { [weak self] item in
            self?.hide()
            item.save?()
        }

        searchMode = Mode(name: "Search", placeholder: "Apps, math, window placement", providers: [
            CalcProvider(),
            apps,
            WindowProvider(target: { [weak self] in self?.previousApp }),
            ShellCommands(delegate: self),
        ])
        clipboardMode = Mode(name: "Clipboard", placeholder: "Clipboard history", providers: [
            ClipboardProvider(history: history, paste: Self.pasteIfAllowed,
                              save: { [weak self] in self?.saveImage($0) }),
        ], order: .asGiven, limit: history.maxTexts + 100)

        apps.startWatching()
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.history.poll()
        }
        clipboardTimer?.tolerance = 0.1

        host = NSHostingController(rootView: LauncherView(model: model))
        host.sizingOptions = [.preferredContentSize]
        panel = LauncherPanel(contentViewController: host)
        panel.delegate = self
        panel.onSave = { [weak self] in self?.model.save() ?? false }
        // Grow or shrink downward, keeping the top edge fixed.
        sizeObserver = host.observe(\.preferredContentSize, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.fit() }
        }

        var taken: [String] = []
        for (key, mods, name, mode) in [(Hotkey.Key.space, Hotkey.Modifiers.command, "⌘Space", searchMode!),
                                        (.v, [.command, .shift], "⌘⇧V", clipboardMode!)] {
            if let h = Hotkey(key, mods, action: { [weak self] in self?.toggle(mode) }) { hotkeys.append(h) } else { taken.append(name) }
        }
        // Launched from Finder or at login, stderr goes nowhere, so say it on screen.
        if !taken.isEmpty {
            let alert = NSAlert()
            alert.messageText = "Launcher could not register \(taken.joined(separator: " and "))"
            alert.informativeText = "Quit and reopen Launcher to try again."
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }

        if ProcessInfo.processInfo.environment["LAUNCHER_BENCH"] != nil {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { PanelBench.run(self) }
        }
    }

    func toggle(_ mode: Mode?) {
        guard let mode else { return }
        if panel.isVisible && model.mode?.name == mode.name { hide() } else { show(mode) }
    }

    func show(_ mode: Mode) {
        if !panel.isVisible { previousApp = NSWorkspace.shared.frontmostApplication }
        if mode.name == clipboardMode.name { history.poll() }
        model.start(mode)
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main!
        let size = host.view.fittingSize
        let area = screen.visibleFrame
        let top = area.maxY - area.height * 0.2
        panel.setFrame(CGRect(x: area.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height),
                       display: true)
        panel.orderFrontRegardless()
        panel.makeKey()
        model.focus()
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func fit() {
        guard panel.isVisible else { return }
        let size = host.preferredContentSize
        guard size != .zero else { return }
        let f = panel.frame
        panel.setFrame(CGRect(x: f.midX - size.width / 2, y: f.maxY - size.height, width: size.width, height: size.height),
                       display: true)
    }

    private func activate(_ item: Item) {
        hide()
        model.ranker?.record(item)
        // Give the window server a moment to hand keyboard focus back to the previous app before
        // the item acts on it (window commands press its menu, paste posts ⌘V to it).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { item.perform() }
    }

    /// ⌘S on an image: into the folder Finder would use when Finder was frontmost, else Downloads,
    /// then shown in Finder. A beep means ⌘S does not work there: Finder shows no folder (Recents, a
    /// search), Automation access is denied, or the folder cannot be written to. Nothing goes elsewhere
    /// instead. Off the main thread, since asking Finder can wait for it or for the user.
    private func saveImage(_ entry: ClipboardHistory.Entry) {
        let fromFinder = previousApp?.bundleIdentifier == "com.apple.finder"
        DispatchQueue.global(qos: .userInitiated).async {
            let dir = fromFinder ? FinderFolder.insertionLocation(timeout: 1)
                                 : FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            let url = dir.flatMap { try? ClipboardHistory.write(entry, to: $0) }
            DispatchQueue.main.async {
                if let url { NSWorkspace.shared.activateFileViewerSelecting([url]) } else { NSSound.beep() }
            }
        }
    }

    func windowDidResignKey(_ note: Notification) {
        hide()
    }

    /// Posting ⌘V needs Accessibility. Without it, ask once per launch and leave the item on the
    /// clipboard for a manual ⌘V.
    static var askedForAccessibility = false
    static func pasteIfAllowed() {
        if AXIsProcessTrusted() {
            Paste.commandV()
        } else if !askedForAccessibility {
            askedForAccessibility = true
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        }
    }
}

final class LauncherPanel: NSPanel {
    init(contentViewController vc: NSViewController) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentViewController = vc
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
    }

    /// ⌘S; returns whether the selected item could be saved.
    var onSave: () -> Bool = { false }

    override var canBecomeKey: Bool { true }

    // By key code rather than character, so ⌘S also works while 注音 is the input source.
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if e.keyCode == 1 /* kVK_ANSI_S */, e.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
           onSave() {
            return true
        }
        return super.performKeyEquivalent(with: e)
    }
}
