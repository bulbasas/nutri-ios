import NutriKit
import SwiftUI

/// What the person changes in an entry. With a weight the grams are edited and the rest follows them; without one, the calories. A dish has
/// only its weight: its calories and macros are the sum of its ingredients, which follow the weight.
struct EntryDraft: Hashable {
    let entry: DiaryEntry
    /// Grams, or calories for an entry without a weight.
    var amount: NumberInput
    var meal: Meal
    var date: DiaryDate
    private let firstAmount: NumberInput

    init(_ entry: DiaryEntry) {
        self.entry = entry
        // The server takes up to 10 kg.
        firstAmount = entry.isEditedByWeight ? .amount(entry.grams) : NumberInput(entry.nutrients.kcal, limit: 100_000, digits: 0)
        amount = firstAmount
        meal = entry.meal
        date = entry.date
    }

    private var isAmountChanged: Bool { amount != firstAmount }
    /// What to write under the field; nil: nothing is wrong with it.
    var problem: String? { isAmountChanged && amount.isEmpty ? String(localized: "Enter a number") : amount.message }
    /// nil: what is typed cannot be saved.
    var change: EntryChange? {
        guard problem == nil else { return nil }
        var change = EntryChange(meal: meal == entry.meal ? nil : meal, date: date == entry.date ? nil : date)
        if isAmountChanged {
            if entry.isEditedByWeight { change.grams = amount.value } else if !entry.isDish { change.kcal = amount.value }
        }
        return change
    }
    /// The field of the amount: a dish without a weight (there is none from the server) has nothing to type.
    var hasAmount: Bool { entry.isEditedByWeight || !entry.isDish }
    /// The entry with what is typed so far.
    var result: DiaryEntry { change?.applied(to: entry) ?? entry }
}

/// An entry of the diary: how much, which meal, which day, a photo.
struct EntrySheet: View {
    /// As it was when the sheet was opened; a new photo arrives while it is open.
    private let opened: DiaryEntry
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EntryDraft

