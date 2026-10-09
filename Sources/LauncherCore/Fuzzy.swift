import Foundation

/// Case-insensitive subsequence matching, scored so that "vsc" ranks Visual Studio Code first:
/// matches at word starts and runs of consecutive characters score higher, skipped characters lower.
public enum Fuzzy {
    /// A candidate string prepared once, so each keystroke only runs the scoring loop.
    public struct Target {
        public let text: String
        let chars: [Unicode.Scalar]
        let wordStart: [Bool]

        public init(_ text: String) {
            self.text = text
            let original = Array(text.unicodeScalars)
            chars = Array(text.lowercased().unicodeScalars)
            // lowercased() keeps the scalar count for the scripts app names use; fall back to no
            // camelCase hints if it ever does not.
            let sameLength = original.count == chars.count
            var starts = [Bool](repeating: false, count: chars.count)
            for i in chars.indices {
                let c = chars[i]
                if i == 0 || Fuzzy.isCJK(c) {
                    starts[i] = true
                    continue
                }
                let prev = chars[i - 1]
                let prevIsLetter = CharacterSet.alphanumerics.contains(prev)
                let isLetter = CharacterSet.alphanumerics.contains(c)
                if isLetter && !prevIsLetter { starts[i] = true }
                if sameLength && isLetter,
                   CharacterSet.uppercaseLetters.contains(original[i]),
                   CharacterSet.lowercaseLetters.contains(original[i - 1]) {
                    starts[i] = true // camelCase: "GitHub" -> G, H
                }
                if CharacterSet.decimalDigits.contains(c) && !CharacterSet.decimalDigits.contains(prev) { starts[i] = true }
            }
            wordStart = starts
        }
    }

    public struct Query {
        let chars: [Unicode.Scalar]
        public init(_ text: String) {
            chars = Array(text.lowercased().unicodeScalars.filter { $0 != " " })
        }
        public var isEmpty: Bool { chars.isEmpty }
    }

    static let match = 1.0
    static let wordStartBonus = 2.0
    static let firstCharBonus = 1.0
    static let consecutiveBonus = 1.5
    static let gapPenalty = 0.1
    static let lengthPenalty = 0.01

    /// nil when the query is not a subsequence of the target. Spaces in the query are ignored.
    public static func score(_ q: Query, _ t: Target) -> Double? {
        let m = q.chars.count, n = t.chars.count
        if m == 0 { return 0 }
        if m > n { return nil }
        let negInf = -Double.infinity
        // prev[j]: best score with q[i-1] matched at t[j].
        var prev = [Double](repeating: negInf, count: n)
        var cur = [Double](repeating: negInf, count: n)
        for i in 0..<m {
            let qc = q.chars[i]
            // Best of prev[k] - gap * (j - k - 1) over k < j - 1, kept incrementally.
            var bestGapped = negInf
            for j in 0..<n {
                cur[j] = negInf
                if j >= 2, prev[j - 2] > negInf { bestGapped = max(bestGapped, prev[j - 2]) }
                if j >= 1 { bestGapped -= gapPenalty } // one more skipped character for every carried path
                guard t.chars[j] == qc else { continue }
                var bonus = match
                if t.wordStart[j] { bonus += wordStartBonus }
                if i == 0 {
                    if j == 0 { bonus += firstCharBonus }
                    cur[j] = bonus - gapPenalty * 0.2 * Double(j)
                } else {
                    var best = bestGapped
                    if j >= 1, prev[j - 1] > negInf { best = max(best, prev[j - 1] + consecutiveBonus) }
                    if best > negInf { cur[j] = best + bonus }
                }
            }
            swap(&prev, &cur)
        }
        guard let best = prev.max(), best > negInf else { return nil }
        return best - lengthPenalty * Double(n)
    }

    static func isCJK(_ c: Unicode.Scalar) -> Bool {
        switch c.value {
        case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xAC00...0xD7AF, 0xF900...0xFAFF: true
        default: false
        }
    }
}
