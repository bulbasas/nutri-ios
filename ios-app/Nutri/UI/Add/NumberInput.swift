import Foundation
import NutriKit

/// A number a person types. Empty means unknown, and it never turns into 0. The text stays as typed, also when it is not a number.
struct NumberInput: Hashable {
    /// Why the text cannot be used.
    enum Problem: Hashable { case notANumber, tooLarge, zero }

    var text: String
    /// The largest value the server takes.
    let limit: Double
    /// An amount of food cannot be 0; a nutrient can.
    let allowsZero: Bool

    init(_ value: Double? = nil, limit: Double, allowsZero: Bool = true, digits: Int = 1) {
        text = value.map { Self.text($0, digits: digits) } ?? ""
        self.limit = limit
        self.allowsZero = allowsZero
    }

    var isEmpty: Bool { text.allSatisfy(\.isWhitespace) }
    var problem: Problem? {
        if isEmpty { return nil }
        guard let v = NumberText.parse(text) else { return .notANumber }
        if v > limit { return .tooLarge }
        return v == 0 && !allowsZero ? .zero : nil
    }
    /// nil: empty or unusable.
    var value: Double? { problem == nil ? NumberText.parse(text) : nil }

    /// What to write under the field.
    var message: String? {
        switch problem {
        case nil: nil
        case .notANumber: String(localized: "Enter a number")
        case .zero: String(localized: "Enter a number above zero")
        case .tooLarge: String(localized: "No more than \(NumberText.app(limit))")
        }
    }

    mutating func set(_ value: Double?, digits: Int = 1) { text = value.map { Self.text($0, digits: digits) } ?? "" }

    /// Without thousands groups: "1,234" would be read back as 1.234.
    static func text(_ value: Double, digits: Int = 1) -> String {
        let v = NutritionMath.round(value, digits: digits)
        guard v != v.rounded() else { return String(Int(v)) }
        return String(v).replacingOccurrences(of: ".", with: AppLanguage.app == .en ? "." : ",")
    }
}

extension NumberInput {
    /// Grams or millilitres of one entry.
    static func amount(_ value: Double?) -> NumberInput { NumberInput(value, limit: 10_000, allowsZero: false) }
    /// Grams of one ingredient.
    static func ingredient(_ value: Double?) -> NumberInput { NumberInput(value, limit: 20_000, allowsZero: false) }
}

/// The nutrient fields of a form: what is typed, what it means, what is wrong.
struct NutrientInputs: Hashable {
    private(set) var fields: [Nutrient: NumberInput] = [:]
    private let limits: (kcal: Double, grams: Double)

    /// - Parameter limits: per 100 g no more than 10 000 kcal and 1 000 g, more is a slip of the finger; what is merely impossible
    ///   (1 500 kcal) is a warning, not an error. A whole plate may have more.
    init(_ values: Nutrients = Nutrients(), limits: (kcal: Double, grams: Double) = (10_000, 1_000)) {
        self.limits = limits
        for n in Nutrient.allCases { fields[n] = Self.field(values[n], n, limits) }
    }
    private static func field(_ value: Double?, _ n: Nutrient, _ limits: (kcal: Double, grams: Double)) -> NumberInput {
        NumberInput(value, limit: n == .kcal ? limits.kcal : limits.grams, digits: n == .salt ? 2 : 1)
    }

    subscript(_ n: Nutrient) -> NumberInput {
        get { fields[n] ?? Self.field(nil, n, limits) }
        set { fields[n] = newValue }
    }
    /// Empty fields stay unknown.
    var values: Nutrients {
        var out = Nutrients()
        for n in Nutrient.allCases { out[n] = self[n].value }
        return out
    }
    var isValid: Bool { Nutrient.allCases.allSatisfy { self[$0].problem == nil } }

    static func == (a: NutrientInputs, b: NutrientInputs) -> Bool { a.fields == b.fields }
    func hash(into hasher: inout Hasher) { hasher.combine(fields) }
}
