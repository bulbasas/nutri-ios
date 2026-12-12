import NutriKit
import SwiftUI

/// The top of the diary, one card: the dial with what is left, the macros. A tap on the dial opens the day in detail; a swipe to the side
/// turns the day, as the arrows at the top do. Only here: across the list a side swipe belongs to the rows (delete, move).
struct DayHead: View {
    let state: DayState
    let turns: DayTurns?
    let openDetails: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How far the card follows the finger. Back to zero by itself when the finger is lifted or the list takes the touch.
    @GestureState private var pull: CGFloat = 0
    @State private var swipe = SwipeMemory()

    /// - Parameter turns: nil: the card does not move (a preview).
    init(state: DayState, turns: DayTurns? = nil, openDetails: @escaping () -> Void) {
        self.state = state
        self.turns = turns
        self.openDetails = openDetails
    }

    var body: some View {
        VStack(spacing: Space.s4) {
            Button(action: tap) {
                Dial(DayRulerLayout(day), eaten: day.totals.kcal, isIncomplete: day.isIncomplete(.kcal))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Opens the day in detail"))
            .accessibilityActions {
                if let turns {
                    Button("Previous day", action: turns.back)
                    if let forward = turns.forward { Button("Next day", action: forward) }
                }
            }
            .accessibilityIdentifier("day-head")
            MacroBars(values: MacroValue.all(totals: day.totals, goals: day.goals, incomplete: day.incomplete))
        }
        .card()
        .offset(x: pull)
        .animation(Motion.of(Motion.fill, reduce: reduceMotion), value: pull)
        .simultaneousGesture(sideSwipe, including: turns == nil ? .subviews : .all)
    }

    private var day: DiaryDay { state.counted }

    /// With the list: it scrolls on, the card only answers a finger that goes sideways.
    private var sideSwipe: some Gesture {
        DragGesture(minimumDistance: Space.s5)
            .updating($pull) { value, pull, _ in
                pull = reduceMotion ? 0 : DaySwipe.pull(value.translation, canGoForward: turns?.forward != nil)
            }
            .onChanged { value in
                if DaySwipe.isSideways(value.translation) { swipe.movedAt = .now }
            }
            .onEnded { value in
                guard let turns, let step = DaySwipe.step(value.translation, predicted: value.predictedEndTranslation) else { return }
                swipe.movedAt = .now
                if step < 0 { turns.back() } else { turns.forward?() }
            }
    }
    /// A swipe that ends on the dial is no tap on it.
    private func tap() { if !swipe.isRecent { openDetails() } }
}

/// The day before and the day after, for the side swipe on the card and VoiceOver's actions on it.
struct DayTurns {
    let back: () -> Void
    /// nil on the last day the diary opens.
    let forward: (() -> Void)?
}

/// When a side swipe last moved. A class: the card is not drawn again at every move of the finger.
private final class SwipeMemory {
    var movedAt: Date?
    var isRecent: Bool { movedAt.map { Date.now.timeIntervalSince($0) < 0.5 } ?? false }
}

/// The side swipe on the card of the day, in numbers.
enum DaySwipe {
    /// Shorter is no swipe. A quick flick counts by where it would stop.
    static let distance: CGFloat = 60

    /// Mostly sideways: a finger that goes up or down scrolls the list.
    static func isSideways(_ move: CGSize) -> Bool { abs(move.width) > 1.5 * abs(move.height) }

    /// -1: the day before (the finger goes right), 1: the day after; nil: no swipe.
    static func step(_ move: CGSize, predicted: CGSize) -> Int? {
        guard isSideways(move) else { return nil }
        // A finger brought back, or flicked the other way, has changed its mind.
        let reach = move.width * predicted.width > 0 ? max(abs(move.width), abs(predicted.width)) : 0
        guard reach >= distance else { return nil }
        return move.width > 0 ? -1 : 1
    }

    /// How far the card follows the finger: a third of the way, at most `Space.s8`; hardly at all towards a day the diary does not open.
    static func pull(_ move: CGSize, canGoForward: Bool) -> CGFloat {
        guard isSideways(move) else { return 0 }
        let share: CGFloat = move.width < 0 && !canGoForward ? 0.08 : 0.3
        return min(Space.s8, max(-Space.s8, move.width * share))
    }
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
        case .onTarget, .over: "kcal over target"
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
