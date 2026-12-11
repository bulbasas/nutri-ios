import NutriKit
import SwiftUI

/// Only the calories, without a product. The name and the macros are optional; an empty field is unknown, not zero.
struct QuickSheet: View {
    private let meal: Meal
    private let day: DiaryDay?
    /// false: it was not saved, the sheet stays.
    private let onDone: (NewEntry) async -> Bool
    @State private var name: String
    @State private var kcal = NumberInput(limit: 20_000)
    @State private var macros = NutrientInputs(limits: (20_000, 5_000))
    @State private var isSaving = false
    /// One for the open sheet: pressed twice, it logs once.
    @State private var entryID = LocalID.make()
    @FocusState private var isFocused: Bool
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    init(name: String, meal: Meal, day: DiaryDay?, onDone: @escaping (NewEntry) async -> Bool) {
        _name = State(initialValue: name)
        self.meal = meal
        self.day = day
        self.onDone = onDone
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) {
                SheetHeader(String(localized: "Quick entry"))
                VStack(alignment: .leading, spacing: Space.s2) {
                    LargeNumberField(title: Nutrient.kcal.title, input: $kcal, unit: Wording.kcal)
                        .focused($isFocused)
                    FieldProblem(text: kcal.message)
                }
                TextField("Name, optional", text: $name)
                    .padding(.horizontal, Space.s4)
                    .frame(minHeight: Space.tap)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Radius.r2, style: .continuous))
                VStack(spacing: 0) {
                    ForEach([Nutrient.protein, .fat, .carbs], id: \.self) { nutrient in
                        NumberRow(title: nutrient.title, input: $macros[nutrient], unit: Wording.gram)
                            .hairline(nutrient != .protein)
                    }
                }
                Text("An empty field means “unknown”, not zero.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
                // Before a number is typed there is no "with it".
                if let day, let entry { DayPreview(day: day.adding([entry])) }
            }
            .padding(.horizontal, Space.s5)
            .padding(.vertical, Space.s4)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedBar {
                Button(meal.logTitle) { if let entry { Task { await log(entry) } } }
                    .buttonStyle(.capsule(.action))
                    .disabled(entry == nil || isSaving)
            }
        }
        .background(Theme.bg)
        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
        .presentationDragIndicator(.visible)
        .task { isFocused = true }
    }

    /// nil: there are no calories yet, or a field cannot be used.
    private var entry: NewEntry? {
        guard let kcal = kcal.value, macros.isValid else { return nil }
        let words = name.trimmingCharacters(in: .whitespacesAndNewlines), values = macros.values
        return .quick(name: words.isEmpty ? String(localized: "Quick entry") : words, kcal: kcal, protein: values.protein, fat: values.fat,
                      carbs: values.carbs, date: app.addTarget.date, meal: meal, id: entryID)
    }
    private func log(_ entry: NewEntry) async {
        isSaving = true
        defer { isSaving = false }
        _ = await onDone(entry)
    }
}

#Preview("Quick entry") { QuickSheet(name: "", meal: .dinner, day: .sample) { _ in true }.demo() }
