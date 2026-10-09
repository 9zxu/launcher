import AppKit
import AppsProvider
import CalcCore
import CalcProvider
import ClipboardCore
import ClipboardProvider
import LauncherCore
import WindowCore
import WindowProvider

// Checks for the cores and providers. Run with: swift run launcher-selftest
// (XCTest and swift-testing are not shipped with CommandLineTools.)

var failures = 0
func check(_ ok: Bool, _ msg: String, line: Int = #line) {
    if !ok { failures += 1; print("FAIL line \(line): \(msg)") }
}

// MARK: Calc

func calc(_ s: String) -> Double? {
    if case .success(let v) = Calc.evaluate(s) { return v }
    return nil
}

check(calc("1+2*3") == 7, "precedence")
check(calc("(1+2)*3") == 9, "parentheses")
check(calc("2^3^2") == 512, "^ is right-associative")
check(calc("-2^2") == -4, "unary minus binds looser than ^")
check(calc("2^-1") == 0.5, "negative exponent")
check(calc("10 % 4") == 2, "% is remainder")
check(calc("3x4") == 12 && calc("3 × 4") == 12 && calc("12 ÷ 4") == 3, "× x ÷")
check(calc("1,000 * 2") == 2000 && calc("1_000") == 1000, "digit grouping")
check(calc("1.5e3") == 1500 && calc("2e-1") == 0.2, "exponent")
check(calc("sqrt(16) + abs(-2)") == 6, "functions")
check(abs(calc("sin(pi/2)")! - 1) < 1e-12, "sin, pi")
check(calc("2(3)") == nil, "no implicit multiplication")
check(calc("1/0") == nil, "division by zero is not finite")
check(calc("") == nil && calc("1+") == nil && calc("(1") == nil && calc("foo(1)") == nil && calc("2e") == nil, "syntax errors")
check(calc(String(repeating: "(", count: 10000) + "1" + String(repeating: ")", count: 10000)) == nil, "deep nesting rejected, no crash")
check(Calc.format(0.1 + 0.2) == "0.3", "format 0.1+0.2")
check(Calc.format(12) == "12" && Calc.format(-3) == "-3", "format integers")
check(Calc.format(1.0 / 3) == "0.333333333333", "format 1/3")
check(Calc.looksLikeMath("1+1") && Calc.looksLikeMath("sqrt(2)") && Calc.looksLikeMath("3 x 4"), "math detected")
check(!Calc.looksLikeMath("safari") && !Calc.looksLikeMath("42") && !Calc.looksLikeMath("1password") && !Calc.looksLikeMath("x11"),
      "non-math not detected")

// MARK: Fuzzy

func score(_ q: String, _ t: String) -> Double? { Fuzzy.score(Fuzzy.Query(q), Fuzzy.Target(t)) }

check(score("vsc", "Visual Studio Code")! > score("vsc", "Viscosity")!, "acronym beats in-word match")
check(score("saf", "Safari")! > score("saf", "Microsoft Safe Mode")!, "prefix beats later word")
check(score("gh", "GitHub Desktop")! > score("gh", "Ghostty")! - 10, "camelCase word start counted")
check(score("xyz", "Safari") == nil, "non-subsequence is nil")
check(score("SAF", "safari") == score("saf", "Safari"), "case-insensitive")
check(score("設定", "系統設定") != nil, "CJK matches")
check(score("top left", "topleft") != nil, "spaces in query ignored")
check(score("term", "Terminal")! > score("term", "Activity Monitor Terminal Thing")!, "shorter target wins ties")

// MARK: Ranker

do {
    let r = Ranker(url: nil)
    let a = Item(id: "a", title: "A") {}
    let now = Date()
    check(r.boost(a, now: now) == 0, "unused item has no boost")
    r.record(a, now: now)
    r.record(a, now: now)
    let fresh = r.boost(a, now: now)
    check(abs(fresh - 2 * log2(3)) < 1e-9, "two uses boost 2*log2(3)")
    check(r.boost(a, now: now.addingTimeInterval(Ranker.halfLife)) < fresh, "boost decays")
    let secret = Item(id: "s", title: "S", remember: false) {}
    r.record(secret, now: now)
    check(r.boost(secret, now: now) == 0, "remember=false is not recorded")
}

