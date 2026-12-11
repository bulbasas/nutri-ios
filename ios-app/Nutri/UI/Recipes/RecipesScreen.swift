import NutriKit
import SwiftUI

/// The recipes of the person, also without a network. A tap opens a recipe, the capsule logs one portion of it at once.
///
/// The way inside lives in `app.router.recipes`, so that `app.go(.recipe(id:))`, a link or a widget opens a recipe.
struct RecipesScreen: View {
    @Environment(AppModel.self) private var app
    @State private var recipes: [Recipe]?
    @State private var failure: String?
    @State private var query = ""
    @State private var isCreating = false
    @State private var deleted: Recipe?

    var body: some View {
        @Bindable var router = app.router
        NavigationStack(path: $router.recipes) {
            List {
                if let failure, recipes != nil { NoteBox(String(localized: "Saved data is shown. \(failure)")).journalRow(bottom: Space.s3) }
                ForEach(shown) { recipe in
                    row(recipe)
                        .hairline(recipe.id != shown.first?.id)
                        .journalRow()
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .overlay { emptiness }
            .navigationTitle("Recipes")
            .searchable(text: $query, prompt: "Find a recipe")
            .refreshable { await refresh() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New recipe", systemImage: "plus") { isCreating = true }
                }
            }
            .navigationDestination(for: RecipeLink.self) { RecipeScreen(id: $0.id, isToBeEdited: $0.isEditing) }
            .confirmationDialog("Delete the recipe?", isPresented: isAsking, titleVisibility: .visible, presenting: deleted) { recipe in
                Button("Delete", role: .destructive) { Task { await delete(recipe) } }
            } message: { recipe in
                Text("“\(recipe.name)” will be deleted. What is already in the diary stays.")
            }
        }
        .task(id: app.versions.recipes) { if let saved = await app.store?.recipes()?.value { recipes = saved } }
        .task { await refresh() }
        .sheet(isPresented: $isCreating) {
            RecipeEditor(recipe: nil) { app.router.recipes.append(RecipeLink(id: $0.id)) }
        }
    }

    private var shown: [Recipe] { RecipeText.matching(query, in: recipes ?? []) }
    private var isAsking: Binding<Bool> { Binding(get: { deleted != nil }, set: { if !$0 { deleted = nil } }) }

    private func row(_ recipe: Recipe) -> some View {
        RecipeRow(recipe: recipe) {
            app.router.recipes.append(RecipeLink(id: recipe.id))
        } log: {
            Task { await app.log([.recipe(recipe, servings: 1, date: app.today, meal: app.currentMeal)]) }
        }
        .swipeActions(allowsFullSwipe: false) {
            Button("Delete") { deleted = recipe }.tint(Theme.danger)
        }
        .accessibilityAction(named: Text("Delete")) { deleted = recipe }
    }

    @ViewBuilder
    private var emptiness: some View {
        if let recipes {
            if recipes.isEmpty {
                EmptyState("No recipes yet", systemImage: "frying.pan", picture: .recipes,
                           text: "Create the first one or tell your AI: “save a recipe…”.", actionTitle: "New recipe") { isCreating = true }
            } else if shown.isEmpty {
                EmptyState("Nothing found", systemImage: "magnifyingglass")
            }
        } else if let failure {
            LoadFailure(reason: failure) { Task { await refresh() } }
        } else {
            ProgressView()
        }
    }

    private func refresh() async {
        guard let store = app.store else { return }
        do {
            recipes = try await store.refreshRecipes()
            failure = nil
        } catch {
            if let reason = ErrorText.optional(error) { failure = reason }
        }
    }
    private func delete(_ recipe: Recipe) async {
        guard let store = app.store, await app.attempt({ try await store.deleteRecipe(id: recipe.id) }) else { return }
        recipes?.removeAll { $0.id == recipe.id }
        app.notice = UndoNotice(String(localized: "Deleted"))
        app.play(.deleted)
    }
}

/// A photo or a letter, the name, the numbers of one portion, "+ 1 portion".
private struct RecipeRow: View {
    let recipe: Recipe
    let open: () -> Void
    let log: () -> Void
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
        .padding(.vertical, Space.s2)
    }

    private var words: some View {
        Button(action: open) {
            HStack(alignment: .center, spacing: Space.s3) {
                PhotoThumb(photoID: recipe.photoID, name: recipe.name)
                VStack(alignment: .leading, spacing: 2) {
                    name
                        .font(Typo.rowTitle)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                    EnergyLine(kcal: RecipeText.kcal(recipe), rest: RecipeText.details(recipe))
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Text(verbatim: RecipeText.spoken(recipe)))
    }
    /// The sign of a recipe the AI saved stands where a food has its star: beside the calories it took the room of "kcal per portion".
    private var name: Text {
        guard recipe.loggedBy != nil else { return Text(verbatim: recipe.name) }
        return Text(verbatim: Mark.ai.rawValue).font(Typo.caption).foregroundStyle(Theme.ai) + Text(verbatim: "\u{A0}" + recipe.name)
    }
    private var capsule: some View {
        AmountCapsule(RecipeText.count(1), isAdding: true, spoken: String(localized: "Log one portion, \(recipe.name)"), action: log)
    }
}

#Preview("Recipes") { RecipesScreen().demo() }
#Preview("Recipes: accessibility size") { RecipesScreen().demo().dynamicTypeSize(.accessibility2) }
