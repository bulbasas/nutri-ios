import Foundation

enum TextNormalizer {
    /// Lower case without diacritics: "Varškė" -> "varske", "Жиры" -> "жиры", "ё" -> "е", "й" -> "и". Same on both sides of a comparison.
    static func fold(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.decomposedStringWithCanonicalMapping.unicodeScalars where !(0x0300...0x036F).contains(u.value) { out.append(u) }
        return String(out).lowercased()
            .replacingOccurrences(of: "ł", with: "l").replacingOccurrences(of: "ß", with: "ss")
    }
    /// The words of a text as the server's search sees them (letters, digits, "%" and "." stay).
    static func words(_ s: String) -> [String] {
        fold(s).split { !($0.isLetter || $0.isNumber || $0 == "%" || $0 == ".") }.map(String.init)
    }
    /// Bounded text without control characters, as `clean` on the server.
    static func clean(_ s: String, max: Int) -> String {
        let t = String(s.unicodeScalars.map { $0.value < 32 || $0.value == 127 ? " " : Character($0) })
        return String(t.trimmingCharacters(in: .whitespacesAndNewlines).prefix(max))
    }
}
