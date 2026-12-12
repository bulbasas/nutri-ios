import NutriKit
import SwiftUI
import WidgetKit

// The Lock Screen has no colors: the state is told by words, signs and the shape of the ruler.

/// The same short words in all the widgets.
enum WidgetWords {
    /// "kcal of 2 300"; over the target "kcal, target 2 300", on target (up to 10 % over it) "kcal over target 2 300"; "kcal" without a target.
    static func unit(_ today: DiaryFace.Today) -> String {
        guard let goal = today.goal else { return Wording.kcal }
        let number = NumberText.app(goal)
        return switch today.headline.kind {
        case .over: String(localized: "kcal, target \(number)")
        case .onTarget: String(localized: "kcal over target \(number)")
        case .left, .eaten: String(localized: "kcal of \(number)")
        }
    }
    /// "Left today ≤ 550 kcal".
    static func line(_ face: DiaryFace) -> String {
        switch face {
        case .today(let today):
            let h = today.headline
            if h.value == nil { return h.kind.title + " " + h.number.text }
            return h.kind == .onTarget ? h.onTargetLine : String(localized: "\(h.kind.title) \(h.number.text) kcal")
        case .newDay(let goal?): return String(localized: "Target \(NumberText.app(goal)) kcal")
        case .newDay, .none: return String(localized: "Open nutri")
        }
    }
}

struct CircleDay: View {
    let face: DiaryFace
    let isHidden: Bool

    var body: some View {
        switch face {
        case .today(let today):
            gauge(isHidden ? 0 : today.snapshot.fraction ?? 0, number: today.headline.number.text,
                  under: word(today.headline.kind))
        case .newDay(let goal?): gauge(0, number: NumberText.app(goal), under: String(localized: "target"))
        case .newDay, .none:
            ZStack {
                AccessoryWidgetBackground()
                Text(verbatim: "nutri")
                    .font(Typo.caption)
                    .minimumScaleFactor(0.7)
            }
        }
    }
    /// "Left" is the usual case and needs no word.
    private func word(_ kind: DayHeadline.Kind) -> String {
        switch kind {
        case .left: Wording.kcal
        // The number is how much over the target the day is; the Lock Screen has no red to tell the two apart anyway.
        case .onTarget, .over: String(localized: "over")
        case .eaten: String(localized: "eaten")
        }
    }
    private func gauge(_ share: Double, number: String, under word: String) -> some View {
        Gauge(value: share) { Text(verbatim: Wording.kcal) } currentValueLabel: {
            VStack(spacing: -2) {
                Text(verbatim: number)
                    .numberStyle(.s)
                Text(verbatim: word)
                    .font(.system(size: 10, weight: .semibold))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .privacySensitive()
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    }
}

struct RectangleDay: View {
    let face: DiaryFace
    let isHidden: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            switch face {
            case .today(let today):
                title(isHidden ? "nutri" : [today.headline.kind.title, today.asOf.map { String(localized: "as of \(DiaryFace.time($0))") }]
                    .compactMap { $0 }.joined(separator: " · "))
                number(today.headline.number.text, today.headline.value == nil ? String(localized: "kcal unknown") : WidgetWords.unit(today))
                DayRuler(isHidden ? .blank : today.ruler, size: .lockScreen)
                    .widgetAccentable()
            case .newDay(let goal?):
                title(String(localized: "New day"))
                number(NumberText.app(goal), String(localized: "kcal, the target"))
                Text("Open nutri")
                    .font(Typo.micro)
            case .newDay, .none:
                title("nutri")
                Text("Open nutri")
                    .font(Typo.caption)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func title(_ text: String) -> some View { Text(verbatim: text).font(Typo.caption) }
    private func number(_ number: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            Text(verbatim: number)
                .numberStyle(.m)
            Text(verbatim: unit)
                .font(Typo.micro)
        }
        .privacySensitive()
    }
}

/// One line beside the date: iOS takes only a text here. The time of old data is shown where the line has room for it.
struct InlineDay: View {
    let face: DiaryFace

    var body: some View {
        let line = WidgetWords.line(face)
        ViewThatFits(in: .horizontal) {
            Text(verbatim: withTime(line))
            Text(verbatim: line)
        }
        .privacySensitive()
    }
    private func withTime(_ line: String) -> String {
        guard case .today(let today) = face, let asOf = today.asOf else { return line }
        return line + " · " + DiaryFace.time(asOf)
    }
}
