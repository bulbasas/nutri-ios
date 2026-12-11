import NutriKit
import SwiftUI

/// The top of the diary, one card: the dial with what is left, the macros. A tap on the dial opens the day in detail.
struct DayHead: View {
    let state: DayState
    let openDetails: () -> Void

    var body: some View {
        VStack(spacing: Space.s4) {
            Button(action: openDetails) {
                Dial(DayRulerLayout(day), eaten: day.totals.kcal, isIncomplete: day.isIncomplete(.kcal))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Opens the day in detail"))
            .accessibilityIdentifier("day-head")
            MacroBars(values: MacroValue.all(totals: day.totals, goals: day.goals, incomplete: day.incomplete))
        }
        .card()
    }

    private var day: DiaryDay { state.counted }
}

/// What the numbers do not say, under the card of the day: at most two lines.
struct DayNotes: View {
    let notes: [DayNote]
    let openAI: (Meal) -> Void
    let setTarget: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            ForEach(notes, id: \.self) { DayNoteLine(note: $0, openAI: openAI, setTarget: setTarget) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct DayNoteLine: View {
    let note: DayNote
    let openAI: (Meal) -> Void
    let setTarget: () -> Void

    var body: some View {
        switch note {
        case .ai(let share):
            Button { openAI(share.firstMeal) } label: { AIShareLabel(share: share) }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Goes to these entries"))
        case .noTarget:
            Button("Set a target", action: setTarget).buttonStyle(.capsule)
        case .savedCopy(let reason):
            quiet("Showing the saved copy. \(reason)", systemImage: "arrow.triangle.2.circlepath")
        case .unknownCalories(let count):
            quiet("Calories of \(count) entries are unknown", systemImage: "questionmark.circle")
        case .unknownMacros(let count):
            quiet("Protein, fat or carbs of \(count) entries are unknown", systemImage: "questionmark.circle")
        case .pastDay:
            quiet("A past day: entries can be corrected", systemImage: "calendar")
        }
    }

    private func quiet(_ text: LocalizedStringKey, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(Typo.rowSub)
            .foregroundStyle(Theme.ink2)
    }
}

/// "◆ Claude logged 680 kcal · lunch, 13:12"
private struct AIShareLabel: View {
    let share: DayNote.AIShare

    var body: some View {
        (Text(verbatim: Mark.ai.rawValue + "\u{A0}" + what).foregroundStyle(Theme.ai).fontWeight(.semibold)
            + Text(verbatim: share.place.map { " · " + $0 } ?? "").foregroundStyle(Theme.ink2))
            .font(Typo.rowSub)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityLabel(Text(verbatim: spoken))
    }

    private var name: String { share.name ?? String(localized: "AI") }
    private var what: String {
        share.kcal.isUnknown ? String(localized: "\(name) · entries: \(share.count)") : String(localized: "\(name) logged \(share.kcal.text) kcal")
    }
    private var spoken: String {
        let amount = share.kcal.isUnknown ? what : String(localized: "\(name) logged: \(Wording.spoken(share.kcal, Wording.spokenKcal))")
        return [amount, share.place].compactMap { $0 }.joined(separator: ", ")
    }
}

/// The day in one line, pinned to the top once the head has scrolled away: the number, a small ruler, the target.
struct PinnedDay: View {
    let state: DayState
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .center, spacing: Space.s3) {
            MarkedText(headline.number, .l, color: headline.color)
            Text(caption)
                .font(Typo.micro.weight(.semibold))
                .foregroundStyle(Theme.ink2)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            if !typeSize.isAccessibilitySize {
                DayRuler(DayRulerLayout(day), size: .pinned)
                if let goal = day.goals?.kcal { MarkedText(NumberText.app.marked(goal), .s) }
            } else {
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, Space.s5)
        .padding(.vertical, Space.s1)
        .background(.bar)
        .overlay(alignment: .bottom) { Theme.line.frame(height: Rule.hair) }
        // The same is said by the head of the day.
        .accessibilityHidden(true)
    }

    private var day: DiaryDay { state.counted }
    private var headline: DayHeadline { DayHeadline(eaten: day.totals.kcal, goal: day.goals?.kcal, isIncomplete: day.isIncomplete(.kcal)) }
    private var caption: LocalizedStringKey {
        switch headline.kind {
        case .left: "kcal left"
        case .over: "kcal over target"
        case .eaten: "kcal eaten"
        }
    }
}

#Preview("Head of the day") {
    let state = DayState(day: .sample, loadedAt: .now)
    ScrollView {
        VStack(spacing: Space.s6) {
            PinnedDay(state: state)
            DayHead(state: state) {}
                .padding(.horizontal, Space.s5)
            DayNotes(notes: DayNote.all(state, failure: nil), openAI: { _ in }, setTarget: {})
                .padding(.horizontal, Space.s5)
        }
    }
    .background(Theme.bg)
}
