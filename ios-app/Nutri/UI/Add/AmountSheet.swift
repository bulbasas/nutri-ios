import NutriKit
import SwiftUI

/// How much of a food: grams, portions, usual amounts. The calories, the macros and the day's ruler follow every digit.
///
///     AmountSheet(food: food, actionTitle: meal.logTitle, meal: meal, day: day, onMore: { ... }) { grams in ... }
///
/// The sheet does not close itself: the caller does.
struct AmountSheet: View {
    private let food: Food
    private let actionTitle: String
    private let meal: Meal
    private let day: DiaryDay?
    private let onMore: ((Double) -> Void)?
    private let onDone: (Double) -> Void
    /// "1 slice", 28 g: to count in.
    private let portions: [PortionChoice]
    /// The last amount, then the portions nothing can be called by and round ones.
    private let offered: [Double]

    @State private var input: NumberInput
    @State private var portion: Int
    @FocusState private var isFocused: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - grams: what has been chosen before; nil: the last amount of the food, a usual portion or 100.
    ///   - day: the day with everything already chosen; nil: no ruler, for an ingredient of a recipe.
    ///   - onMore: "Add another food": keep this one and go on choosing.
    init(food: Food, grams: Double? = nil, actionTitle: String, meal: Meal = .snack, day: DiaryDay? = nil, onMore: ((Double) -> Void)? = nil,
         onDone: @escaping (Double) -> Void) {
        self.food = food
        self.actionTitle = actionTitle
        self.meal = meal
        self.day = day
        self.onMore = onMore
        self.onDone = onDone
        let all = FoodText.portions(food), named = all.filter { $0.name != nil }, start = grams ?? food.startAmount(.app)
        portions = named
        offered = Self.offered(last: food.lastGrams, portions: all.prefix(4).filter { $0.name == nil }.map(\.grams))
        _input = State(initialValue: .amount(start))
        _portion = State(initialValue: named.firstIndex { $0.grams == start } ?? 0)
    }
    private static func offered(last: Double?, portions: [Double]) -> [Double] {
        let usual: [Double] = [50, 100, 150, 200, 250], first = (last.map { [NutritionMath.round($0, digits: $0 < 10 ? 1 : 0)] } ?? []) + portions
        var seen = Set(usual)
        return first.filter { $0 > 0 && seen.insert($0).inserted } + usual
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) {
                header
                amount
                if !portions.isEmpty { counter }
                usualAmounts
                MacroBars(values: MacroValue.all(totals: total, goals: nil, incomplete: []))
                if let after { DayPreview(day: after) }
                source
            }
            .padding(.horizontal, Space.s5)
            .padding(.vertical, Space.s4)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .background(Theme.bg)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .selectsTextOnFocus()
        .task {
            #if DEBUG
            // The picture for the store shows the product and not the keyboard.
            if DemoLaunch.isOn, DemoLaunch.screen == .scanProduct { return }
            #endif
            isFocused = true
        }
    }

    // MARK: Values

    private var grams: Double? { input.value }
    private var total: Nutrients { grams.map { NutritionMath.scale(food.per100, quantity: $0) } ?? Nutrients() }
    private var kcal: MarkedNumber { NumberText.app.marked(total.kcal, .entry(isEstimated: food.isEstimated)) }
    private var after: DiaryDay? {
        // Without an amount there is no "with it".
        guard let day, let grams else { return nil }
        return day.adding([.food(food, grams: grams, date: day.date, meal: meal)])
    }
    private func choose(_ value: Double) {
        guard input.value != value else { return }
        input.set(value)
        app.play(.portion)
    }

    // MARK: Parts

    private var header: some View {
        SheetHeader {
            VStack(alignment: .leading, spacing: 2) {
                SheetTitle(text: food.name)
                Text(verbatim: FoodText.energy(food))
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: FoodText.spoken(food)))
            .accessibilityAddTraits(.isHeader)
        }
    }

    private var amount: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            let sum = KcalSum(kcal, .l)
            if typeSize.isAccessibilitySize {
                field
                sum
            } else {
                HStack(alignment: .center, spacing: Space.s4) {
                    field.frame(maxWidth: 190)
                    Spacer(minLength: 0)
                    sum
                }
            }
            FieldProblem(text: input.message)
        }
    }
    private var field: some View {
        LargeNumberField(title: food.basis == .ml ? String(localized: "Amount in millilitres") : String(localized: "Amount in grams"),
                         input: $input, unit: Wording.unit(food.basis.rawValue))
            .focused($isFocused)
    }

    private var counter: some View {
        let shown = portions[min(portion, portions.count - 1)]
        let count = (grams ?? 0) / shown.grams
        return HStack(spacing: Space.s3) {
            CountStepper(value: count, title: shown.name ?? "") { choose(NutritionMath.round($0 * shown.grams, digits: 1)) }
            if portions.count > 1 {
                Menu {
                    ForEach(Array(portions.enumerated()), id: \.offset) { index, portion in
                        Button(words(portion)) {
                            self.portion = index
                            choose(portion.grams)
                        }
                    }
                } label: {
                    MenuLabel(text: words(shown))
                }
            } else {
                Text(verbatim: words(shown))
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
        }
    }
    private func words(_ portion: PortionChoice) -> String {
        [portion.name, FoodText.amount(portion.grams, of: food)].compactMap { $0 }.joined(separator: " · ")
    }

    private var usualAmounts: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Space.s2) {
                ForEach(offered, id: \.self) { value in
                    Button(FoodText.amount(value, of: food)) { choose(value) }
                        .buttonStyle(value == grams ? .capsule : .capsule(.field))
                        .accessibilityLabel(Text(verbatim: FoodText.spokenAmount(value, of: food)))
                        .accessibilityAddTraits(value == grams ? .isSelected : [])
                }
            }
            .padding(.horizontal, Space.s5)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Space.s5)
    }

    @ViewBuilder
    private var source: some View {
        if let words = food.attribution {
            Text("Source: \(words)")
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
        }
    }

    private var buttons: some View {
        PinnedBar {
            Button(actionTitle) { if let grams { onDone(grams) } }
                .buttonStyle(.capsule(.action))
                .disabled(grams == nil)
                .accessibilityIdentifier("log")
            if let onMore {
                Button { if let grams { onMore(grams) } } label: {
                    Text("Add another food").frame(maxWidth: .infinity)
                }
                .buttonStyle(.capsule(.field))
                .disabled(grams == nil)
            }
        }
    }
}

