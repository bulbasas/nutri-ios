import Foundation

/// Numbers as the screens show them, the same as in the web app: ru "1 234,5", lt "1 234,5", en "1,234.5"; unknown is "—".
public struct NumberText: Hashable, Sendable {
    public static let unknown = "—"
    public var language: AppLanguage
    public init(_ language: AppLanguage) { self.language = language }

    /// At most `digits` decimals, without trailing zeros. nil is "—", never 0.
    public func callAsFunction(_ value: Double?, digits: Int = 0) -> String {
        guard let value, value.isFinite else { return Self.unknown }
        let k = pow(10, Double(max(0, digits)))
        // Halves go away from zero, as Intl.NumberFormat does.
        let scaled = (abs(value) * k).rounded(.toNearestOrAwayFromZero)
        guard scaled < 1e15 else { return Self.unknown }
        let n = Int64(scaled), unit = Int64(k)
        var whole = String(n / unit)
        var i = whole.count - 3
        while i > 0 { whole.insert(contentsOf: group, at: whole.index(whole.startIndex, offsetBy: i)); i -= 3 }
        var frac = ""
        if digits > 0, n % unit != 0 {
            frac = String(n % unit)
            frac = String(repeating: "0", count: digits - frac.count) + frac
            while frac.hasSuffix("0") { frac.removeLast() }
            frac = decimal + frac
        }
        return (value < 0 && n > 0 ? minus : "") + whole + frac
    }

    /// A total that some entries do not know: "≥ 1 234".
    public func total(_ value: Double?, isIncomplete: Bool, digits: Int = 0) -> String {
        guard value != nil else { return Self.unknown }
        return (isIncomplete ? "≥\u{A0}" : "") + self(value, digits: digits)
    }

    private var group: String { language == .en ? "," : "\u{A0}" }
    private var decimal: String { language == .en ? "." : "," }
    private var minus: String { language == .lt ? "−" : "-" }

    /// What a person typed: "1,5", "1.5", " 12 ", "1 234,5" and "1,234.5" all work; empty, negative or not a number is nil.
    /// One separator is always the decimal one: "1,234" is 1.234.
    public static func parse(_ text: String) -> Double? {
        var digits = ""
        var separators: [(Character, Int)] = []
        for ch in text.trimmingCharacters(in: .whitespacesAndNewlines) {
            if let d = ch.wholeNumberValue, (0...9).contains(d), ch.isNumber { digits.append(String(d)) }
            else if ch == "," || ch == "." { separators.append((ch, digits.count)) }
            else if ch == " " || ch == "\u{A0}" || ch == "\u{202F}" || ch == "'" || ch == "’" { continue }
            else { return nil }
        }
        guard !digits.isEmpty, digits.count <= 15 else { return nil }
        guard let last = separators.last else { return Double(digits) }
        let grouping = separators.dropLast()
        // Several separators are fine only as groups of one kind before another decimal one.
        guard !grouping.contains(where: { $0.0 == last.0 }), Set(grouping.map(\.0)).count <= 1 else { return nil }
        let cut = digits.index(digits.startIndex, offsetBy: last.1)
        let v = Double((cut == digits.startIndex ? "0" : String(digits[..<cut])) + "." + (cut == digits.endIndex ? "0" : String(digits[cut...])))
        return v.flatMap { $0.isFinite ? $0 : nil }
    }
}
