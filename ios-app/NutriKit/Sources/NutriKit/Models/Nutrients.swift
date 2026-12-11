import Foundation

/// The nutrients the diary knows, in the server's order. The raw value is the API field.
public enum Nutrient: String, CaseIterable, Codable, Sendable, Hashable {
    case kcal
    case protein = "protein_g"
    case fat = "fat_g"
    case saturatedFat = "sat_fat_g"
    case carbs = "carbs_g"
    case sugars = "sugars_g"
    case fiber = "fiber_g"
    case salt = "salt_g"

    /// The ones a person sees first; an unknown value here makes the day's "incomplete" note worth showing.
    public static let main: [Nutrient] = [.kcal, .protein, .fat, .carbs]
}

/// Values of the nutrients. nil means unknown and is shown as "—" or "?", never as 0. Carbs are without fiber (EU labels).
public struct Nutrients: Hashable, Sendable {
    public var kcal: Double?
    public var protein: Double?
    public var fat: Double?
    public var saturatedFat: Double?
    public var carbs: Double?
    public var sugars: Double?
    public var fiber: Double?
    public var salt: Double?

    public init(kcal: Double? = nil, protein: Double? = nil, fat: Double? = nil, saturatedFat: Double? = nil, carbs: Double? = nil,
                sugars: Double? = nil, fiber: Double? = nil, salt: Double? = nil) {
        self.kcal = kcal; self.protein = protein; self.fat = fat; self.saturatedFat = saturatedFat
        self.carbs = carbs; self.sugars = sugars; self.fiber = fiber; self.salt = salt
    }

    public subscript(_ n: Nutrient) -> Double? {
        get {
            switch n {
            case .kcal: kcal
            case .protein: protein
            case .fat: fat
            case .saturatedFat: saturatedFat
            case .carbs: carbs
            case .sugars: sugars
            case .fiber: fiber
            case .salt: salt
            }
        }
        set {
            switch n {
            case .kcal: kcal = newValue
            case .protein: protein = newValue
            case .fat: fat = newValue
            case .saturatedFat: saturatedFat = newValue
            case .carbs: carbs = newValue
            case .sugars: sugars = newValue
            case .fiber: fiber = newValue
            case .salt: salt = newValue
            }
        }
    }

    public var isEmpty: Bool { Nutrient.allCases.allSatisfy { self[$0] == nil } }
    /// Every known nutrient through `transform`; unknown stays unknown.
    public func mapKnown(_ transform: (Nutrient, Double) -> Double?) -> Nutrients {
        var out = Nutrients()
        for n in Nutrient.allCases { if let v = self[n] { out[n] = transform(n, v) } }
        return out
    }
}

extension Nutrients: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        self.init()
        for n in Nutrient.allCases { self[n] = c.number(AnyKey(n.rawValue)) }
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        for n in Nutrient.allCases { try c.encodeIfPresent(self[n], forKey: AnyKey(n.rawValue)) }
    }
}

public enum Meal: String, CaseIterable, Codable, Sendable, Hashable {
    case breakfast, lunch, dinner, snack

    /// A meal this version does not know is shown with the snacks.
    public init(from decoder: Decoder) throws {
        self = Meal(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .snack
    }
    /// The meal of an hour (0...23): 4-11 breakfast, 11-16 lunch, 16-22 dinner, otherwise a snack. Same as on the server.
    public static func forHour(_ hour: Int) -> Meal {
        switch hour {
        case 4..<11: .breakfast
        case 11..<16: .lunch
        case 16..<22: .dinner
        default: .snack
        }
    }
}
