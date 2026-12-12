import NutriKit
import SwiftUI

/// The day as a ruler: what is eaten, meal by meal, up to the target. The geometry is worked out in DayRulerLayout.
///
///     DayRuler(layout)                        // the screen: bar, the AI's line, ticks and numbers
///     DayRuler(layout, size: .pinned)         // only the bar
///     DayRuler(layout, size: .widget, look: renderingMode == .fullColor ? .color : .single)
///
/// VoiceOver does not see it: the main number next to it says the same in words (`Wording.spoken(_:goal:)`).
struct DayRuler: View {
    enum Size {
        case screen, pinned, widget, lockScreen

        var height: CGFloat {
            switch self {
            case .screen: 30
            case .pinned: 14
            case .widget: 16
            case .lockScreen: 8
            }
        }
        var radius: CGFloat {
            switch self {
            case .screen, .widget: Radius.bar
            case .pinned: 7
            case .lockScreen: 4
            }
        }
        /// Only in the single color, where a paler track cannot be told from the fill.
        var outline: CGFloat { self == .lockScreen ? 1 : Rule.strong }
        /// The distance between the hatch lines and their width.
        var hatch: (pitch: CGFloat, line: CGFloat) { self == .screen ? (5, 1.5) : (3.6, 1.2) }
    }
    enum Look {
        case color
        /// One color for everything: the lock screen and tinted widgets. Pieces are told apart by gaps, not by color.
        case single
    }

    private let layout: DayRulerLayout
    private let size: Size
    private let look: Look

    init(_ layout: DayRulerLayout, size: Size = .screen, look: Look? = nil) {
        self.layout = layout
        self.size = size
        self.look = look ?? (size == .lockScreen ? .single : .color)
    }