// MARK: Mode ordering

do {
    final class Fixed: Provider {
        let list: [Item]
        init(_ l: [Item]) { list = l }
        func items(for query: String) -> [Item] { list }
    }
    let p = Fixed([Item(id: "1", title: "low", score: 1) {}, Item(id: "2", title: "high", score: 5) {},
                   Item(id: "3", title: "tie", score: 1) {}])
    check(Mode(name: "m", placeholder: "", providers: [p]).results(for: "x", ranker: nil).map(\.id) == ["2", "1", "3"],
          "ranked: by score, stable")
    check(Mode(name: "m", placeholder: "", providers: [p], order: .asGiven).results(for: "x", ranker: nil).map(\.id) == ["1", "2", "3"],
          "asGiven keeps order")
    check(Mode(name: "m", placeholder: "", providers: [p], limit: 2).results(for: "x", ranker: nil).count == 2, "limit")
}

// MARK: Apps

do {
    let apps = AppsProvider()
    check(apps.apps.count > 20, "found \(apps.apps.count) apps")
    let finder = apps.items(for: "finder").first
    check(finder?.title == "Finder", "Finder found")
    let settings = apps.items(for: "system settings").max { $0.score < $1.score }
    check(settings?.title == "System Settings", "System Settings found")
    check(apps.items(for: "系統設定").contains { $0.title == "System Settings" }, "matched by Chinese name")
    check(apps.items(for: "").isEmpty, "empty query shows no apps")
    let safari = apps.apps.filter { $0.name == "Safari" }
    check(safari.count == 1, "symlinked Safari listed once (\(safari.count))")
}

// MARK: Calc provider

do {
    let items = CalcProvider().items(for: "2*21")
    check(items.first?.title == "42", "calc row")
    check(CalcProvider().items(for: "safari").isEmpty, "no calc row for words")
}

// MARK: Window

do {
    let w = WindowProvider(target: { nil })
    func top(_ q: String) -> String? { w.items(for: q).max { $0.score < $1.score }?.id }
    check(top("left") == "window:left", "left")
    check(top("upleft") == "window:topLeft", "upleft")
    check(top("downright") == "window:bottomRight", "downright")
    check(top("up") == "window:top", "up")
    check(top("full") == "window:fill", "full")
    check(top("top left") == "window:topLeft", "top left with space")
    check(Placement.allCases.count == 9, "9 placements")
}

// MARK: Clipboard

