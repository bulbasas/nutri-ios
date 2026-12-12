// The pictures of vitamins and minerals: the comb, the bar of one nutrient, the bar of "Where the numbers come from". The geometry is in
// NutrientLayout. VoiceOver sees none of them: the words next to them say the same.
// Green: the norm is reached; ochre: on the way; an outline of dashes: nobody knows; hatching: a part of the food does not know.
import NutriKit
import SwiftUI

/// The vitamins and minerals of a day or of a period in one look.
///
///     CombView(table: table, after: outcome.then)     // with a meal that is only planned: ochre is now, green what the meal adds
struct CombView: View {
    let table: NutrientTable
    var height: CGFloat = 84
    /// The share of the norm, in per cent, with a planned meal, by code. Missing: unknown.
    var after: [String: Double]?

    var body: some View {
        let painter = CombPainter(table: table, after: after)
        Canvas { context, box in painter.draw(context, box) }
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

private struct CombPainter {
    let table: NutrientTable
    let after: [String: Double]?

    func draw(_ context: GraphicsContext, _ box: CGSize) {
        let comb = CombLayout(table, width: box.width)
        for column in comb.columns {
            let frame = CGRect(x: column.x, y: 0, width: column.width, height: box.height)
            if let after {
                planned(context, frame, now: column.fill, then: after[column.code].map { min(CombLayout.top, max(0, $0 / 100)) / CombLayout.top })
                continue
            }
            guard let fill = column.fill else {
                NutrientPaint.outline(context, frame, radius: 3)
                continue
            }
            let whole = Path(roundedRect: frame, cornerRadius: 3)
            context.fill(whole, with: .color(NutrientPaint.track))
            let top = box.height * (1 - fill)
            var inside = context
            inside.clip(to: whole)
            inside.fill(Path(CGRect(x: column.x, y: top, width: column.width, height: box.height - top)), with: .color(NutrientPaint.color(column.isReached)))
            if column.hasUnknown {
                NutrientPaint.hatch(inside, CGRect(x: column.x, y: top, width: column.width, height: min(9, box.height - top)))
            }
        }
        let line = box.height * (1 - CombLayout.norm)
        drawNorm(context, comb, at: line)
    }
    /// As on the site: what there is now in ochre, also where it reaches the norm, and above it in green what the meal adds.
    private func planned(_ context: GraphicsContext, _ frame: CGRect, now: Double?, then: Double?) {
        guard now != nil || then != nil else {
            NutrientPaint.outline(context, frame, radius: 3)
            return
        }
        let whole = Path(roundedRect: frame, cornerRadius: 3)
        context.fill(whole, with: .color(NutrientPaint.track))
        var inside = context
        inside.clip(to: whole)
        func y(_ fill: Double) -> CGFloat { frame.maxY - frame.height * fill }
        if let now { inside.fill(Path(CGRect(x: frame.minX, y: y(now), width: frame.width, height: frame.maxY - y(now))), with: .color(Theme.part)) }
        if let then, then > now ?? 0 {
            inside.fill(Path(CGRect(x: frame.minX, y: y(then), width: frame.width, height: y(now ?? 0) - y(then))), with: .color(Theme.ok))
        }
    }
    private func drawNorm(_ context: GraphicsContext, _ comb: CombLayout, at line: CGFloat) {
        for group in comb.groups {
            let mark = CGRect(x: group.lowerBound, y: line - 0.5, width: group.upperBound - group.lowerBound, height: 1)
            context.fill(Path(mark), with: .color(Theme.ink.opacity(0.45)))
        }
    }
}

/// How much of the norm there is. The dark mark is the norm.
struct NormBar: View {
    let layout: NormBarLayout

    var body: some View {
        let painter = NormBarPainter(layout: layout)
        Canvas { context, box in painter.draw(context, box) }
            .frame(height: NormBarPainter.height)
            .accessibilityHidden(true)
    }
}

private struct NormBarPainter {
    let layout: NormBarLayout
    /// The bar is 8 points high, the mark stands out of it by 4 on both sides.
    static let height: CGFloat = 16

    func draw(_ context: GraphicsContext, _ box: CGSize) {
        let bar = CGRect(x: 0, y: box.height / 2 - 4, width: box.width, height: 8)
        if let fill = layout.fill {
            let whole = Path(roundedRect: bar, cornerRadius: 4)
            context.fill(whole, with: .color(NutrientPaint.track))
            let width = box.width * fill
            if width > 0 {
                var inside = context
                inside.clip(to: whole)
                let part = CGRect(x: 0, y: bar.minY, width: width, height: bar.height)
                inside.clip(to: Path(roundedRect: part, cornerRadius: min(4, width / 2)))
                inside.fill(Path(part), with: .color(NutrientPaint.color(layout.isReached)))
                if layout.hasUnknown {
                    let hatched = min(14, width)
                    NutrientPaint.hatch(inside, CGRect(x: width - hatched, y: bar.minY, width: hatched, height: bar.height))
                }
            }
        } else {
            NutrientPaint.outline(context, bar, radius: 4)
        }
        let mark = box.width * NormBarLayout.norm
        // The light edge keeps the mark apart from the bar.
        context.fill(Path(CGRect(x: mark - 2, y: 0, width: 4, height: box.height)), with: .color(Theme.surface))
        context.fill(Path(CGRect(x: mark - 1, y: 0, width: 2, height: box.height)), with: .color(Theme.ink))
    }
}

/// The day by the source of its vitamins, each part as wide as its share of the calories.
struct OriginBar: View {
    let parts: [NutrientOrigin]

    var body: some View {
        let parts = parts
        Canvas { context, box in
            var x: CGFloat = 0
            for (part, width) in zip(parts, OriginLayout.widths(parts.map(\.share), in: box.width)) {
                NutrientPaint.origin(context, CGRect(x: x, y: 0, width: width, height: box.height), part.kind, radius: 5)
                x += width + 3
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// The sign of a part of `OriginBar` in the list under it.
struct OriginKey: View {
    let kind: NutrientOrigin.Kind

    var body: some View {
        let kind = kind
        Canvas { context, box in NutrientPaint.origin(context, CGRect(origin: .zero, size: box), kind, radius: 4) }
            .frame(width: 14, height: 14)
            .accessibilityHidden(true)
    }
}

/// What the pictures above have in common.
private enum NutrientPaint {
    static var track: Color { Theme.ink.opacity(0.09) }
    static func color(_ isReached: Bool) -> Color { isReached ? Theme.ok : Theme.part }

    /// Nobody knows it.
    static func outline(_ context: GraphicsContext, _ frame: CGRect, radius: CGFloat) {
        guard frame.width > 1, frame.height > 1 else { return }
        let path = Path(roundedRect: frame.insetBy(dx: 0.5, dy: 0.5), cornerRadius: max(0, min(radius, frame.width / 2) - 0.5))
        context.stroke(path, with: .color(Theme.ink3.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
    }

    /// Light lines over a color: there is more than is drawn.
    static func hatch(_ context: GraphicsContext, _ area: CGRect, _ color: Color = Theme.surface.opacity(0.75), line: CGFloat = 1.5) {
        guard area.width > 0, area.height > 0 else { return }
        var inside = context
        inside.clip(to: Path(area))
        var lines = Path()
        for x in DayRulerLayout.hatchStarts(from: area.minX, to: area.maxX, height: area.height, pitch: 4) {
            lines.move(to: CGPoint(x: x, y: area.maxY))
            lines.addLine(to: CGPoint(x: x + area.height, y: area.minY))
        }
        inside.stroke(lines, with: .color(color), style: StrokeStyle(lineWidth: line))
    }

    static func origin(_ context: GraphicsContext, _ frame: CGRect, _ kind: NutrientOrigin.Kind, radius: CGFloat) {
        guard frame.width > 2, frame.height > 2 else { return }
        let outline = Path(roundedRect: frame.insetBy(dx: 0.75, dy: 0.75), cornerRadius: max(0, min(radius, frame.width / 2) - 0.75))
        var inside = context
        inside.clip(to: outline)
        switch kind {
        case .table: inside.fill(outline, with: .color(Theme.ok))
        // Half known: the calories are the food's own, the vitamins those of a similar one.
        case .similar: inside.fill(Path(CGRect(x: frame.minX, y: frame.midY, width: frame.width, height: frame.height / 2)), with: .color(Theme.ok))
        case .guess: inside.fill(outline, with: .color(Theme.part))
        case .none: hatch(inside, frame, Theme.ink3, line: 1)
        }
        let line = switch kind {
        case .table, .similar: Theme.ok
        case .guess: Theme.part
        case .none: Theme.ink3
        }
        context.stroke(outline, with: .color(line), style: StrokeStyle(lineWidth: 1.5))
    }
}

#if DEBUG
#Preview("Origins") {
    let parts = [NutrientOrigin.Kind.table, .similar, .guess, .none].map { NutrientOrigin(kind: $0, share: 0.25, names: []) }
    VStack(alignment: .leading, spacing: Space.s4) {
        OriginBar(parts: parts)
        HStack { ForEach(parts) { OriginKey(kind: $0.kind) } }
    }
    .padding(Space.s5)
    .background(Theme.surface)
}
#endif
