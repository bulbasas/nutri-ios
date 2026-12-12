import NutriKit
import SwiftUI

// Pieces "Add" and "Recipes" share.

/// The quiet head of a list: "Recent · per 100 g" over a thin line.
struct ColumnHeader: View {
    private let title: String
    private let trailing: String?

    /// Ready texts.
    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
            Text(verbatim: title)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if let trailing { Text(verbatim: trailing).accessibilityHidden(true) }
        }
        .font(Typo.caption)
        .foregroundStyle(Theme.ink2)
        .padding(.bottom, Space.s2)
        .overlay(alignment: .bottom) { Theme.line.frame(height: Rule.hair) }
    }
}

/// "165 kcal · P 31 · F 3.6 · C 0": the calories in the digits of nutri, the rest in quiet words.
struct EnergyLine: View {
    let kcal: MarkedNumber
    let rest: String

    var body: some View {
        let dot = rest.range(of: " · ")
        let unit = dot.map { String(rest[..<$0.lowerBound]) } ?? rest
        let macros = dot.map { String(rest[$0.upperBound...]) }
        // Too long for one line: the macros go under the calories, not under the unit. With large text the unit goes under the number too:
        // beside it the words would stand in a narrow column.
        ViewThatFits(in: .horizontal) {
            line(rest)
            VStack(alignment: .leading, spacing: 0) {
                line(unit)
                if let macros { words(macros) }
            }
            VStack(alignment: .leading, spacing: 0) {
                MarkedText(kcal, .s)
                words(unit)
                if let macros { words(macros) }
            }
        }
        .multilineTextAlignment(.leading)
    }
    private func line(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            MarkedText(kcal, .s)
            words(text)
        }
    }
    private func words(_ text: String) -> some View {
        Text(verbatim: text)
            .font(Typo.rowSub)
            .foregroundStyle(Theme.ink2)
    }
}

/// A food in a list: a tap opens the amount, the capsule logs the usual amount at once.
/// With accessibility text sizes the capsule stands under the name.
struct FoodRow: View {
    let food: Food
    /// What the capsule logs: "1 slice", 28 g.
    let quick: PortionChoice
    /// What the capsule does, for VoiceOver: "Log 1 slice, 28 grams, Rye bread".
    let spokenCapsule: String
    let onOpen: () -> Void
    let onCapsule: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s1) {
                    words
                    capsule
                }
            } else {
                HStack(alignment: .center, spacing: Space.s3) {
                    words
                    capsule
                }
            }
        }
        .padding(.vertical, Space.s1)
        .frame(minHeight: Space.row)
    }

    private var words: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 2) {
                name
                    .font(Typo.rowTitle)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(3)
                EnergyLine(kcal: FoodText.kcal(food), rest: FoodText.details(food))
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Text(verbatim: FoodText.spoken(food)))
        .accessibilityHint(Text("Opens the amount"))
        .accessibilityIdentifier("food")
    }
    /// A small figure marks the person's own food: a star would read as "favourite". VoiceOver hears "my food" in the label of the row
    /// (`FoodText.spoken`).
    private var name: Text {
        guard food.isMine else { return Text(verbatim: food.name) }
        return Text(Image(systemName: "person.fill")).font(Typo.micro).foregroundStyle(Theme.ink2) + Text(verbatim: "\u{A0}" + food.name)
    }
    private var capsule: some View {
        AmountCapsule(FoodText.amount(quick.grams, of: food), name: quick.name, isAdding: true, spoken: spokenCapsule, action: onCapsule)
    }
}

/// The name of a sheet and a round "close" at its right. For short sheets, where a navigation bar would take a fifth of the height.
struct SheetHeader<Title: View>: View {
    @ViewBuilder let title: Title
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(alignment: .top, spacing: Space.s3) {
            title.frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
            CloseButton { dismiss() }
        }
    }
}
extension SheetHeader where Title == SheetTitle {
    init(_ text: String) { self.init { SheetTitle(text: text) } }
}
struct SheetTitle: View {
    let text: String
    var body: some View {
        Text(verbatim: text)
            .font(Typo.section)
            .foregroundStyle(Theme.ink)
            .lineLimit(3)
            .accessibilityAddTraits(.isHeader)
    }
}

