import NutriKit
import SwiftUI

/// The day as a dial: the ruler (DayRulerLayout, the same rules) bent into an arc. Yellow is eaten, the thin cuts are the meals, the paler end
/// is what some entries do not know, red is over the target by more than 10 %; up to that the day is on target (`DayHeadline`), the arc
/// stays yellow and a cut marks the target. What is left stands in the middle, "1 750 of 2 300 eaten" in the opening below.
///
///     Dial(DayRulerLayout(day), eaten: day.totals.kcal, isIncomplete: day.isIncomplete(.kcal))
///
/// VoiceOver hears the day in words (`Wording.spokenDay`), never the drawing.
struct Dial: View {
    private let layout: DayRulerLayout
    private let headline: DayHeadline
    private let eaten: MarkedNumber
    private let spoken: String
    @Environment(\.dynamicTypeSize) private var typeSize

    /// `eaten` is nil when no entry knows its calories. The target is the one of the layout.
    init(_ layout: DayRulerLayout, eaten: Double?, isIncomplete: Bool) {
        self.layout = layout
        headline = DayHeadline(eaten: eaten, goal: layout.goalKcal, isIncomplete: isIncomplete)
        self.eaten = NumberText.app.marked(eaten, .sum(isIncomplete: isIncomplete))
        spoken = Wording.spokenDay(eaten: eaten, goal: layout.goalKcal, isIncomplete: isIncomplete)
    }

