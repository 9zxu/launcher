import AppKit
import AppsProvider
import CalcCore
import CalcProvider
import ClipboardCore
import ClipboardProvider
import LauncherCore

// Microbenchmarks for the per-keystroke work. Run in release: swift run -c release launcher-bench

func bench(_ name: String, iterations: Int = 1000, _ body: () throws -> Void) rethrows {
    for _ in 0..<min(20, iterations) { try body() } // warm up
    var samples: [Duration] = []
    samples.reserveCapacity(iterations)
    let clock = ContinuousClock()
    for _ in 0..<iterations {
        let t = clock.now
        try body()
        samples.append(clock.now - t)
    }
    samples.sort()
    func us(_ d: Duration) -> String {
        let (s, atto) = d.components
        return String(format: "%9.1f", Double(s) * 1e6 + Double(atto) / 1e12)
    }
    print("  \(name.padding(toLength: 30, withPad: " ", startingAt: 0)) median \(us(samples[iterations / 2])) µs   p95 \(us(samples[iterations * 95 / 100])) µs")
}

let apps = AppsProvider()
print("apps: \(apps.apps.count) indexed, \(apps.apps.reduce(0) { $0 + $1.names.count }) names")
bench("scan app folders", iterations: 50) { _ = AppsProvider(roots: AppsProvider.defaultRoots) }

let ranker = Ranker(url: nil)
let mode = Mode(name: "Search", placeholder: "", providers: [CalcProvider(), apps])
for q in ["s", "sa", "saf", "safari", "vsc", "system settings", "設定", "1+2*3"] {
    bench("search \"\(q)\"") { _ = mode.results(for: q, ranker: ranker) }
}
bench("calc sqrt(2)*(3+4)^2/7") { _ = Calc.evaluate("sqrt(2)*(3+4)^2/7") }

let pb = NSPasteboard(name: .init("launcher-bench-\(getpid())"))
let history = ClipboardHistory(pasteboard: pb)
let line = "The quick brown fox jumps over the lazy dog, line "
for i in 0..<history.maxTexts {
    pb.clearContents(); pb.setString(line + "\(i)\n" + String(repeating: line, count: 20), forType: .string)
    history.poll(app: "Bench")
}
print("clipboard: \(history.entries.count) texts")
bench("clipboard poll, unchanged") { history.poll(app: nil) }
var n = 0
bench("clipboard poll, new text", iterations: 200) {
    n += 1
    pb.clearContents(); pb.setString("new \(n)", forType: .string)
    history.poll(app: nil)
}
let clips = Mode(name: "Clipboard", placeholder: "", providers: [ClipboardProvider(history: history, paste: {})],
                 order: .asGiven, limit: 300)
bench("clipboard list, empty query") { _ = clips.results(for: "", ranker: nil) }
bench("clipboard filter \"dog, line 1\"") { _ = clips.results(for: "dog, line 1", ranker: nil) }
pb.releaseGlobally()