    var body: some View {
        VStack(spacing: 0) {
            RulerBar(layout: layout, size: size, look: look)
                .frame(height: size.height)
                .fillAnimation(layout)
            if size == .screen {
                AuthorLine(spans: layout.aiSpans)
                    .frame(height: 3)
                    .padding(.top, 3)
                RulerScale(layout: layout)
                    .padding(.top, 2)
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - The bar

/// The positions that move when the ruler or the dial grows. Days with a different number of meals are filled up with zeros.
struct RulerPositions: VectorArithmetic {
    var values: [Double]

    static var zero: RulerPositions { RulerPositions(values: []) }
    static func + (a: RulerPositions, b: RulerPositions) -> RulerPositions { combine(a, b, +) }
    static func - (a: RulerPositions, b: RulerPositions) -> RulerPositions { combine(a, b, -) }
    mutating func scale(by rhs: Double) { values = values.map { $0 * rhs } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }

    private static func combine(_ a: RulerPositions, _ b: RulerPositions, _ op: (Double, Double) -> Double) -> RulerPositions {
        let count = max(a.values.count, b.values.count)
        func at(_ p: RulerPositions, _ i: Int) -> Double { i < p.values.count ? p.values[i] : 0 }
        return RulerPositions(values: (0..<count).map { op(at(a, $0), at(b, $0)) })
    }
}

private struct RulerBar: View, Animatable {
    private var positions: RulerPositions
    private let hasGoal: Bool
    private let isOver: Bool
    private let size: DayRuler.Size
    private let look: DayRuler.Look

    init(layout: DayRulerLayout, size: DayRuler.Size, look: DayRuler.Look) {
        positions = RulerPositions(values: [layout.fillEnd, layout.hatchEnd, layout.goal ?? 1] + layout.mealEnds)
        hasGoal = layout.goal != nil
        isOver = layout.isOver
        self.size = size
        self.look = look
    }

    nonisolated var animatableData: RulerPositions {
        get { positions }
        set { positions = newValue }
    }

    var body: some View {
        let painter = RulerPainter(positions: positions.values, hasGoal: hasGoal, isOver: isOver, size: size, look: look)
        Canvas { context, box in painter.draw(context, box) }
    }
}

/// Draws the bar. Not a view, so it can be called for every frame without any state.
private struct RulerPainter {
    let fill: Double
    let hatch: Double
    let goal: Double
    let meals: [Double]
    let hasGoal: Bool
    /// Over the target by more than 10 % (`DayRulerLayout.isOver`): only then the part over it is red.
    let isOver: Bool
    let size: DayRuler.Size
    let look: DayRuler.Look

    init(positions: [Double], hasGoal: Bool, isOver: Bool, size: DayRuler.Size, look: DayRuler.Look) {
        fill = positions.count > 0 ? positions[0] : 0
        hatch = positions.count > 1 ? positions[1] : 0
        goal = positions.count > 2 ? positions[2] : 1
        meals = Array(positions.dropFirst(3))
        self.hasGoal = hasGoal
        self.isOver = isOver
        self.size = size
        self.look = look
    }

    func draw(_ context: GraphicsContext, _ box: CGSize) {
        guard box.width > 4, box.height > 2 else { return }
        if look == .color { drawInColor(context, box) } else { drawInOneColor(context, box) }
    }

    /// A pale track without an outline, the pieces on it.
    private func drawInColor(_ context: GraphicsContext, _ box: CGSize) {
        let track = Path(roundedRect: CGRect(origin: .zero, size: box), cornerRadius: size.radius)
        var inside = context
        inside.clip(to: track)
        inside.fill(track, with: .color(Theme.ink.opacity(0.09)))
        drawColorFill(inside, box)
        drawHatch(inside, box, color: Theme.yolk)
        if goal < 1, hasGoal { drawLine(inside, box, at: goal, width: 3, color: Theme.ink) }
    }

    private func drawInOneColor(_ context: GraphicsContext, _ box: CGSize) {
        let frame = CGRect(origin: .zero, size: box).insetBy(dx: size.outline / 2, dy: size.outline / 2)
        let outline = Path(roundedRect: frame, cornerRadius: size.radius)
        var inside = context
        inside.clip(to: outline)
        drawSingleFill(inside, box)
        drawHatch(inside, box, color: .primary)
        if goal < 1, hasGoal, goal > fill { drawLine(inside, box, at: goal, width: 2.5, color: .primary) }

        let dash: [CGFloat] = hasGoal ? [] : [4, 3]
        context.stroke(outline, with: .color(.primary), style: StrokeStyle(lineWidth: size.outline, dash: dash))
    }

    private func drawColorFill(_ context: GraphicsContext, _ box: CGSize) {
        // Up to 10 % over the target the day is on target: yellow on both sides of the target's line.
        let normal = hasGoal && isOver ? min(fill, goal) : fill
        context.fill(piece(0, normal, box), with: .color(Theme.yolk))
        if fill > normal { context.fill(piece(normal, fill, box), with: .color(Theme.overFill)) }
        for x in DayRulerLayout.dividers(meals, width: box.width) {
            drawLine(context, box, at: x, width: Rule.strong, color: Theme.onYolk.opacity(0.55))
        }
    }

    /// Without colors the borders are gaps; a wider one stands for the target.
    private func drawSingleFill(_ context: GraphicsContext, _ box: CGSize) {
        var ends = DayRulerLayout.dividers(meals, width: box.width).filter { $0 < fill }.map { (at: $0, gap: 1.5) }
        if hasGoal, goal < fill { ends.append((at: goal, gap: 3)) }
        ends.sort { $0.at < $1.at }
        var start = 0.0
        for end in ends {
            context.fill(piece(start, end.at - end.gap / 2 / box.width, box), with: .color(.primary))
            start = end.at + end.gap / 2 / box.width
        }
        context.fill(piece(start, fill, box), with: .color(.primary))
    }

    /// The open end, paler and softly striped: how much is missing is not known.
    private func drawHatch(_ context: GraphicsContext, _ box: CGSize, color: Color) {
        guard hatch > fill else { return }
        let area = piece(fill, hatch, box)
        var inside = context
        inside.clip(to: area)
        inside.fill(area, with: .color(color.opacity(look == .color ? 0.4 : 0.15)))
        var lines = Path()
        let starts = DayRulerLayout.hatchStarts(from: fill * box.width, to: hatch * box.width, height: box.height, pitch: size.hatch.pitch)
        for x in starts {
            lines.move(to: CGPoint(x: x, y: box.height))
            lines.addLine(to: CGPoint(x: x + box.height, y: 0))
        }
        inside.stroke(lines, with: .color(color), style: StrokeStyle(lineWidth: size.hatch.line))
    }

    private func piece(_ start: Double, _ end: Double, _ box: CGSize) -> Path {
        Path(CGRect(x: start * box.width, y: 0, width: max(0, end - start) * box.width, height: box.height))
    }
    private func drawLine(_ context: GraphicsContext, _ box: CGSize, at position: Double, width: CGFloat, color: Color) {
        let line = CGRect(x: position * box.width - width / 2, y: 0, width: width, height: box.height)
        context.fill(Path(line), with: .color(color))
    }
}

// MARK: - Under the bar

/// A thin blue line under what the AI wrote. Dashed when the person asked not to rely on color alone.
private struct AuthorLine: View {
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
    let spans: [DayRulerLayout.Span]

    var body: some View {
        let dash: [CGFloat] = withoutColor ? [6, 3] : []
        Canvas { context, box in
            for span in spans {
                var line = Path()
                line.move(to: CGPoint(x: span.start * box.width, y: box.height / 2))
                line.addLine(to: CGPoint(x: span.end * box.width, y: box.height / 2))
                context.stroke(line, with: .color(Theme.ai), style: StrokeStyle(lineWidth: box.height, dash: dash))
            }
        }
    }
}

private struct RulerScale: View {
    let layout: DayRulerLayout
    @ScaledMetric(relativeTo: .caption) private var textSize: CGFloat = 12
    @ScaledMetric(relativeTo: .caption) private var textHeight: CGFloat = 16

    var body: some View {
        let painter = ScalePainter(layout: layout, font: NumberStyle.xs.font(size: textSize), number: .app)
        Canvas { context, box in painter.draw(context, box) }
            .frame(height: ScalePainter.tickHeight + 2 + textHeight)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

private struct ScalePainter {
    static let tickHeight: CGFloat = 9
    let layout: DayRulerLayout
    let font: Font
    let number: NumberText

    func draw(_ context: GraphicsContext, _ box: CGSize) {
        for tick in layout.ticks {
            drawTick(context, box, at: tick.position, isLong: tick.isMajor)
        }
        if let goal = layout.goal { drawTick(context, box, at: goal, isLong: true) }
        drawNumbers(context, box)
    }

    private func drawTick(_ context: GraphicsContext, _ box: CGSize, at position: Double, isLong: Bool) {
        let width: CGFloat = isLong ? Rule.strong : 1
        let x = min(box.width - width, max(0, position * box.width - width / 2))
        let line = CGRect(x: x, y: 0, width: width, height: isLong ? Self.tickHeight : 4)
        context.fill(Path(line), with: .color(Theme.ink3))
    }

    private func drawNumbers(_ context: GraphicsContext, _ box: CGSize) {
        func resolved(_ kcal: Double, isGoal: Bool) -> GraphicsContext.ResolvedText {
            let text = Text(verbatim: number(kcal)).font(isGoal ? font.weight(.bold) : font)
            return context.resolve(text.foregroundStyle(isGoal ? Theme.ink : Theme.ink2))
        }
        let unlimited = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        let labels = layout.labels(width: box.width) { resolved($0, isGoal: true).measure(in: unlimited).width }
        for label in labels {
            let point = CGPoint(x: label.x, y: Self.tickHeight + 2)
            context.draw(resolved(label.kcal, isGoal: label.isGoal), at: point, anchor: .topLeading)
        }
    }
}

// MARK: - Previews

extension DayRulerLayout {
    /// Every state of the ruler, for previews.
    enum Sample {
        static let meals: [[Part]] = [[Part(484)], [Part(680, isByAI: true), Part(86)], [Part(500)], []]
        static let usual = DayRulerLayout(meals: meals, goal: 2300, hasUnknown: false)
        static let unknown = DayRulerLayout(meals: meals, goal: 2300, hasUnknown: true)
        static let over = DayRulerLayout(meals: [[Part(484)], [Part(766)], [Part(430)], [Part(960)]], goal: 2300, hasUnknown: false)
        /// 2 400 of 2 300: over the target, but within 10 % of it.
        static let onTarget = DayRulerLayout(meals: [[Part(484)], [Part(766)], [Part(430)], [Part(720)]], goal: 2300, hasUnknown: false)
        static let noGoal = DayRulerLayout(meals: meals, goal: nil, hasUnknown: false)
        static let empty = DayRulerLayout(meals: [[], [], [], []], goal: 2300, hasUnknown: false)
        static let all = [usual, unknown, onTarget, over, noGoal, empty]
    }
}

#Preview("Ruler: states") {
    ScrollView {
        VStack(spacing: Space.s6) {
            ForEach(DayRulerLayout.Sample.all, id: \.self) { DayRuler($0) }
        }
        .padding(Space.s5)
    }
    .background(Theme.bg)
}

#Preview("Ruler: sizes") {
    VStack(spacing: Space.s6) {
        DayRuler(DayRulerLayout.Sample.unknown, size: .pinned)
        DayRuler(DayRulerLayout.Sample.over, size: .widget)
        DayRuler(DayRulerLayout.Sample.over, size: .widget, look: .single)
        DayRuler(DayRulerLayout.Sample.unknown, size: .lockScreen)
    }
    .padding(Space.s5)
    .background(Theme.bg)
}

#Preview("Ruler: dark, large text") {
    DayRuler(DayRulerLayout.Sample.usual)
        .padding(Space.s5)
        .background(Theme.bg)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility1)
}