    var body: some View {
        // Very large words do not fit inside: they stand over and under the dial, the number stays in it.
        let isLarge = typeSize.isAccessibilitySize
        VStack(spacing: Space.s1) {
            if isLarge { title }
            DialArc(layout: layout)
                .fillAnimation(layout)
                .aspectRatio(DialPainter.size.width / DialPainter.size.height, contentMode: .fit)
                .overlay {
                    VStack(spacing: 0) {
                        if !isLarge { title }
                        MarkedText(headline.number, .hero, color: headline.color)
                            // The font keeps room for accents and tails; digits have neither.
                            .padding(.vertical, -Space.s1)
                        if !isLarge { unit }
                    }
                    .padding(.horizontal, 54)
                    .padding(.top, Space.s5)
                }
                .overlay(alignment: .bottom) {
                    if !isLarge { foot.padding(.horizontal, 60) }
                }
                .frame(maxWidth: 300)
            if isLarge {
                unit
                foot
            }
            if headline.value == nil {
                Text("Calories of the entries are unknown")
                    .font(Typo.caption)
                    .foregroundStyle(Theme.ink2)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    private var title: some View {
        Text(verbatim: headline.kind.title)
            .font(Typo.rowSub.weight(.semibold))
            .foregroundStyle(Theme.ink2)
    }
    private var unit: some View {
        // On target the number is how much over it the day is: the unit says so, the title does not.
        Text(headline.kind == .onTarget ? "kcal over target" : "kcal")
            .font(Typo.rowSub.weight(.semibold))
            .foregroundStyle(Theme.ink2)
    }
    @ViewBuilder
    private var foot: some View {
        if let goal = layout.goalKcal {
            Text("\(eaten.text) of \(NumberText.app(goal)) eaten")
                .font(Typo.caption)
                .foregroundStyle(Theme.ink2)
                .lineLimit(1)
                // In Russian and Lithuanian the target stands at the end: it must not be cut.
                .minimumScaleFactor(0.45)
        }
    }
}

// MARK: - The arc

private struct DialArc: View, Animatable {
    private var positions: RulerPositions
    private let layout: DayRulerLayout

    init(layout: DayRulerLayout) {
        positions = RulerPositions(values: [layout.fillEnd, layout.hatchEnd, layout.goal ?? 1] + layout.mealEnds)
        self.layout = layout
    }

    nonisolated var animatableData: RulerPositions {
        get { positions }
        set { positions = newValue }
    }

    var body: some View {
        let painter = DialPainter(positions: positions.values, layout: layout)
        Canvas { context, box in painter.draw(context, box) }
    }
}

/// Draws the dial. Not a view, so it can be called for every frame without any state.
private struct DialPainter {
    /// The sizes below are for a dial this wide; a larger one grows as a whole.
    static let size = CGSize(width: 260, height: 214)
    /// How far the arc goes, in degrees. The opening is at the bottom.
    private static let turn = 250.0
    private static let middle: CGFloat = 130, radius: CGFloat = 108, width: CGFloat = 20

    let fill: Double
    let hatch: Double
    let goal: Double
    let meals: [Double]
    let layout: DayRulerLayout

    init(positions: [Double], layout: DayRulerLayout) {
        fill = positions.count > 0 ? positions[0] : 0
        hatch = positions.count > 1 ? positions[1] : 0
        goal = positions.count > 2 ? positions[2] : 1
        meals = Array(positions.dropFirst(3))
        self.layout = layout
    }

    func draw(_ context: GraphicsContext, _ box: CGSize) {
        let scale = box.width / Self.size.width
        guard scale > 0 else { return }
        drawArc(context, scale, to: 1, color: Theme.ink.opacity(0.09))
        for tick in layout.ticks {
            let line = radial(at: tick.position, from: tick.isMajor ? 84 : 87, to: 90, scale)
            context.stroke(line, with: .color(Theme.ink3.opacity(tick.isMajor ? 0.8 : 0.35)), style: StrokeStyle(lineWidth: 1.5 * scale))
        }
        guard layout.goal != nil else {
            // Without a target there is nothing to measure against: the whole arc is pale once something is eaten.
            if fill > 0 { drawPale(context, scale, to: 1) }
            return
        }
        if hatch > fill { drawPale(context, scale, to: hatch) }
        // Red only over the target by more than 10 %; up to that the day is on target, as in Progress.
        if fill > goal, layout.isOver { drawArc(context, scale, to: fill, color: Theme.overFill) }
        drawArc(context, scale, to: layout.isOver ? min(fill, goal) : fill, color: Theme.yolk)
        var cuts = DayRulerLayout.cuts(meals, fill: fill)
        if fill > goal, !layout.isOver { cuts.append(goal) }
        for cut in cuts {
            let line = radial(at: cut, from: Self.radius - Self.width / 2, to: Self.radius + Self.width / 2, scale)
            context.stroke(line, with: .color(Theme.surface), style: StrokeStyle(lineWidth: 2.5 * scale))
        }
    }

    /// On the surface first, so that the track does not make it grey.
    private func drawPale(_ context: GraphicsContext, _ scale: CGFloat, to end: Double) {
        drawArc(context, scale, to: end, color: Theme.surface)
        drawArc(context, scale, to: end, color: Theme.yolk.opacity(0.45))
    }
    private func drawArc(_ context: GraphicsContext, _ scale: CGFloat, to end: Double, color: Color) {
        guard end > 0.001 else { return }
        var arc = Path()
        arc.addRelativeArc(center: CGPoint(x: Self.middle * scale, y: Self.middle * scale), radius: Self.radius * scale,
                           startAngle: .degrees(Self.angle(0)), delta: .degrees(Self.turn * min(1, end)))
        context.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: Self.width * scale, lineCap: .round))
    }
    /// A short line across the arc.
    private func radial(at position: Double, from inner: CGFloat, to outer: CGFloat, _ scale: CGFloat) -> Path {
        let angle = Self.angle(position) * .pi / 180
        func point(_ radius: CGFloat) -> CGPoint {
            CGPoint(x: (Self.middle + radius * cos(angle)) * scale, y: (Self.middle + radius * sin(angle)) * scale)
        }
        var line = Path()
        line.move(to: point(inner))
        line.addLine(to: point(outer))
        return line
    }
    /// Degrees from three o'clock, clockwise on the screen: 0 of the day is at the lower left, 1 at the lower right.
    private static func angle(_ position: Double) -> Double { position * turn - turn / 2 - 90 }
}

// MARK: - Previews

#Preview("Dial: states") {
    ScrollView {
        VStack(spacing: Space.s4) {
            Dial(DayRulerLayout.Sample.usual, eaten: 1750, isIncomplete: false).card()
            Dial(DayRulerLayout.Sample.unknown, eaten: 1750, isIncomplete: true).card()
            Dial(DayRulerLayout.Sample.onTarget, eaten: 2400, isIncomplete: false).card()
            Dial(DayRulerLayout.Sample.over, eaten: 2640, isIncomplete: false).card()
            Dial(DayRulerLayout.Sample.noGoal, eaten: 1750, isIncomplete: false).card()
            Dial(DayRulerLayout.Sample.empty, eaten: 0, isIncomplete: false).card()
            Dial(DayRulerLayout(meals: [[], [], [], []], goal: 2300, hasUnknown: true), eaten: nil, isIncomplete: true).card()
        }
        .padding(Space.s5)
    }
    .background(Theme.bg)
}

#Preview("Dial: dark, large text") {
    ScrollView {
        VStack(spacing: Space.s4) {
            Dial(DayRulerLayout.Sample.unknown, eaten: 1750, isIncomplete: true).card().dynamicTypeSize(.xxxLarge)
            Dial(DayRulerLayout.Sample.usual, eaten: 1750, isIncomplete: false).card().dynamicTypeSize(.accessibility3)
        }
        .padding(Space.s5)
    }
    .background(Theme.bg)
    .preferredColorScheme(.dark)
}
