import Foundation
import NutriKit

/// What a scanner or a person gives, turned into the code products are stored under. No platform in it: a candidate for NutriKit's `Barcode`.
enum RetailCode {
    /// EAN-8 and EAN-13 as they are, UPC-A with a zero in front (the same product); nil for a misread code.
    static func checked(_ raw: String) -> String? {
        guard let code = Barcode.normalized(raw), Barcode.hasValidCheckDigit(code) else { return nil }
        return code.count == 12 ? "0" + code : code
    }

    /// UPC-E is UPC-A with zeros squeezed out, so the same can of cola has two codes. `raw` is the number system (0 or 1), six digits and
    /// the check digit, or only the first seven or six of them.
    static func expandUPCE(_ raw: String) -> String? {
        let digits = raw.compactMap(\.wholeNumberValue)
        guard digits.count == raw.count else { return nil }
        let system: Int, six: [Int], check: Int?
        switch digits.count {
        // A scanner may also give it already expanded.
        case 12, 13: return checked(raw)
        case 8: (system, six, check) = (digits[0], Array(digits[1...6]), digits[7])
        case 7: (system, six, check) = (digits[0], Array(digits[1...6]), nil)
        case 6: (system, six, check) = (0, digits, nil)
        default: return nil
        }
        guard system <= 1 else { return nil }
        let body: [Int] = switch six[5] {
        case 0, 1, 2: [six[0], six[1], six[5], 0, 0, 0, 0, six[2], six[3], six[4]]
        case 3: [six[0], six[1], six[2], 0, 0, 0, 0, 0, six[3], six[4]]
        case 4: [six[0], six[1], six[2], six[3], 0, 0, 0, 0, 0, six[4]]
        default: [six[0], six[1], six[2], six[3], six[4], 0, 0, 0, 0, six[5]]
        }
        let eleven = ([system] + body).map(String.init).joined()
        let candidates = (check.map { [$0] } ?? Array(0...9)).map { eleven + String($0) }
        return candidates.first(where: Barcode.hasValidCheckDigit).map { "0" + $0 }
    }
}
