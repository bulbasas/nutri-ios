import NutriKit
import SwiftUI

/// A number with its sign: "≈ 766", "≥ 72", "—". The sign is lighter than the digits; the digits roll when the number changes.
///
///     MarkedText(NumberText.app.marked(entry.nutrients.kcal, .entry(isEstimated: entry.isEstimated)), .m)
///
/// Give the row or the block around it an accessibility label with `Wording.spoken`: VoiceOver reads the signs as words there.
/// In the app a tap on "≈", "≥" or "≤" says what the sign means (`markTap`, MarkHelp.swift); in the widgets the sign is only drawn.
struct MarkedText: View {
    private let number: MarkedNumber
    private let style: NumberStyle
    private let color: Color

    init(_ number: MarkedNumber, _ style: NumberStyle = .m, color: Color = Theme.ink) {
        self.number = number
        self.style = style
        self.color = color
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: style == .hero ? Space.s1 : 2) {
            if let mark = number.mark {
                Text(verbatim: mark.rawValue)
                    .foregroundStyle(number.isUnknown ? color : Theme.ink2)
                    .markTap(mark)
            }
            if !number.digits.isEmpty {
                Text(verbatim: number.digits)
                    .foregroundStyle(color)
                    .rollingDigits(number.digits)
            }
        }
        .numberStyle(style)
        .lineLimit(1)
        // Smaller, never cut: "≥ 2 6…" over a bar or "≤ 1 7…" in the dial would be read as another number.
        .minimumScaleFactor(0.5)
    }
}

extension DayHeadline {
    var number: MarkedNumber { NumberText.app.marked(value, certainty) }
    var color: Color { kind == .over ? Theme.over : Theme.ink }
}

#Preview("Numbers") {
    VStack(alignment: .leading, spacing: Space.s4) {
        MarkedText(NumberText.app.marked(550), .hero)
        MarkedText(NumberText.app.marked(620, .atMost), .hero)
        MarkedText(NumberText.app.marked(340), .hero, color: Theme.over)
        MarkedText(NumberText.app.marked(nil), .xl)
        MarkedText(NumberText.app.marked(766, .estimate), .l)
        MarkedText(NumberText.app.marked(72, .atLeast), .m)
    }
    .padding(Space.s5)
    .background(Theme.bg)
}
