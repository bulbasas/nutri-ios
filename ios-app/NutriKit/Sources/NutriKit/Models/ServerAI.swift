import Foundation

/// What the server's own AI made of a photo or a phrase. Always a draft: the person checks it before anything is logged.
public enum AIAnalysis: Hashable, Sendable {
    case label(AILabel)
    /// A plate or a phrase.
    case meal(FoodLogDraft)
}

public struct AILabel: Hashable, Sendable {
    public var food: FoodDraft
    public var photoID: String?
    /// One sentence of the AI for the person, in their language.
    public var comment: String
    /// The server's texts in English; `food.warnings` gives the same checks for the app's own texts.
    public var warnings: [String]
    /// The product of this barcode, already known to the server: offer it first.
    public var existing: Food?
}

/// This month's use of the server's AI (GET /ai/usage).
public struct AIUsage: Decodable, Hashable, Sendable {
    public var isEnabled: Bool
    public var spentUSD: Double
    public var budgetUSD: Double
    public var calls: Int

    enum CodingKeys: String, CodingKey { case isEnabled = "enabled", spentUSD = "spent_usd", budgetUSD = "budget_usd", calls }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = c.flag(.isEnabled) ?? false
        spentUSD = c.number(.spentUSD) ?? 0
        budgetUSD = c.number(.budgetUSD) ?? 0
        calls = c.int(.calls) ?? 0
    }
}

extension AIAnalysis: Decodable {
    private struct Item: Decodable {
        let item: FoodLogDraft.Item
        enum CodingKeys: String, CodingKey { case name, grams, kcal, confidence, candidates, selected }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let all = try Nutrients(from: decoder)
            let candidates: [Food] = c.list(.candidates)
            let selected = c.text(.selected)
            item = FoodLogDraft.Item(name: try c.requiredText(.name), grams: c.number(.grams),
                                     estimate: Nutrients(kcal: all.kcal, protein: all.protein, fat: all.fat, carbs: all.carbs),
                                     confidence: c.text(.confidence).flatMap(FoodLogDraft.Confidence.init(rawValue:)) ?? .low,
                                     candidates: candidates, selectedFoodID: candidates.contains { $0.id == selected } ? selected : nil)
        }
    }
    enum CodingKeys: String, CodingKey { case kind, comment, photoID = "photo_id", food, warnings, existing, items }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let comment = c.text(.comment) ?? "", photo = c.text(.photoID), kind = try c.requiredText(.kind)
        if kind == "label" {
            self = .label(AILabel(food: try c.decode(FoodDraft.self, forKey: .food), photoID: photo, comment: comment, warnings: c.list(.warnings),
                                  existing: c.maybe(.existing)))
        } else {
            let items: [Item] = try c.requiredList(.items)
            self = .meal(FoodLogDraft(items: items.map(\.item), comment: comment, photoID: photo, source: kind == "text" ? .aiText : .aiPhoto))
        }
    }
}
