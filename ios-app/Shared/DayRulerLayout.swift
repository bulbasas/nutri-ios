// The geometry of the day ruler: where everything is, as a part of the width (0...1). No SwiftUI here: tested on Linux.
// The drawing is in DayRuler.swift and, bent into an arc, in Dial.swift.
import Foundation
import NutriKit

struct DayRulerLayout: Hashable, Sendable {
    /// A piece of a meal in the order of the journal. Calories that are not known do not appear here: see `hasUnknown`.
    struct Part: Hashable, Sendable {
        var kcal: Double
        var isByAI: Bool
        init(_ kcal: Double, isByAI: Bool = false) { self.kcal = kcal; self.isByAI = isByAI }
    }
    struct Span: Hashable, Sendable {
        var start: Double
        var end: Double
    }
    struct Tick: Hashable, Sendable {
        var position: Double
        var kcal: Double
        /// Long and, where there is room, with a number.
        var isMajor: Bool
    }
    struct Label: Hashable, Sendable {
        var kcal: Double
        /// The left edge, in points.
        var x: Double
        var isGoal: Bool
    }

    /// The open, hatched end of a day with unknown calories always has the same width: how much is missing is not known.
    static let unknownWidth = 0.07

    /// Where each meal ends, in the order given; an empty meal ends where the previous one does.
    let mealEnds: [Double]
    /// The end of what is known to be eaten.
    let fillEnd: Double
    /// The end of the hatched piece; equal to `fillEnd` when everything is known.
    let hatchEnd: Double
    /// The target's mark: 1 is the right edge of the ruler, less when the target is inside it. nil: no target.
    let goal: Double?
    /// The pieces written by the AI; neighbours are joined.
    let aiSpans: [Span]
    /// The calories at the right edge; 0 for an empty ruler without a target.
    let maxKcal: Double
    let goalKcal: Double?
    let eatenKcal: Double

    /// - Parameters:
    ///   - meals: the known calories, meal by meal. A day keeps the same number of meals, so the pieces can grow smoothly.
    ///   - hasUnknown: at least one entry does not know its calories.
    init(meals: [[Part]], goal: Double?, hasUnknown: Bool) {
        let clean = meals.map { $0.map { Part(Self.positive($0.kcal), isByAI: $0.isByAI) } }
        let eaten = clean.reduce(0) { $0 + $1.reduce(0) { $0 + $1.kcal } }
        let target = goal.map(Self.positive).flatMap { $0 > 0 ? $0 : nil }
        // The known part leaves room for the hatched one, so the hatched one never loses its width at the edge.
        let room = hasUnknown ? 1 - Self.unknownWidth : 1
        let scale = max(target ?? 0, eaten / room)
        func place(_ kcal: Double) -> Double { scale > 0 ? min(1, kcal / scale) : 0 }

        var ends: [Double] = [], spans: [Span] = []
        var sum = 0.0, isOpen = false
        for meal in clean {
            for part in meal where part.kcal > 0 {
                let start = place(sum), end = place(sum + part.kcal)
                if part.isByAI {
                    if isOpen { spans[spans.count - 1].end = end } else { spans.append(Span(start: start, end: end)) }
                }
                isOpen = part.isByAI
                sum += part.kcal
            }
            ends.append(place(sum))
        }
        mealEnds = ends
        aiSpans = spans
        fillEnd = place(eaten)
        hatchEnd = hasUnknown ? min(1, place(eaten) + Self.unknownWidth) : place(eaten)
        self.goal = target.map(place)
        maxKcal = scale
        goalKcal = target
        eatenKcal = eaten
    }

    /// What the widgets have: the sums of the meals and the stretches the AI has logged.
    init(_ scale: DayScale, goal: Double?) {
        var meals: [[Part]] = []
        var start = 0.0
        for part in scale.parts {
            let end = start + Self.positive(part.kcal ?? 0)
            // A meal is cut where the AI begins and ends.
            var edges = [start, end]
            for span in scale.aiSpans { edges += [span.from, span.to].filter { $0 > start && $0 < end } }
            edges.sort()
            var pieces: [Part] = []
            for (a, b) in zip(edges, edges.dropFirst()) where b > a {
                let middle = (a + b) / 2
                pieces.append(Part(b - a, isByAI: scale.aiSpans.contains { $0.from <= middle && middle < $0.to }))
            }
            meals.append(pieces)
            start = end
        }
        self.init(meals: meals, goal: goal, hasUnknown: scale.parts.contains(where: \.isIncomplete))
    }
    init(_ snapshot: DiarySnapshot) { self.init(snapshot.scale, goal: snapshot.goalKcal) }

