// The geometry of the pictures of vitamins, worked out without drawing, so it can be tested. The same proportions as on the site (Nutrients.tsx).
import Foundation
import NutriKit

/// One column for each vitamin and mineral, in points from the left; the line of the norm crosses them at four fifths of the height.
struct CombLayout: Hashable, Sendable {
    struct Column: Hashable, Sendable {
        let code: String
        let x: Double
        let width: Double
        /// 0...1 of the height. nil: nobody knows the value, the column is only an outline.
        let fill: Double?
        let isReached: Bool
        /// A part of the food does not know the value: the top is hatched.
        let hasUnknown: Bool
    }
    /// The columns end at 125% of the norm: above it nothing more has to be seen.
    static let top = 1.25
    /// The height of the line, 0...1.
    static let norm = 1 / top

    let columns: [Column]
    /// Where vitamins and minerals stand: each has its own piece of the line.
    let groups: [ClosedRange<Double>]

    init(_ groups: [[NutrientRow]], width: Double, gap: Double = 2, groupGap: Double = 12) {
        let shown = groups.filter { !$0.isEmpty }, count = shown.reduce(0) { $0 + $1.count }
        let gaps = Double(count - shown.count) * gap + Double(max(0, shown.count - 1)) * groupGap
        let column = count > 0 ? (width - gaps) / Double(count) : 0
        guard column > 0 else {
            columns = []
            self.groups = []
            return
        }
        var all: [Column] = [], pieces: [ClosedRange<Double>] = [], x = 0.0
        for rows in shown {
            let start = x
            for row in rows {
                all.append(Column(code: row.id, x: x, width: column, fill: row.percent.map { min(Self.top, max(0, $0 / 100)) / Self.top },
                                  isReached: row.isReached, hasUnknown: row.isLowerBound))
                x += column + gap
            }
            x -= gap
            pieces.append(start...max(start, x))
            x += groupGap
        }
        columns = all
        self.groups = pieces
    }
    /// Vitamins, then minerals.
    init(_ table: NutrientTable, width: Double) { self.init([table.main(.vitamins), table.main(.minerals)], width: width) }
}

/// The bar of one nutrient: the mark of the norm stands at three quarters, so more than the norm can be seen too.
struct NormBarLayout: Hashable, Sendable {
    static let end = 1.33
    /// Where the mark is, 0...1 of the width.
    static let norm = 1 / end

    /// 0...1 of the width. nil: the value is unknown, the bar is only an outline.
    let fill: Double?
    let isReached: Bool
    let hasUnknown: Bool

    /// nil: without a norm there is nothing to measure.
    init?(_ row: NutrientRow) {
        guard row.norm?.value != nil else { return nil }
        fill = row.value == nil ? nil : min(Self.end, max(0, (row.percent ?? 0) / 100)) / Self.end
        isReached = row.isReached
        hasUnknown = row.isLowerBound
    }
}

/// "Where the numbers come from": one bar, each part as wide as its share of the calories.
enum OriginLayout {
    /// The widths of the parts. A part that is there is seen, however small it is: the others give it room.
    static func widths(_ shares: [Double], in width: Double, gap: Double = 3, least: Double = 6) -> [Double] {
        let free = width - gap * Double(max(0, shares.count - 1)), total = shares.reduce(0, +)
        guard !shares.isEmpty, free > 0, total > 0 else { return shares.map { _ in 0 } }
        let plain = shares.map { $0 / total * free }
        let small = plain.filter { $0 < least }, large = plain.reduce(0, +) - small.reduce(0, +), left = free - Double(small.count) * least
        guard left > 0, large > 0 else { return shares.map { _ in free / Double(shares.count) } }
        return plain.map { $0 < least ? least : $0 / large * left }
    }
}
