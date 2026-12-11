import NutriKit
import SwiftUI

extension Nutrient {
    static let macros: [Nutrient] = [.protein, .fat, .carbs]

    /// Always next to the name, never the only sign.
    var color: Color {
        switch self {
        case .kcal: Theme.yolk
        case .protein: Theme.protein
        case .fat: Theme.fat
        case .carbs: Theme.carbs
        default: Theme.ink2
        }
    }
}

/// A thin round bar: the known part solid, the unknown one paler with soft stripes.
struct MiniBar: View, Animatable {
    private var share: Double
    private let hasUnknown: Bool
    private let height: CGFloat
    private let color: Color

    init(share: Double, hasUnknown: Bool = false, height: CGFloat = 6, color: Color = Theme.ink) {
        self.share = share
        self.hasUnknown = hasUnknown
        self.height = height
        self.color = color
    }

    nonisolated var animatableData: Double {
        get { share }
        set { share = newValue }
    }

    var body: some View {
        let painter = MiniBarPainter(share: min(1, max(0, share)), hasUnknown: hasUnknown, color: color)
        Canvas { context, box in painter.draw(context, box) }
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

private struct MiniBarPainter {
    let share: Double
    let hasUnknown: Bool
    let color: Color

    func draw(_ context: GraphicsContext, _ box: CGSize) {
        context.fill(piece(to: box.width, box), with: .color(color.opacity(0.16)))
        let tail: CGFloat = hasUnknown ? 10 : 0
        // The striped piece keeps its width at the right edge too.
        let end = max(0, min(share * box.width, box.width - tail))
        if hasUnknown { drawTail(context, box, from: end, to: end + tail) }
        if end > 0 { context.fill(piece(to: max(end, box.height), box), with: .color(color)) }
    }

    private func drawTail(_ context: GraphicsContext, _ box: CGSize, from start: CGFloat, to end: CGFloat) {
        var inside = context
        inside.clip(to: piece(to: end, box))
        inside.fill(Path(CGRect(x: start, y: 0, width: end - start, height: box.height)), with: .color(color.opacity(0.3)))
        var lines = Path()
        for x in DayRulerLayout.hatchStarts(from: start, to: end, height: box.height, pitch: 3) {
            lines.move(to: CGPoint(x: x, y: box.height))
            lines.addLine(to: CGPoint(x: x + box.height, y: 0))
        }
        inside.stroke(lines, with: .color(color.opacity(0.7)), style: StrokeStyle(lineWidth: 1))
    }
    private func piece(to end: CGFloat, _ box: CGSize) -> Path {
        Path(roundedRect: CGRect(x: 0, y: 0, width: end, height: box.height), cornerRadius: box.height / 2)
    }
}

/// Protein, fat and carbs side by side: the name, the grams, a bar in the color of the nutrient, and what is left. With accessibility text
/// sizes they stand under each other. Without targets only the names and the grams are left.
///
///     MacroBars(values: MacroValue.all(totals: day.totals, goals: day.goals, incomplete: day.incomplete))
struct MacroBars: View {
    enum Note {
        /// "101 g to go": a day.
        case rest
        /// "91 %": an average.
        case percent
    }
    let values: [MacroValue]
    var note = Note.rest
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.s4) {
                ForEach(values) { MacroColumn(title: $0.nutrient.title, value: $0, note: text($0)) }
            }
        } else {
            HStack(alignment: .top, spacing: Space.s3) {
                // Four in a row, with the fibre: "Angliavandeniai" has no room there.
                ForEach(values) { MacroColumn(title: values.count > 3 ? $0.nutrient.shortTitle : $0.nutrient.title, value: $0, note: text($0)) }
            }
        }
    }
    private func text(_ value: MacroValue) -> String? { note == .rest ? value.restText : value.percentText }
}

private struct MacroColumn: View {
    let title: String
    let value: MacroValue
    let note: String?
    /// The least room for the number and the target in one line. The same for every column, so that the bars stay at one height.
    @ScaledMetric(relativeTo: .caption) private var lineRoom: CGFloat = 60

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(Typo.caption)
                .foregroundStyle(Theme.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            // In one line "≥ 130 / 173 g" would be cut on a narrow screen with large text: there the target goes under the number.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 3) { amount }
                    .frame(idealWidth: value.goal == nil ? 0 : lineRoom, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) { amount }
            }
            if value.goal != nil {
                MiniBar(share: value.share, hasUnknown: value.hasUnknown, height: 8, color: value.nutrient.color)
                    .fillAnimation(value.share)
                    .padding(.top, 5)
                    .padding(.bottom, 6)
            }
            if let note {
                Text(verbatim: note)
                    .font(Typo.micro)
                    .foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [value.spoken, note].compactMap { $0 }.joined(separator: ", ")))
    }

    @ViewBuilder
    private var amount: some View {
        MarkedText(value.eaten, .m)
        if !unit.isEmpty {
            Text(verbatim: unit)
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }
    /// "/ 173 g"; "g" without a target; nothing after "—".
    private var unit: String {
        if let goal = value.goal { return "/ " + NumberText.app(goal) + "\u{A0}" + Wording.gram }
        return value.eaten.isUnknown ? "" : Wording.gram
    }
}

/// One macro as a row: "P ▬▬▬ ≥ 72 / 130". The medium widget.
struct MacroRow: View {
    let value: MacroValue

    var body: some View {
        HStack(alignment: .center, spacing: Space.s2) {
            Text(verbatim: value.nutrient.letter)
                .font(Typo.caption)
                .frame(minWidth: 14, alignment: .leading)
            if value.goal != nil {
                MiniBar(share: value.share, hasUnknown: value.hasUnknown, color: value.nutrient.color)
            } else {
                Spacer(minLength: 0)
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                MarkedText(value.eaten, .s, color: .primary)
                Text(verbatim: value.goal.map { "/ " + NumberText.app($0) } ?? Wording.gram)
                    .numberStyle(.xs)
                    .foregroundStyle(Theme.ink2)
            }
            .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: value.spoken))
    }
}

extension MacroValue {
    /// For previews.
    static let samples = MacroValue.all(totals: Nutrients(protein: 72, fat: 59, carbs: nil),
                                        goals: Goals(kcal: 2300, protein: 130, fat: 75, carbs: 260), incomplete: [.protein, .carbs])
}

#Preview("Macros") {
    let goals = Goals(kcal: 2300, protein: 130, fat: 75, carbs: 260)
    VStack(spacing: Space.s4) {
        MacroBars(values: MacroValue.samples).card()
        MacroBars(values: MacroValue.all(totals: Nutrients(protein: 130, fat: 89, carbs: 147), goals: goals, incomplete: [])).card()
        MacroBars(values: MacroValue.all(totals: Nutrients(protein: 118, fat: 71, carbs: 244), goals: goals, incomplete: []), note: .percent).card()
        MacroBars(values: MacroValue.all(totals: Nutrients(protein: 7.2, fat: 80, carbs: 147), goals: nil, incomplete: [])).card()
        VStack(spacing: Space.s1) { ForEach(MacroValue.samples) { MacroRow(value: $0) } }
            .frame(width: 180)
    }
    .padding(Space.s5)
    .background(Theme.bg)
}

#Preview("Macros: narrow, large text") {
    MacroBars(values: MacroValue.samples)
        .card()
        .frame(width: 280)
        .background(Theme.bg)
        .dynamicTypeSize(.xxxLarge)
}

#Preview("Macros: accessibility size") {
    MacroBars(values: MacroValue.samples)
        .card()
        .padding(Space.s5)
        .background(Theme.bg)
        .dynamicTypeSize(.accessibility2)
}