    /// A day of the diary, entry by entry, so the line of the AI is there too.
    init(_ day: DiaryDay) {
        let meals = Meal.allCases.map { meal in
            day.entries(of: meal).compactMap { entry in entry.nutrients.kcal.map { Part($0, isByAI: entry.isByAI) } }
        }
        self.init(meals: meals, goal: day.goals?.kcal, hasUnknown: day.isIncomplete(.kcal))
    }

    var hasUnknown: Bool { hatchEnd > fillEnd }
    /// Over the target by more than 10 %: red. Up to that the day is on target, the same rule as in Progress (`TargetDays`).
    var isOver: Bool { goalKcal.map { TargetDays.isOver(eatenKcal, goal: $0) } ?? false }

    /// Every 100 kcal, long ones every 500; a very long ruler takes bigger steps.
    var ticks: [Tick] {
        guard maxKcal > 0 else { return [] }
        var step = 100.0
        for factor in [2.0, 2.5, 2, 2, 2.5, 2, 2, 2.5] where maxKcal / step > 50 { step *= factor }
        let count = Int(min(maxKcal / step + 1e-9, 60))
        return (0...count).map { Tick(position: min(1, Double($0) * step / maxKcal), kcal: Double($0) * step, isMajor: $0 % 5 == 0) }
    }

    /// The numbers under the long ticks that fit into `width` points without touching each other. The target comes first, then zero,
    /// then the rest from left to right.
    func labels(width: Double, gap: Double = 8, labelWidth: (Double) -> Double) -> [Label] {
        guard width > 0, maxKcal > 0 else { return [] }
        func box(_ kcal: Double, at position: Double, isGoal: Bool) -> (label: Label, end: Double) {
            let w = labelWidth(kcal)
            let x = max(0, min(width - w, position * width - w / 2))
            return (Label(kcal: kcal, x: x, isGoal: isGoal), x + w)
        }
        var placed: [(label: Label, end: Double)] = []
        if let goal, let goalKcal { placed.append(box(goalKcal, at: goal, isGoal: true)) }
        for tick in ticks where tick.isMajor {
            let b = box(tick.kcal, at: tick.position, isGoal: false)
            let fits = placed.allSatisfy { b.end + gap <= $0.label.x || $0.end + gap <= b.label.x }
            if fits { placed.append(b) }
        }
        return placed.map(\.label).sorted { $0.x < $1.x }
    }

    /// Borders between the meals worth drawing: not at the edges and not closer than `minGap` points to each other.
    static func dividers(_ mealEnds: [Double], width: Double, minGap: Double = 4) -> [Double] {
        var out: [Double] = []
        var last = 0.0
        for end in mealEnds where (end - last) * width >= minGap && (1 - end) * width >= minGap {
            out.append(end)
            last = end
        }
        return out
    }

    /// The borders between the meals on the dial, as shares of its arc: only where both pieces are long enough to be told apart.
    static func cuts(_ mealEnds: [Double], fill: Double, least: Double = 0.03) -> [Double] {
        var out: [Double] = []
        for end in mealEnds where end - (out.last ?? 0) > least && fill - end > least { out.append(end) }
        return out
    }

    /// The x of the lower ends of the hatch lines that cross a box; each line goes up and to the right by the height of the box.
    /// `pitch` is the distance between the lines, measured across them.
    static func hatchStarts(from start: Double, to end: Double, height: Double, pitch: Double) -> [Double] {
        guard end > start, height > 0, pitch > 0 else { return [] }
        let step = pitch * 2.0.squareRoot()
        // Counted from a multiple of the step, so the lines stand still while the box moves.
        let first = ((start - height) / step).rounded(.down) * step
        return Array(stride(from: first, to: end, by: step))
    }

    private static func positive(_ v: Double) -> Double { v.isFinite && v > 0 ? v : 0 }
}

extension DiaryEntry {
    /// Logged through an AI connection. An older server does not name the connection: the source tells it then.
    var isByAI: Bool { loggedBy != nil || source == .mcp }
}
