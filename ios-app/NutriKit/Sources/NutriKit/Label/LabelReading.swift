import Foundation

/// What a nutrition label says. Only what was read for certain is here: anything doubtful is nil and named in `issues`.
public struct LabelReading: Hashable, Sendable {
    public enum Issue: Hashable, Sendable {
        /// No nutrition table in the text: take the photo again, closer.
        case noTable
        /// Values are there, but not for how many grams. `printed` has them; ask the person and call `printed(for:)`.
        case basisUnknown
        /// Only values per serving, and the label does not say what a serving weighs. Ask for the weight and call `printed(for:)`.
        case servingWeightUnknown
        /// Only values per serving: counted over to 100 g (ml), so they are a little less exact.
        case convertedFromServing(Double)
        /// The label has it, but the number cannot be trusted: misread, a range, or at odds with the other numbers.
        case unclear(Nutrient)
        /// The label has kilojoules only, the calories come from them.
        case energyFromKilojoules
        /// The label has sodium, the salt comes from it.
        case saltFromSodium
    }

    /// Per 100 g or 100 ml. nil: not on the label or not certain.
    public var per100: Nutrients
    /// 100 g or 100 ml. nil: the label does not say, and `per100` is empty.
    public var basis: FoodBasis?
    /// "<0,5 g" and "less than 0.5 g": the value is the bound, the real one is smaller.
    public var upperBounds: Set<Nutrient>
    /// The weight of a serving, if the label names it.
    public var servingGrams: Double?
    /// The numbers as they stand on the label, when it is not known for how many grams. Otherwise empty.
    public var printed: Nutrients
    public var issues: [Issue]

    public init(per100: Nutrients = Nutrients(), basis: FoodBasis? = nil, upperBounds: Set<Nutrient> = [], servingGrams: Double? = nil,
                printed: Nutrients = Nutrients(), issues: [Issue] = []) {
        self.per100 = per100; self.basis = basis; self.upperBounds = upperBounds; self.servingGrams = servingGrams
        self.printed = printed; self.issues = issues
    }

    /// The label arithmetic, as on the server: warnings only, the person decides.
    public var warnings: [LabelWarning] { LabelWarning.check(per100) }
    /// Calories, protein, fat and carbs that are still to be typed in.
    public var missing: [Nutrient] { Nutrient.main.filter { per100[$0] == nil } }

    /// The person has said what the `printed` numbers are for: 100 (g or ml), or the weight of a serving.
    public func printed(for grams: Double, _ basis: FoodBasis = .g) -> LabelReading {
        guard grams > 0, grams.isFinite, !printed.isEmpty else { return self }
        var r = self
        r.issues.removeAll { $0 == .basisUnknown || $0 == .servingWeightUnknown }
        r.basis = basis
        r.printed = Nutrients()
        if grams != 100 { r.servingGrams = grams; r.issues.append(.convertedFromServing(grams)) }
        (r.per100, r.issues) = LabelParser.possible(LabelParser.per100(printed, from: grams), basis, r.issues)
        return r
    }

    /// The form of a new own food. `language` names the serving.
    public func draft(barcode: String? = nil, name: String = "", language: AppLanguage = .en) -> FoodDraft {
        let serving = switch language { case .ru: "порция"; case .lt: "porcija"; default: "serving" }
        let portions = servingGrams.map { $0 > 0 && $0 <= 2000 && $0 != 100 ? [FoodPortion(name: serving, grams: $0)] : [] } ?? []
        return FoodDraft(name: name, barcode: Barcode.normalized(barcode), basis: basis ?? .g, per100: per100, portions: portions)
    }
}
