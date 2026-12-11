import NutriKit
import SwiftUI
import UIKit

/// A new recipe or a change of one. Recipes are saved only through the network: when it fails the reason stands over the button and
/// everything typed stays.
struct RecipeEditor: View {
    private enum Photo {
        /// As the recipe has it.
        case kept
        case removed
        /// Taken just now. `id`: it is on the server already, only the recipe was not saved; it is not sent twice.
        case new(Data, UIImage, id: String?)
    }

    private let recipe: Recipe?
    private let onSaved: (Recipe) -> Void
    @State private var original: RecipeForm
    @State private var form: RecipeForm
    @State private var photo = Photo.kept
    @State private var failure: String?
    @State private var isSaving = false
    @State private var isPicking = false
    @State private var isAsking = false
    /// The id of a new recipe, the same at every "Save": after a lost answer the second try must not make a second recipe.
    @State private var newID = LocalID.make()
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    /// `recipe`: with its ingredients; nil: a new one.
    init(recipe: Recipe?, onSaved: @escaping (Recipe) -> Void) {
        self.recipe = recipe
        self.onSaved = onSaved
        let form = RecipeForm(recipe)
        _original = State(initialValue: form)
        _form = State(initialValue: form)
    }

    var body: some View {
        NavigationStack {
            Form {
                photoSection
                mainSection
                ingredientSection
                methodSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(recipe == nil ? Text("New recipe") : Text("Edit the recipe"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if hasChanges { isAsking = true } else { dismiss() } }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
            .disabled(isSaving)
        }
        .interactiveDismissDisabled(hasChanges || isSaving)
        .confirmationDialog("Close without saving?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
        }
        .sheet(isPresented: $isPicking) {
            IngredientPicker { food, grams in form.add(food, grams: grams) }.sheetNotices()
        }
        .sheetNotices()
    }

    private var hasChanges: Bool {
        if case .kept = photo { return form != original }
        return true
    }

    // MARK: Sections

    private var photoSection: some View {
        Section {
            PhotoButton(hasPhoto: hasPhoto) { jpeg in
                guard let image = UIImage(data: jpeg) else { return }
                photo = .new(jpeg, image, id: nil)
            } onRemove: {
                photo = recipe?.photoID == nil ? .kept : .removed
            } label: {
                photoLabel
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Theme.surface)
        }
    }
    private var hasPhoto: Bool {
        switch photo {
        case .kept: recipe?.photoID != nil
        case .removed: false
        case .new: true
        }
    }
    @ViewBuilder
    private var photoLabel: some View {
        if case .new(_, let image, _) = photo {
            Theme.field
                .overlay { Image(uiImage: image).resizable().scaledToFill() }
                .clipped()
                .aspectRatio(1.6, contentMode: .fit)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Change the photo"))
        } else if hasPhoto, let id = recipe?.photoID {
            PhotoImage(photoID: id)
                .aspectRatio(1.6, contentMode: .fit)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text("Change the photo"))
        } else {
            Label("Add a photo", systemImage: "camera")
                .font(Typo.rowTitle)
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, minHeight: Space.row)
                .contentShape(Rectangle())
        }
    }

    private var mainSection: some View {
        Section {
            TextField("Name", text: $form.name, axis: .vertical)
                .lineLimit(1...3)
                .frame(minHeight: Space.tap)
            NumberRow(title: String(localized: "Portions"), input: $form.servings, unit: "")
            NumberRow(title: String(localized: "Weight of the finished dish"), input: $form.yield, unit: Wording.gram,
                      prompt: form.ingredientGrams > 0 ? NumberText.app(form.ingredientGrams) : NumberText.unknown)
        } footer: {
            Text("An empty weight means the sum of the ingredients. Enter it when the dish boils down or takes up water.")
        }
        .listRowBackground(Theme.surface)
    }

    private var ingredientSection: some View {
        Section {
            ForEach($form.ingredients) { $ingredient in IngredientRow(ingredient: $ingredient) }
                .onDelete { form.ingredients.remove(atOffsets: $0) }
            Button("Add an ingredient", systemImage: "plus") { isPicking = true }
                .font(Typo.rowTitle)
                .foregroundStyle(Theme.ink)
                .frame(minHeight: Space.tap)
                .disabled(form.ingredients.count >= RecipeForm.maxIngredients)
        } header: {
            Text("Ingredients")
        } footer: {
            if form.ingredients.contains(where: \.isEstimate) {
                Text("An ingredient with ≈ is an estimate of an AI, not a food of the database. Only its weight can be changed.")
            }
        }
        .listRowBackground(Theme.surface)
    }

