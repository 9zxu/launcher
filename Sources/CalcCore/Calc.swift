import Foundation

/// A small arithmetic evaluator. Written by hand instead of `NSExpression(format:)`, which raises an
/// Objective-C exception on malformed input that Swift cannot catch.
///
/// Grammar (usual precedence, `^` binds tightest and is right-associative):
///   expr   := term (('+' | '-') term)*
///   term   := unary (('*' | '/' | '%') unary)*
///   unary  := ('+' | '-') unary | power
///   power  := atom ('^' unary)?
///   atom   := number | constant | function '(' expr ')' | '(' expr ')'
/// `×` and `x` between operands mean `*`, `÷` means `/`, `%` is the remainder. Constants: pi, π, e.
/// Functions: sqrt, abs, ln, log (base 10), log2, sin, cos, tan (radians), floor, ceil, round.
public enum Calc {
    public enum Failure: Error, Equatable {
        case syntax
        case notFinite
    }

    public static func evaluate(_ text: String) -> Result<Double, Failure> {
        var p = Parser(Array(text.unicodeScalars))
        guard let v = p.parseExpression(), p.atEnd else { return .failure(.syntax) }
        return v.isFinite ? .success(v) : .failure(.notFinite)
    }

    /// True when the text is worth evaluating as math: it has a digit or constant and an operator
    /// or function, so plain words and bare numbers stay with the other providers.
    public static func looksLikeMath(_ text: String) -> Bool {
        let t = text.lowercased()
        let hasNumber = t.contains { $0.isNumber } || t.contains("pi") || t.contains("π")
        let hasOp = t.contains { "+-*/%^×÷(".contains($0) } || functions.keys.contains { t.contains($0 + "(") }
            || t.range(of: #"\d\s*x\s*[\d(.]"#, options: .regularExpression) != nil
        return hasNumber && hasOp
    }

    /// Up to 12 significant digits, so 0.1 + 0.2 shows 0.3; no trailing zeros.
    public static func format(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(format: "%.0f", v) }
        var s = String(format: "%.12g", v)
        if s.contains("."), !s.contains("e") {
            while s.hasSuffix("0") { s.removeLast() }
            if s.hasSuffix(".") { s.removeLast() }
        }
        return s
    }

    static let functions: [String: (Double) -> Double] = [
        "sqrt": { $0.squareRoot() }, "abs": { Swift.abs($0) }, "ln": { Foundation.log($0) },
        "log": { log10($0) }, "log2": { Foundation.log2($0) },
        "sin": { Foundation.sin($0) }, "cos": { Foundation.cos($0) }, "tan": { Foundation.tan($0) },
        "floor": { Foundation.floor($0) }, "ceil": { Foundation.ceil($0) }, "round": { $0.rounded() },
    ]

    struct Parser {
        let s: [Unicode.Scalar]
        var i = 0
        /// Guards against stack overflow on input like "((((((...".
        var depth = 0
        static let maxDepth = 64

        init(_ s: [Unicode.Scalar]) { self.s = s }

        var atEnd: Bool {
            mutating get { skipSpaces(); return i == s.count }
        }

        mutating func skipSpaces() {
            while i < s.count, s[i] == " " || s[i] == "\t" { i += 1 }
        }

        mutating func peek() -> Unicode.Scalar? {
            skipSpaces()
            return i < s.count ? s[i] : nil
        }

        mutating func eat(_ c: Unicode.Scalar) -> Bool {
            if peek() == c { i += 1; return true }
            return false
        }

        mutating func parseExpression() -> Double? {
            depth += 1
            defer { depth -= 1 }
            guard depth <= Self.maxDepth, var v = parseTerm() else { return nil }
            while true {
                if eat("+") { guard let r = parseTerm() else { return nil }; v += r }
                else if eat("-") { guard let r = parseTerm() else { return nil }; v -= r }
                else { return v }
            }
        }

        mutating func parseTerm() -> Double? {
            guard var v = parseUnary() else { return nil }
            while true {
                if eat("*") || eat("×") || eatTimesX() { guard let r = parseUnary() else { return nil }; v *= r }
                else if eat("/") || eat("÷") { guard let r = parseUnary() else { return nil }; v /= r }
                else if eat("%") { guard let r = parseUnary() else { return nil }; v = v.truncatingRemainder(dividingBy: r) }
                else { return v }
            }
        }

        /// "x" as multiplication, only between operands ("3x4", "3 x 4"); never the start of a name.
        mutating func eatTimesX() -> Bool {
            guard let c = peek(), c == "x" || c == "X" else { return false }
            i += 1
            return true
        }

        mutating func parseUnary() -> Double? {
            depth += 1
            defer { depth -= 1 }
            guard depth <= Self.maxDepth else { return nil }
            if eat("-") { return parseUnary().map { -$0 } }
            if eat("+") { return parseUnary() }
            return parsePower()
        }

        mutating func parsePower() -> Double? {
            guard let base = parseAtom() else { return nil }
            if eat("^") {
                guard let exp = parseUnary() else { return nil }
                return pow(base, exp)
            }
            return base
        }

        mutating func parseAtom() -> Double? {
            guard let c = peek() else { return nil }
            if c == "(" {
                i += 1
                guard let v = parseExpression(), eat(")") else { return nil }
                return v
            }
            if c == "π" { i += 1; return .pi }
            if CharacterSet.decimalDigits.contains(c) || c == "." { return parseNumber() }
            if CharacterSet.letters.contains(c) {
                let start = i
                while i < s.count, CharacterSet.alphanumerics.contains(s[i]) { i += 1 }
                let name = String(String.UnicodeScalarView(s[start..<i])).lowercased()
                switch name {
                case "pi": return .pi
                case "e": return M_E
                default:
                    guard let f = Calc.functions[name], eat("(") else { return nil }
                    guard let v = parseExpression(), eat(")") else { return nil }
                    return f(v)
                }
            }
            return nil
        }

        /// Digits with an optional fraction and exponent; "_" and "," group digits (1,000 or 1_000).
        mutating func parseNumber() -> Double? {
            var text = ""
            var seenDot = false
            while i < s.count {
                let c = s[i]
                if CharacterSet.decimalDigits.contains(c) { text.unicodeScalars.append(c) }
                else if c == "." && !seenDot { seenDot = true; text.append(".") }
                else if (c == "," || c == "_"), i + 1 < s.count, CharacterSet.decimalDigits.contains(s[i + 1]), !seenDot {}
                else { break }
                i += 1
            }
            // Exponent: e or E, optional sign, digits. Only taken when digits follow; "2e" is a syntax error.
            if i < s.count, s[i] == "e" || s[i] == "E" {
                var j = i + 1
                var exp = "e"
                if j < s.count, s[j] == "+" || s[j] == "-" { exp.unicodeScalars.append(s[j]); j += 1 }
                let digitsStart = j
                while j < s.count, CharacterSet.decimalDigits.contains(s[j]) { exp.unicodeScalars.append(s[j]); j += 1 }
                if j > digitsStart { text += exp; i = j }
            }
            return Double(text)
        }
    }
}