/// The ruler of the day with the food that is being chosen, and what will be left.
struct DayPreview: View {
    let day: DiaryDay

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            DayRuler(DayRulerLayout(day), size: .pinned)
            if let line = day.headline.line {
                Text("With it: \(line)")
                    .font(Typo.rowSub)
                    .foregroundStyle(day.headline.kind == .over ? Theme.over : Theme.ink2)
                    .accessibilityLabel(Text("With it: \(Wording.spoken(day.headline, goal: day.goals?.kcal))"))
            }
        }
    }
}

/// "− 1.5 +": portions and servings in halves. VoiceOver swipes up and down on it.
struct CountStepper: View {
    let value: Double
    /// What is counted, for VoiceOver.
    let title: String
    let onChange: (Double) -> Void

    static let step = 0.5
    static let limit = 100.0
    /// The next half up or down from any number, never under a half.
    static func next(_ value: Double, up: Bool) -> Double {
        let halves = value / step
        let moved = up ? (halves + 1e-6).rounded(.down) + 1 : (halves - 1e-6).rounded(.up) - 1
        return min(limit, max(step, moved * step))
    }

    var body: some View {
        HStack(spacing: 0) {
            button("minus", up: false)
            Text(verbatim: value > 0 ? NumberText.app(value, digits: 1) : NumberText.unknown)
                .numberStyle(.m)
                .foregroundStyle(Theme.ink)
                .rollingDigits(value)
                .lineLimit(1)
                .frame(minWidth: 32)
            button("plus", up: true)
        }
        .frame(minHeight: Space.tap)
        .background(Theme.field, in: Capsule())
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: NumberText.app(value, digits: 1)))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onChange(Self.next(value, up: true))
            case .decrement: onChange(Self.next(value, up: false))
            @unknown default: break
            }
        }
    }

    private func button(_ image: String, up: Bool) -> some View {
        Button { onChange(Self.next(value, up: up)) } label: {
            Image(systemName: image)
                .font(Typo.rowSub.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(minWidth: Space.tap, minHeight: Space.tap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(up ? value >= Self.limit : value <= Self.step)
    }
}

/// The gray capsule of a menu: "to Dinner ⌄".
struct MenuLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: Space.s2) {
            Text(verbatim: text)
                .multilineTextAlignment(.leading)
            Image(systemName: "chevron.down")
                .imageScale(.small)
                .accessibilityHidden(true)
        }
        .font(Typo.rowSub.weight(.semibold))
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Space.s4)
        .padding(.vertical, Space.s2)
        .frame(minHeight: 36)
        .background(Theme.field, in: Capsule())
        // 36 points to look at, 44 to tap.
        .padding(.vertical, Space.s1)
        .contentShape(Rectangle())
    }
}

#Preview("Amount") {
    AmountSheet(food: Food(id: "egg", name: "Egg, boiled", source: .usda, isMine: false, per100: Nutrients(kcal: 155, protein: 12.6, fat: 10.6),
                           portions: [FoodPortion(name: "1 large", grams: 50, measure: PortionMeasure(unit: .large)),
                                      FoodPortion(name: "1 cup, chopped", grams: 136, measure: PortionMeasure(unit: .cup, text: "chopped"))],
                           attribution: "USDA FoodData Central (CC0)"),
                actionTitle: "Log to Dinner", meal: .dinner, day: .sample, onMore: { _ in }) { _ in }
        .demo()
}