    private var methodSection: some View {
        Section {
            TextField("Steps, time, temperature", text: $form.instructions, axis: .vertical)
                .lineLimit(4...)
            if form.instructions.count > RecipeForm.maxText {
                FieldProblem(text: String(localized: "Only the first 5000 characters will be saved."))
            }
        } header: {
            Text("How to cook")
        }
        .listRowBackground(Theme.surface)
    }

    private var bottom: some View {
        PinnedBar {
            if let failure {
                NoteBox(failure + " " + String(localized: "Everything you entered stays here."), isWarning: true)
            }
            HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                // The first thing that is missing, until there is nothing to say.
                Text(verbatim: form.missing?.text ?? String(localized: "One portion"))
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
                Spacer(minLength: 0)
                KcalSum(form.kcalPerServing, .m)
            }
            Button { Task { await save() } } label: {
                if isSaving { ProgressView().tint(Theme.onAction) } else { Text("Save") }
            }
            .buttonStyle(.capsule(.action))
            .disabled(form.missing != nil || isSaving)
        }
    }

    // MARK: Saving

    private func save() async {
        isSaving = true
        failure = nil
        defer { isSaving = false }
        // An own food created a minute ago without a network has to be on the server first.
        if app.pendingCount > 0 { await app.sync() }
        guard let store = app.store else { return }
        let api = app.session.api
        do {
            var draft = form.draft
            switch photo {
            case .kept: break
            case .removed: draft.photoID = .clear
            case .new(let jpeg, let image, let known):
                let id: String
                if let known { id = known } else { id = try await api.uploadPhoto(jpeg) }
                photo = .new(jpeg, image, id: id)
                app.photos.remember(image, id: id)
                draft.photoID = .set(id)
            }
            let saved: Recipe
            if let recipe { saved = try await api.updateRecipe(id: recipe.id, draft) } else { saved = try await store.createRecipe(draft, id: newID) }
            app.play(.saved)
            dismiss()
            onSaved(saved)
            // The store has put a new one into the list itself.
            if recipe != nil { _ = try? await store.refreshRecipes() }
        } catch {
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }
}

/// The name, the weight that can be changed in place, the calories of this weight.
private struct IngredientRow: View {
    @Binding var ingredient: RecipeForm.Ingredient

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NumberRow(title: ingredient.item.name, input: $ingredient.grams, unit: Wording.gram)
            KcalSum(ingredient.kcal, .s)
                .padding(.bottom, Space.s2)
        }
    }
}

/// The search of "Add" for a recipe: the chosen food goes into the form, nothing is logged. Several foods one after another.
private struct IngredientPicker: View {
    let add: (Food, Double) -> Void
    @State private var search = FoodSearch()
    @State private var place: AddPlace?
    @State private var added = 0
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                FoodList(search: search, allowsQuickEntry: false, spokenCapsule: spokenCapsule, open: { place = $0 },
                         quickAdd: { choose($0, search.amount(of: $0)) })
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle(added == 0 ? Text("Add an ingredient") : Text("Added: \(added)"))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Product or barcode")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .task(id: app.versions.recentFoods) { await search.readRecent(from: app.store) }
        .task(id: search.query) { await search.run(in: app.store) }
        .sheet(item: $place) { place in
            switch place {
            case .amount(let food, _):
                AmountSheet(food: food, actionTitle: String(localized: "Add to the recipe")) { grams in
                    self.place = nil
                    choose(food, grams)
                }
            case .ownFood(let draft):
                FoodFormSheet(draft: draft) { self.place = .amount($0, source: .manual) }
            default:
                EmptyView()
            }
        }
    }

    private func choose(_ food: Food, _ grams: Double) {
        add(food, grams)
        added += 1
        search.clear()
        app.play(.portion)
    }
    private func spokenCapsule(_ food: Food) -> String {
        let amount = FoodText.spokenAmount(search.quick(food), of: food)
        return String(localized: "Add \(amount) to the recipe, \(food.name)")
    }
}

#Preview("New recipe") { RecipeEditor(recipe: nil) { _ in }.demo() }
