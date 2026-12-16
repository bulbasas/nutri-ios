// The words of vitamins and minerals. The same ones as on the site (i18n.ts); ru and lt are in apps-shared/i18n/ui-nutrients.json.
import Foundation
import NutriKit

enum NutrientText {
    static func unit(_ unit: NutrientCatalogue.Unit) -> String {
        switch unit {
        case .kcal: Wording.kcal
        case .grams: Wording.gram
        case .milligrams: String(localized: "mg")
        case .micrograms: String(localized: "µg")
        default: unit.rawValue
        }
    }
    /// "1.7 mg", "≥ 23 µg", "—" without a unit.
    static func amount(_ value: Double?, _ unit: NutrientCatalogue.Unit, isLowerBound: Bool = false) -> String {
        let number = NumberText.app.significant(value, isLowerBound: isLowerBound)
        return value == nil ? number : number + "\u{A0}" + Self.unit(unit)
    }
    static func name(_ row: NutrientRow) -> String { row.item.name(.app) }

    /// The number at the right of a row: "≥ 17%" of the norm, or the amount of what has no norm. `isApproximate`: "≈ 17%", the values of an
    /// estimate or of similar foods.
    static func number(_ row: NutrientRow, isApproximate: Bool = false) -> String {
        let sign = isApproximate && !row.isLowerBound && (row.value != nil || row.percent != nil) ? "≈\u{A0}" : ""
        guard let percent = row.percent else { return sign + amount(row.value, row.item.unit, isLowerBound: row.isLowerBound) }
        return sign + NumberText.app.percent(percent, isLowerBound: row.isLowerBound)
    }
    /// Under the bar: "≥ 0.9 of 1.2 mg · known for 60% of the calories · estimated by an AI: 0.3 mg". Empty when there is nothing to add.
    static func details(_ row: NutrientRow, isSpoken: Bool = false) -> String {
        let unit = row.item.unit
        var parts: [String] = []
        if let value = row.value {
            if let norm = row.norm?.value {
                let has = NumberText.app.like(value, norm: norm, isLowerBound: row.isLowerBound && !isSpoken)
                let needs = NumberText.app.like(norm, norm: norm) + "\u{A0}" + Self.unit(unit)
                let words = String(localized: "\(has) of \(needs)")
                parts.append(row.isLowerBound && isSpoken ? String(localized: "at least \(words)") : words)
            }
        } else {
            parts.append(row.isBlank ? String(localized: "about 0 in the known entries, not enough data") : String(localized: "no data in the tables"))
        }
        if let share = row.knownShare { parts.append(String(localized: "known for \(NumberText.app.percent(share)) of the calories")) }
        if let estimated = row.estimated { parts.append(String(localized: "estimated by an AI: \(amount(estimated, unit))")) }
        return parts.joined(separator: isSpoken ? ", " : " · ")
    }
    static func excess(_ row: NutrientRow) -> String? {
        switch row.excess {
        case .upperLimit(let limit): String(localized: "above the upper limit of \(amount(limit, row.item.unit))")
        case .riskLimit(let limit): String(localized: "above the recommended limit of \(amount(limit, row.item.unit))")
        case nil: nil
        }
    }
    /// The signs as words: "Vitamin D, at least 17%, at least 2.5 of 15 µg".
    static func spoken(_ row: NutrientRow, isApproximate: Bool = false) -> String {
        var parts = [name(row)]
        if row.value != nil || row.percent != nil {
            let number = row.percent.map { NumberText.app.percent($0) } ?? amount(row.value, row.item.unit)
            parts.append(row.isLowerBound ? String(localized: "at least \(number)") : isApproximate ? String(localized: "about \(number)") : number)
        } else {
            parts.append(String(localized: "unknown"))
        }
        parts.append(details(row, isSpoken: true))
        if let excess = excess(row) { parts.append(excess) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// "5 of 27 reach the norm"
    static func reached(_ table: NutrientTable) -> String { String(localized: "\(table.reachedCount) of \(table.main.count) reach the norm") }
    /// "2 of 14"
    static func reached(_ table: NutrientTable, _ group: NutrientCatalogue.Group) -> String {
        String(localized: "\(table.reachedCount(group)) of \(table.main(group).count)")
    }
    /// "Lowest: vitamin D 17%, iodine at least 24%": the line has room for the sign in words. nil: nothing is under the norm, or too little is
    /// known to say so.
    static func lowest(_ table: NutrientTable) -> String? {
        let names = table.furthest.map { row in
            let name = row.item.name.inside(.app)
            guard row.isLowerBound, let percent = row.percent else { return name + " " + number(row) }
            return name + " " + String(localized: "at least \(NumberText.app.percent(percent))")
        }
        let list = names.joined(separator: ", ")
        return list.isEmpty ? nil : String(localized: "Lowest: \(list)")
    }
    /// "10 substances · fibre 13 g, sugars 30 g"
    static func summary(_ group: NutrientTable.OtherGroup) -> String {
        let count = String(localized: "\(group.rows.count) substances")
        guard !group.highlights.isEmpty else { return count }
        return count + " · " + group.highlights.map { row in
            row.item.name.inside(.app) + " " + amount(row.value, row.item.unit, isLowerBound: row.isLowerBound)
        }.joined(separator: ", ")
    }
    /// "≈ 1.2 mg · 45%"; "≥ 0.8 mg · 30%" for a dish that knows it only for some parts.
    static func source(_ source: NutrientRow.Source, _ unit: NutrientCatalogue.Unit) -> String {
        (source.isApproximate && !source.isLowerBound ? "≈\u{A0}" : "") + amount(source.amount, unit, isLowerBound: source.isLowerBound) + " · "
            + NumberText.app.percent(source.share)
    }
    /// The same aloud: "at least 0.8 mg, 30%".
    static func spokenSource(_ source: NutrientRow.Source, _ unit: NutrientCatalogue.Unit) -> String {
        let words = amount(source.amount, unit) + ", " + NumberText.app.percent(source.share)
        if source.isLowerBound { return String(localized: "at least \(words)") }
        return source.isApproximate ? String(localized: "about \(words)") : words
    }

    static func origin(_ kind: NutrientOrigin.Kind) -> String {
        switch kind {
        case .table: String(localized: "Full composition from tables")
        case .similar: String(localized: "Vitamins of similar foods")
        case .guess: String(localized: "AI estimate")
        case .none: String(localized: "Vitamins unknown")
        }
    }
    /// The foods behind a part of the day, three at most. Nothing for those whose numbers need no explanation.
    static func foods(_ origin: NutrientOrigin) -> String? {
        guard origin.kind != .table else { return nil }
        return origin.names.prefix(3).joined(separator: ", ") + (origin.names.count > 3 ? "…" : "")
    }
    /// nil: the food says its vitamins itself.
    static func similar(_ foods: [SimilarFood]) -> String? {
        let list = foods.names.joined(separator: ", ")
        return list.isEmpty ? nil : String(localized: "The vitamins are taken from laboratory tables for similar foods: \(list). This is approximate.")
    }
}