struct CloseButton: View {
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(Typo.rowSub.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(width: side, height: side)
                .background(Theme.field, in: Circle())
                .frame(minWidth: Space.tap, minHeight: Space.tap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Close"))
    }
}

/// What stays at the bottom while the rest scrolls: the sum and the main button, over a hairline.
struct PinnedBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) { content }
            .padding(.horizontal, Space.s5)
            .padding(.vertical, Space.s3)
            .frame(maxWidth: .infinity)
            .background(Theme.bg)
            .overlay(alignment: .top) { Theme.line.frame(height: Rule.hair) }
    }
}

/// The text under a field that cannot be used.
struct FieldProblem: View {
    let text: String?

    var body: some View {
        if let text {
            Label { Text(verbatim: text) } icon: { Image(systemName: "exclamationmark.circle") }
                .font(Typo.rowSub)
                .foregroundStyle(Theme.over)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The large field of a sheet: an amount in grams, calories. The outline turns red when the text cannot be used.
struct LargeNumberField: View {
    let title: String
    @Binding var input: NumberInput
    let unit: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            TextField("", text: $input.text, prompt: Text(verbatim: NumberText.unknown).foregroundStyle(Theme.ink2))
                .keyboardType(.decimalPad)
                .numberStyle(.l)
                .foregroundStyle(Theme.ink)
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityIdentifier("amount")
            Text(verbatim: unit)
                .font(Typo.rowTitle)
                .foregroundStyle(Theme.ink2)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Space.s4)
        .frame(minHeight: Space.row)
        .background(Theme.field, in: shape)
        .overlay { if input.problem != nil { shape.strokeBorder(Theme.over, lineWidth: Rule.strong) } }
    }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.r2, style: .continuous) }
}

/// A row of a form with a number: the name on the left, the field on the right, the reason under them when it cannot be used.
struct NumberRow: View {
    let title: String
    @Binding var input: NumberInput
    let unit: String
    /// Quiet words under the name: "from the label".
    var detail: String?
    var prompt = NumberText.unknown
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            if typeSize.isAccessibilitySize {
                name
                field(.leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                    name
                    Spacer(minLength: Space.s2)
                    field(.trailing)
                }
            }
            FieldProblem(text: input.message)
        }
        .frame(minHeight: Space.tap)
    }

    private var name: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title).foregroundStyle(Theme.ink)
            if let detail {
                Text(verbatim: detail)
                    .font(Typo.micro)
                    .foregroundStyle(Theme.ink2)
            }
        }
        .accessibilityHidden(true)
    }
    private func field(_ alignment: TextAlignment) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            TextField("", text: $input.text, prompt: Text(verbatim: prompt).foregroundStyle(Theme.ink3))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(alignment)
                .numberStyle(.s)
                .foregroundStyle(input.problem == nil ? Theme.ink : Theme.over)
                .frame(minWidth: 72, minHeight: Space.tap)
                .accessibilityLabel(Text(verbatim: [title, detail].compactMap { $0 }.joined(separator: ", ")))
            Text(verbatim: unit)
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Keeps `day` equal to the diary of this date: the day on the screen, or another one, from the phone and then from the server.
    func followDay(_ date: DiaryDate, _ day: Binding<DiaryDay?>) -> some View { modifier(DayFollower(date: date, day: day)) }

    /// A field that gets the focus has its text selected: the first digit takes the place of the old amount.
    func selectsTextOnFocus() -> some View {
        onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField else { return }
            field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
        }
    }
}

private struct DayFollower: ViewModifier {
    let date: DiaryDate
    @Binding var day: DiaryDay?
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content
            .onChange(of: app.day, initial: true) { take() }
            .task(id: date) {
                if take() { return }
                day = nil
                guard let store = app.store else { return }
                day = await store.day(date).day
                if let fresh = try? await store.refreshDay(date), !Task.isCancelled { day = fresh.day }
            }
    }
    @discardableResult
    private func take() -> Bool {
        guard let shown = app.day?.day, shown.date == date else { return false }
        day = shown
        return true
    }
}