do {
    let pb = NSPasteboard(name: .init("launcher-selftest-\(getpid())"))
    defer { pb.releaseGlobally() }
    let h = ClipboardHistory(pasteboard: pb, maxTexts: 3, maxImageBytes: 1000)
    func copy(_ s: String, extra: NSPasteboard.PasteboardType? = nil) {
        pb.clearContents()
        pb.declareTypes([.string] + (extra.map { [$0] } ?? []), owner: nil)
        pb.setString(s, forType: .string)
        if let extra { pb.setString("", forType: extra) }
    }
    func texts() -> [String] { h.entries.compactMap { if case .text(let s) = $0.content { s } else { nil } } }

    check(!h.poll(app: nil), "nothing new at start")
    copy("one"); h.poll(app: "A")
    check(!h.poll(app: nil), "unchanged clipboard not recorded twice")
    copy("two"); h.poll(app: nil)
    copy("hunter2", extra: .init("org.nspasteboard.ConcealedType")); h.poll(app: nil)
    copy("otp", extra: .init("org.nspasteboard.TransientType")); h.poll(app: nil)
    check(texts() == ["two", "one"], "concealed and transient skipped: \(texts())")
    copy("one"); h.poll(app: nil)
    check(texts() == ["one", "two"], "duplicate moves to top")
    copy("   \n"); h.poll(app: nil)
    check(texts() == ["one", "two"], "whitespace-only skipped")
    copy("three"); h.poll(app: nil); copy("four"); h.poll(app: nil)
    check(texts() == ["four", "three", "one"], "maxTexts keeps newest")

    // A 2×2 PNG; three copies of distinct images fit 1000 bytes only partly.
    func png(_ gray: CGFloat) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 2, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        rep.setColor(NSColor(deviceRed: gray, green: gray, blue: gray, alpha: 1), atX: 0, y: 0)
        return rep.representation(using: .png, properties: [:])!
    }
    let img = png(0.5)
    pb.clearContents(); pb.setData(img, forType: .png); h.poll(app: nil)
    guard case .image(let d, let t, let thumb, let px) = h.entries.first?.content else {
        check(false, "image recorded"); exit(1)
    }
    check(d == img && t == .png && thumb != nil && px == CGSize(width: 2, height: 2), "image bytes, type, thumbnail, size")
    var n = 0
    for g in stride(from: 0.0, through: 1.0, by: 0.1) {
        pb.clearContents(); pb.setData(png(g), forType: .png); h.poll(app: nil); n += 1
    }
    check(h.imageBytes <= 1000, "image bytes capped: \(h.imageBytes)")
    check(texts().count == 3, "image cap leaves texts alone")

    let provider = ClipboardProvider(history: h, paste: {})
    check(provider.items(for: "").count == h.entries.count, "empty query lists everything")
    check(provider.items(for: "THR").map(\.title) == ["three"], "case-insensitive contains")
    check(provider.items(for: "image").allSatisfy { $0.title.hasPrefix("Image") } && !provider.items(for: "image").isEmpty, "image filter")
    check(provider.items(for: "").allSatisfy { !$0.remember }, "clipboard items never recorded for ranking")

    // Choosing a row puts it back on the clipboard.
    let row = provider.items(for: "three")[0]
    row.perform()
    check(pb.string(forType: .string) == "three", "perform copies back")
    h.poll(app: nil)
    check(texts().first == "three", "pasted entry moves to top")
    check(ClipboardProvider.preview("  a   b \n\n c\n") == "a b  (+1 lines)", "preview")

    // ⌘S: only image rows can be saved, and only when a save action is given.
    check(provider.items(for: "").allSatisfy { $0.save == nil }, "no save action without a handler")
    var saved: [ClipboardHistory.Entry] = []
    let saving = ClipboardProvider(history: h, paste: {}, save: { saved.append($0) })
    let rows = saving.items(for: "")
    check(rows.allSatisfy { ($0.save != nil) == $0.title.hasPrefix("Image") }, "save only on image rows")
    rows.first { $0.save != nil }?.save?()
    check(saved.count == 1, "save hands over the entry")

    // Writing keeps the original bytes and never replaces an existing file.
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("launcher-selftest-\(getpid())")
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    let when = Date(timeIntervalSince1970: 0)
    let pngEntry = h.entries.first { if case .image = $0.content { true } else { false } }!
    let a = try! ClipboardHistory.write(pngEntry, to: dir, now: when)!
    let b = try! ClipboardHistory.write(pngEntry, to: dir, now: when)!
    guard case .image(let pngBytes, _, _, _) = pngEntry.content else { exit(1) }
    check(a.pathExtension == "png" && (try? Data(contentsOf: a)) == pngBytes, "written file has original bytes")
    check(a != b && b.lastPathComponent.hasSuffix(" 2.png"), "second write numbered: \(b.lastPathComponent)")
    let textEntry = h.entries.first { if case .text = $0.content { true } else { false } }!
    check((try? ClipboardHistory.write(textEntry, to: dir)) == .some(nil), "text entries not written")
}

print(failures == 0 ? "all checks passed" : "\(failures) failed")
exit(failures == 0 ? 0 : 1)
