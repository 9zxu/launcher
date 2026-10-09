import AppKit
import LauncherCore
import ServiceManagement

/// Commands about the launcher itself. They live in the app because they act on the shell.
final class ShellCommands: Provider {
    weak var delegate: AppDelegate?

    init(delegate: AppDelegate) {
        self.delegate = delegate
    }

    func items(for query: String) -> [Item] {
        let q = Fuzzy.Query(query)
        if q.isEmpty { return [] }
        let login = SMAppService.mainApp.status == .enabled
        let commands: [(id: String, title: String, keywords: [String], symbol: String, run: () -> Void)] = [
            ("quit", "Quit Launcher", ["quit launcher"], "power", { NSApp.terminate(nil) }),
            ("login", login ? "Launch at Login: Turn Off" : "Launch at Login: Turn On", ["launch at login", "login"],
             "person.badge.clock", { Self.setLaunchAtLogin(!login) }),
            ("clear-clipboard", "Clear Clipboard History", ["clear clipboard history"], "trash",
             { [weak delegate] in delegate?.history.clear() }),
        ]
        return commands.compactMap { c in
            guard let s = c.keywords.compactMap({ Fuzzy.score(q, Fuzzy.Target($0)) }).max() else { return nil }
            return Item(id: "shell:" + c.id, title: c.title, subtitle: "Launcher", icon: .symbol(c.symbol),
                        score: s, remember: false, perform: c.run)
        }
    }

    static func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            FileHandle.standardError.write("launcher: launch at login: \(error)\n".data(using: .utf8)!)
            NSSound.beep()
        }
    }
}

/// LAUNCHER_BENCH=1: time showing the panel through first draw, and a keystroke through redraw, then quit.
enum PanelBench {
    static func run(_ d: AppDelegate) {
        let clock = ContinuousClock()
        func ms(_ x: Duration) -> Double { Double(x.components.attoseconds) / 1e15 + Double(x.components.seconds) * 1e3 }
        func drawn() { d.panel.contentView?.layoutSubtreeIfNeeded(); d.panel.displayIfNeeded() }
        func spin() { RunLoop.main.run(until: Date().addingTimeInterval(0.02)) }
        func report(_ name: String, _ xs: [Double]) {
            let s = xs.sorted()
            print(String(format: "%@ median %.2f ms  p95 %.2f ms  max %.2f ms", name, s[s.count / 2], s[s.count * 95 / 100], s.last!))
        }
        var t = clock.now
        d.show(d.searchMode); drawn()
        report("first show          ", [ms(clock.now - t)])
        d.hide(); spin()
        var shows: [Double] = []
        for _ in 0..<50 {
            t = clock.now; d.show(d.searchMode); drawn(); shows.append(ms(clock.now - t))
            d.hide(); spin()
        }
        report("show (warm)         ", shows)
        d.show(d.searchMode); drawn()
        var keys: [Double] = []
        let typed = ["s", "sa", "saf", "safa", "safar", "safari", "", "v", "vs", "vsc", "", "1", "1+", "1+2", "",
                     "le", "lef", "left", ""]
        var firstPass: [Double] = []
        for pass in 0..<(Int(ProcessInfo.processInfo.environment["LAUNCHER_BENCH_PASSES"] ?? "") ?? 5) {
            for q in typed {
                t = clock.now; d.model.setQuery(q); drawn()
                let x = ms(clock.now - t)
                if pass == 0 { firstPass.append(x) } else { keys.append(x) }
                if ProcessInfo.processInfo.environment["LAUNCHER_BENCH"] == "verbose" {
                    print(String(format: "  pass %d %-8@ %7.2f ms", pass, "\"\(q)\"", x))
                }
                spin()
            }
        }
        report("keystroke, 1st pass ", firstPass)
        report("keystroke + redraw  ", keys)
        d.hide()
        exit(0)
    }
}
