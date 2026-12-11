import NutriKit
import SwiftUI

/// An own food: by hand, with a barcode nobody knows, or from a label (`reading`). Saving works without a network.
struct FoodFormSheet: View {
    private let reading: LabelReading?
    private let onRetake: (() -> Void)?
    private let onSaved: (Food) -> Void
    @State private var original: FoodForm
    @State private var form: FoodForm
    /// The warnings the person has seen: the second tap saves as it is.
    @State private var seen: [LabelWarning] = []
    @State private var isSaving = false
    @State private var isAsking = false
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    /// - Parameter onRetake: takes the photo of the label again.
    init(draft: FoodDraft, reading: LabelReading? = nil, onRetake: (() -> Void)? = nil, onSaved: @escaping (Food) -> Void) {
        self.reading = reading
        self.onRetake = onRetake
        self.onSaved = onSaved
        let form = FoodForm(draft)
        _original = State(initialValue: form)
        _form = State(initialValue: form)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let reading { labelNotes(reading) }
                product
                values
                portion
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(reading == nil ? Text("Own food") : Text("Product from a label"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if form != original { isAsking = true } else { dismiss() } }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let onRetake { Button("Take the photo again", systemImage: "camera", action: onRetake) }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
        }
        .interactiveDismissDisabled(form != original)
        .confirmationDialog("Close without saving?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
        }
    }

    private func labelNotes(_ reading: LabelReading) -> some View {
        Section {
            Text("Read on this iPhone. The photo was not sent anywhere.")
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
            ForEach(reading.notes, id: \.self) { NoteBox($0) }
        }
        .listRowBackground(Theme.bg)
        .listRowSeparator(.hidden)
    }

    private var product: some View {
        Section {
            TextField("Name", text: $form.name, axis: .vertical)
                .lineLimit(1...3)
                .frame(minHeight: Space.tap)
            TextField("Brand, optional", text: $form.brand)
                .frame(minHeight: Space.tap)
            TextField("Barcode, optional", text: $form.barcode)
                .keyboardType(.numberPad)
                .frame(minHeight: Space.tap)
            if form.isBarcodeWrong { FieldProblem(text: String(localized: "A barcode has 8 to 14 digits.")) }
        }
        .listRowBackground(Theme.surface)
    }

    private var values: some View {
        Section {
            Picker("Values per", selection: $form.basis) {
                Text("per 100 g").tag(FoodBasis.g)
                Text("per 100 ml").tag(FoodBasis.ml)
            }
            .pickerStyle(.segmented)
            ForEach(Nutrient.allCases, id: \.self) { nutrient in
                NumberRow(title: nutrient.title, input: $form.nutrients[nutrient], unit: nutrient == .kcal ? Wording.kcal : Wording.gram,
                          detail: reading?.detail(nutrient, value: form.nutrients[nutrient].value))
            }
        } footer: {
            Text("An empty field means “unknown”, not zero.")
        }
        .listRowBackground(Theme.surface)
    }
    private var portion: some View {
        Section {
            NumberRow(title: String(localized: "Weight of one portion"), input: $form.serving, unit: Wording.unit(form.basis.rawValue))
        }
        .listRowBackground(Theme.surface)
    }

    private var bottom: some View {
        PinnedBar {
            if !seen.isEmpty { NoteBox(seen.map(\.text).joined(separator: "\n"), isWarning: true) }
            if let missing = form.missing {
                Text(verbatim: missing)
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
            Button { Task { await save() } } label: {
                if seen.isEmpty { Text("Save") } else { Text("Save as it is") }
            }
            .buttonStyle(.capsule(.action))
            .disabled(!form.canSave || isSaving)
        }
        .onChange(of: form) { if form.draft.warnings != seen { seen = [] } }
    }

    private func save() async {
        let draft = form.draft
        guard draft.warnings.isEmpty || draft.warnings == seen else {
            seen = draft.warnings
            app.play(.failed)
            return
        }
        // It stays so after a success: the sheet goes away, and a second tap must not make a second food.
        isSaving = true
        var food: Food?
        guard await app.change(.saved, nil, { food = try await $0.createFood(draft) }), let food else { return isSaving = false }
        onSaved(food)
    }
}

#Preview("Own food") { FoodFormSheet(draft: FoodDraft(name: "Curd snack", barcode: "4770000000013")) { _ in }.demo() }
