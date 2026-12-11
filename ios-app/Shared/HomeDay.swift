import NutriKit
import SwiftUI
import WidgetKit

/// The small widget and the left half of the medium one.
struct SmallDay: View {
    let face: DiaryFace
    let isHidden: Bool
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                // In tinted and clear widgets the picture would become a white square.
                if renderingMode == .fullColor {
                    Image("appGlyph")
                        .resizable()
                        .frame(width: 20, height: 20)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.r1))
                }
                Text(verbatim: isHidden ? "nutri" : title)
                    .font(Typo.caption)
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            main
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // The widget does not grow with the text: beyond this size the number would push the ruler out.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder
    private var main: some View {
        switch face {
        case .today(let today):
            number(today.headline.number, color: today.headline.color, under: caption(today))
            Spacer(minLength: Space.s1)
            DayRuler(isHidden ? .blank : today.ruler, size: .widget, look: renderingMode == .fullColor ? .color : .single)
                .widgetAccentable()
        case .newDay(let goal?):
            number(NumberText.app.marked(goal), color: Theme.ink, under: String(localized: "kcal, the target"))
            Spacer(minLength: Space.s1)
            openApp
        case .newDay, .none:
            Spacer(minLength: Space.s1)
            openApp
        }
    }
    private func number(_ number: MarkedNumber, color: Color, under caption: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MarkedText(number, .widget, color: color)
                // The font keeps room for accents and tails; digits have neither.
                .padding(.vertical, -6)
            Text(verbatim: caption)
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
                .lineLimit(number.isUnknown ? 2 : 1)
                .minimumScaleFactor(0.7)
        }
        .privacySensitive()
    }
    private var openApp: some View {
        Text("Open nutri")
            .font(Typo.button)
            .foregroundStyle(Theme.ink)
    }

    private var title: String {
        switch face {
        case .today(let today): today.headline.kind.title
        case .newDay: String(localized: "New day")
        case .none: "nutri"
        }
    }
    /// "kcal of 2 300 · 14:20".
    private func caption(_ today: DiaryFace.Today) -> String {
        guard today.headline.value != nil else { return String(localized: "Calories of the entries are unknown") }
        return [WidgetWords.unit(today), today.asOf.map { String(localized: "as of \(DiaryFace.time($0))") }].compactMap { $0 }.joined(separator: " · ")
    }
}

struct MediumDay: View {
    let face: DiaryFace
    let isHidden: Bool

    var body: some View {
        HStack(alignment: .top, spacing: Space.s4) {
            SmallDay(face: face, isHidden: isHidden)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: face.spoken(isHidden: isHidden)))
            if face != .none {
                VStack(spacing: Space.s1) {
                    if case .today(let today) = face {
                        ForEach(MacroValue.all(totals: today.totals, goals: goals(today.snapshot), incomplete: today.incompleteMacros)) { value in
                            MacroRow(value: isHidden ? value.hidden : value)
                                .privacySensitive()
                        }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: Space.s2) {
                        // A short word of its own: the full one does not fit beside "Log".
                        WidgetButton(title: LocalizedStringResource("widget.scan", defaultValue: "Scan"), icon: "barcode.viewfinder", route: .scan(meal: nil), isMain: false)
                        WidgetButton(title: LocalizedStringResource("Log"), icon: "plus", route: .add(meal: nil), isMain: true)
                    }
                }
                .frame(maxWidth: .infinity)
                .dynamicTypeSize(...DynamicTypeSize.large)
            }
        }
    }
    private func goals(_ s: DiarySnapshot) -> Goals? {
        guard s.goalProtein != nil || s.goalFat != nil || s.goalCarbs != nil else { return nil }
        return Goals(kcal: s.goalKcal, protein: s.goalProtein, fat: s.goalFat, carbs: s.goalCarbs)
    }
}

private struct WidgetButton: View {
    let title: LocalizedStringResource
    let icon: String
    let route: Route
    let isMain: Bool
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        Link(destination: route.url) {
            ViewThatFits(in: .horizontal) {
                Label { Text(title) } icon: { Image(systemName: icon) }
                Image(systemName: icon)
            }
            .font(Typo.caption)
            .lineLimit(1)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: Space.tap)
            .background(background, in: Capsule())
        }
        .accessibilityLabel(Text(title))
    }
    // Tinted and clear widgets paint everything in one color: a solid capsule would swallow its own text.
    private var color: Color { renderingMode == .fullColor ? (isMain ? Theme.onAction : Theme.ink) : .primary }
    private var background: Color { renderingMode == .fullColor ? (isMain ? Theme.action : Theme.field) : Color.primary.opacity(0.15) }
}

private extension MacroValue {
    /// The bar is a drawing, iOS does not cover it.
    var hidden: MacroValue { MacroValue(nutrient: nutrient, eaten: NumberText.app.marked(nil), goal: goal) }
}

extension DayRulerLayout {
    static let blank = DayRulerLayout(meals: [[], [], [], []], goal: 1, hasUnknown: false)
}
