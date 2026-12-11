import NutriKit
import SwiftUI

/// The head of a section: its picture, the name, and on the right a sum, a word or a button.
///
///     SectionHeader(String(localized: "Activity"), picture: .activity) { Text("Apple Health").font(Typo.caption) }
///     MealHeader(meal: .lunch, kcal: sum) { openAdd(.lunch) }
struct SectionHeader<Trailing: View>: View {
    private let title: String
    private let picture: Picture?
    private let trailing: Trailing

    /// `title` is a ready text: `Meal.title`, `String(localized:)`.
    init(_ title: String, picture: Picture? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.picture = picture
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: Space.s2) {
            if let picture { SectionPicture(picture: picture) }
            Text(verbatim: title)
                .font(Typo.section)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.s2)
            trailing
        }
        .frame(minHeight: Space.tap)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String, picture: Picture? = nil) { self.init(title, picture: picture) { EmptyView() } }
}

/// The head of a meal: its picture, its name, its sum and a round "+".
struct MealHeader: View {
    private let meal: Meal
    private let kcal: MarkedNumber?
    private let onAdd: () -> Void

    /// `kcal` is nil when nothing is logged: then there is no sum at all. A sum nobody knows is "—".
    init(meal: Meal, kcal: MarkedNumber?, onAdd: @escaping () -> Void) {
        self.meal = meal
        self.kcal = kcal
        self.onAdd = onAdd
    }

    var body: some View {
        SectionHeader(meal.title, picture: meal.picture) {
            if let kcal { KcalSum(kcal) }
            AddButton(onAdd).accessibilityLabel(Text("Add to \(meal.title)"))
        }
    }
}

/// "≈ 766 kcal"
struct KcalSum: View {
    private let number: MarkedNumber
    private let style: NumberStyle

    init(_ number: MarkedNumber, _ style: NumberStyle = .m) {
        self.number = number
        self.style = style
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            MarkedText(number, style)
            Text("kcal")
                .font(Typo.micro.weight(.semibold))
                .foregroundStyle(Theme.ink2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Wording.spoken(number, Wording.spokenKcal)))
    }
}

/// A round "+" on the field color. It looks 36 points wide and can be tapped in 44.
struct AddButton: View {
    private let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 36

    init(_ action: @escaping () -> Void) { self.action = action }

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(Typo.rowSub.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(width: side, height: side)
                .background(Theme.field, in: Circle())
                .frame(minWidth: Space.tap, minHeight: Space.tap, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#Preview("Section headers") {
    VStack(spacing: Space.s5) {
        MealHeader(meal: .lunch, kcal: NumberText.app.marked(766, .estimate)) {}
        MealHeader(meal: .snack, kcal: NumberText.app.marked(500, .atLeast)) {}
        MealHeader(meal: .breakfast, kcal: NumberText.app.marked(nil)) {}
        MealHeader(meal: .dinner, kcal: nil) {}
        SectionHeader("Activity", picture: .activity) {
            Text(verbatim: "Apple Health").font(Typo.caption).foregroundStyle(Theme.ink2)
        }
        SectionHeader("Start the day", picture: .emptyPlate)
    }
    .card()
    .padding(Space.s5)
    .background(Theme.bg)
}
