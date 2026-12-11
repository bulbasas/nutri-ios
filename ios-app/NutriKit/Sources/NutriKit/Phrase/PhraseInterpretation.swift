import Foundation

/// A phrase split into foods by a model on the phone. The model only splits: calories come from the food base, never from the model.
/// `FoodLogDraft(_:language:)` checks it and turns it into a draft.
public struct PhraseInterpretation: Codable, Hashable, Sendable {
    public struct Item: Codable, Hashable, Sendable {
        /// As the person wrote it, without the amount.
        public var name: String
        /// nil: not named. The draft then takes what the phrase says, or a usual amount for the person to check.
        public var amount: Double?
        /// "g", "ml", "kg", "l", "piece", "slice", "cup", "tablespoon" ...; a word in any of the three languages will do. nil with an amount: pieces.
        public var unit: String?

        public init(name: String, amount: Double? = nil, unit: String? = nil) { self.name = name; self.amount = amount; self.unit = unit }
    }
    /// The phrase itself: the day and the meal are read from it.
    public var phrase: String
    public var items: [Item]

    public init(phrase: String, items: [Item]) { self.phrase = phrase; self.items = items }
}

public enum PhraseModelState: Sendable, Hashable {
    case ready
    /// An iOS without the model, or an iPhone without Apple Intelligence.
    case notSupported
    /// Apple Intelligence is off in Settings.
    case turnedOff
    /// The model is still being downloaded: try later.
    case notReady
    /// The model does not know the language. In iOS 27 that is so for Russian and Lithuanian.
    case language
}

/// The model on the phone (FoundationModels in the app). An addition only: `PhraseParser` works everywhere, offline and in all three languages.
public protocol PhraseInterpreter: Sendable {
    /// Ask for every language separately. Anything but `.ready` means: use `PhraseParser`.
    func state(for language: AppLanguage) -> PhraseModelState
    /// On any failure `PhraseParser` is the way on.
    func interpret(_ phrase: String, language: AppLanguage) async throws -> PhraseInterpretation
}

extension FoodLogDraft {
    /// Checks what the model has made of the phrase. Foods the phrase does not mention are dropped, amounts it does not name are marked for a check,
    /// an amount it leaves out is the phrase's own or a usual one; if nothing is left, `PhraseParser` reads the phrase instead. Then call `findFoods`.
    public init(_ interpretation: PhraseInterpretation, language: AppLanguage) {
        let parsed = PhraseParser.draft(from: interpretation.phrase, language: language)
        let said = TextNormalizer.words(interpretation.phrase)
        var items: [Item] = []
        for i in interpretation.items.prefix(PhraseParser.maxItems) {
            let name = TextNormalizer.clean(i.name, max: 200), words = WordForms.content(name)
            guard words.contains(where: { w in said.contains { FoodMatcher.likeness(w, $0) >= 0.9 } }) else { continue }
            let twin = parsed.items.first { WordForms.content($0.name) == words }
            var amount: PhraseAmount?
            if let n = i.amount {
                if n > 0, n.isFinite {
                    let spoken = SpokenAmount(count: n, unit: i.unit.flatMap(Self.unit))
                    amount = spoken.phrase(name)
                    // The same number of the same unit, read without the model.
                    if let a = amount, !parsed.items.contains(where: { $0.amount.map { $0.unit == a.unit && !$0.isAssumed && abs($0.count - a.count) < 0.01 } ?? false }) {
                        amount?.isApproximate = true
                    }
                }
            } else if let twin {
                // No amount: what the phrase itself says of this food.
                amount = twin.amount
            } else {
                amount = .assumed(name)
            }
            var item = Item(name: name, grams: nil, estimate: twin?.estimate, amount: amount, meal: twin?.meal ?? (parsed.items.allSatisfy { $0.meal == parsed.items.first?.meal } ? parsed.items.first?.meal : nil),
                            searchQueries: WordForms.searchQueries(name, language))
            item.weigh()
            items.append(item)
        }
        self.init(items: items.isEmpty ? parsed.items : items, source: items.isEmpty ? parsed.source : .aiText, dayOffset: parsed.dayOffset)
    }
    /// A model's "piece" is a whole thing, while a person's "a piece of bread" is a slice.
    private static func unit(_ text: String) -> PhraseLexicon.UnitWord? {
        let u = TextNormalizer.fold(text).trimmingCharacters(in: CharacterSet(charactersIn: " ."))
        if u == "piece" || u == "pieces" { return .init(unit: .piece) }
        return PhraseLexicon.unit(u) ?? PhraseUnit.allCases.first { $0.rawValue.lowercased() == u }.map { .init(unit: $0) }
    }
}
