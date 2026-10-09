import AppKit
import CalcCore
import LauncherCore

/// Shows the value of an arithmetic query as the top row; choosing it copies the value.
public final class CalcProvider: Provider {
    /// Above any app match, so the answer is what Return picks.
    static let score = 1000.0

    public init() {}

    public func items(for query: String) -> [Item] {
        guard Calc.looksLikeMath(query), case .success(let v) = Calc.evaluate(query) else { return [] }
        let text = Calc.format(v)
        return [Item(id: "calc", title: text, subtitle: "= \(query.trimmingCharacters(in: .whitespaces))  ·  Return copies",
                     icon: .symbol("equal.square"), score: Self.score, remember: false) {
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(text, forType: .string)
        }]
    }
}