    init(entry: DiaryEntry) {
        opened = entry
        _draft = State(initialValue: EntryDraft(entry))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s5) {
                head
                if draft.hasAmount { amount }
                if entry.isDish { DishSheetParts(entry: draft.result) }
                place
                EntryTotals(entry: draft.result)
                SimilarNote(similar: entry.similar)
                photo
                if let note = entry.note, !note.isEmpty { Text(verbatim: note).font(Typo.rowSub).foregroundStyle(Theme.ink2) }
                buttons
            }
            .padding(Space.s5)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.surface)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var entry: DiaryEntry { app.day?.day.entries.first { $0.id == opened.id } ?? opened }

    private var head: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: entry.name)
                .font(Typo.section)
                .foregroundStyle(Theme.ink)
                .lineLimit(3)
                .accessibilityAddTraits(.isHeader)
            // An estimate as a whole, or (a dish) only some of its ingredients.
            if let author = Authorship(entry, in: app.clock.timeZone) {
                AuthorLabel(author: author, detail: DishText.guess(entry))
            } else if let guess = DishText.guess(entry) {
                Text(verbatim: guess).font(Typo.caption).foregroundStyle(Theme.ink2)
            }
        }
        .padding(.top, Space.s3)
    }

    private var amount: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            LargeNumberField(title: entry.isEditedByWeight ? String(localized: "Amount") : Nutrient.kcal.title, input: $draft.amount, unit: unit)
                .selectsTextOnFocus()
            FieldProblem(text: draft.problem)
        }
    }
    private var unit: String { entry.isEditedByWeight ? Wording.unit(entry.unit == "ml" ? "ml" : "g") : Wording.kcal }

    private var place: some View {
        // Side by side when both fit, otherwise one under the other.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s4) {
                mealPicker
                Spacer(minLength: 0)
                datePicker
            }
            VStack(alignment: .leading, spacing: Space.s2) {
                mealPicker
                datePicker
            }
        }
        .frame(minHeight: Space.tap)
    }
    private var mealPicker: some View {
        Picker("Meal", selection: $draft.meal) {
            ForEach(Meal.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .accessibilityLabel(Text("Meal"))
    }
    private var datePicker: some View {
        DatePicker("Date", selection: $draft.date.noon(in: app.clock.timeZone), in: ...DayPicker.latest(app), displayedComponents: .date)
            .datePickerStyle(.compact)
            .labelsHidden()
            .accessibilityLabel(Text("Date"))
    }

    private var photo: some View {
        HStack(spacing: Space.s3) {
            PhotoThumb(photoID: entry.photoID)
            PhotoButton(hasPhoto: entry.photoID != nil) { jpeg in
                await app.setPhoto(jpeg, of: entry)
            } onRemove: {
                Task { await app.update(entry, EntryChange(photoID: .clear)) }
            } label: {
                Label(entry.photoID == nil ? "Add a photo" : "Change the photo", systemImage: "camera")
                    .font(Typo.rowSub.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .frame(minHeight: Space.tap)
                    .contentShape(Rectangle())
            }
            Spacer(minLength: 0)
        }
    }

    private var buttons: some View {
        VStack(spacing: Space.s2) {
            Button("Save") { Task { await save() } }
                .buttonStyle(.capsule(.action))
                .disabled(draft.change == nil)
                .accessibilityIdentifier("save")
            Button(role: .destructive) {
                dismiss()
                Task { await app.delete(entry) }
            } label: {
                Text("Delete")
                    .font(Typo.button)
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, minHeight: Space.tap)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("delete")
        }
        .padding(.top, Space.s2)
    }

    private func save() async {
        guard let change = draft.change else { return }
        if await app.update(entry, change) { dismiss() }
    }
}

/// The ingredients of a dish under its weight, at the weight that is typed: only the weight of the whole dish changes.
private struct DishSheetParts: View {
    let entry: DiaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                Text(verbatim: DishText.count(entry.components.count))
                Spacer(minLength: Space.s2)
                Text(verbatim: Wording.kcal).accessibilityHidden(true)
            }
            .font(Typo.caption.weight(.semibold))
            .foregroundStyle(Theme.ink2)
            .accessibilityAddTraits(.isHeader)
            DishPartList(parts: entry.components, indent: 0)
            Text("The calories, protein, fat and carbs of a dish are the sum of its ingredients. You change the weight of the whole dish, and the ingredients follow.")
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dish-sheet-parts")
    }
}

/// Calories in large digits, the macros and the fibre under them.
private struct EntryTotals: View {
    let entry: DiaryEntry

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            KcalSum(EntryText.kcal(entry), .l)
            Text(verbatim: line)
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
                .accessibilityLabel(Text(verbatim: spoken))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Space.s3)
        .hairline()
    }

    private static let shown: [Nutrient] = [.protein, .fat, .carbs, .fiber]
    /// "Protein 31 g · Fat 17 g · Carbs 46 g · Fibre —"
    private var line: String {
        Self.shown.map { n in
            let value = entry.nutrients[n]
            return n.title + "\u{A0}" + NumberText.app(value, digits: 1) + (value == nil ? "" : "\u{A0}" + Wording.gram)
        }
        .joined(separator: " · ")
    }
    private var spoken: String {
        Self.shown.map { n in
            String(localized: "\(n.title): \(Wording.spoken(NumberText.app.marked(entry.nutrients[n], digits: 1), Wording.spokenGrams))")
        }
        .joined(separator: ", ")
    }
}

#Preview("Entry") {
    Color.clear.sheet(isPresented: .constant(true)) { EntrySheet(entry: DiaryEntry.samples[4]) }.demo()
}
#Preview("A dish") {
    Color.clear.sheet(isPresented: .constant(true)) { EntrySheet(entry: DiaryEntry.dishSample) }.demo()
}
