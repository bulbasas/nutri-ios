import NutriKit
import SwiftUI

/// One recipe: the photo, the numbers of a portion, the ingredients, how to cook it, and at the bottom how many portions to log.
struct RecipeScreen: View {
    let id: String
    /// Opens the editor as soon as the ingredients are there.
    var isToBeEdited = false
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var recipe: Recipe?
    @State private var failure: String?
    @State private var isGone = false
    @State private var servings = 1.0
    /// nil: today and the meal of this hour.
    @State private var target: AddTarget?
    @State private var isEditing = false
    @State private var wasEditorOpened = false
    @State private var isAsking = false
    @State private var isLogging = false
    @State private var isChoosingDay = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // Without the ingredients a change would erase them.
                    if recipe?.items != nil { Button("Edit") { isEditing = true }.accessibilityIdentifier("edit-recipe") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let recipe { more(recipe) }
                }
            }
            .task(id: id) { await load() }
            .sheet(isPresented: $isEditing) { RecipeEditor(recipe: recipe) { recipe = $0 } }
            .sheet(isPresented: $isChoosingDay) {
                DayPicker(title: "Choose a day", date: chosen.date) { target = AddTarget(date: $0, meal: chosen.meal) }
            }
            .confirmationDialog("Delete the recipe?", isPresented: $isAsking, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await delete() } }
            } message: {
                Text("What is already in the diary stays.")
            }
    }

    @ViewBuilder
    private var content: some View {
        if let recipe {
            RecipePage(recipe: recipe, failure: failure) { Task { await load() } }
                .safeAreaInset(edge: .bottom, spacing: 0) { bottom(recipe) }
        } else if isGone {
            EmptyState("This recipe is not there any more", systemImage: "frying.pan")
        } else if let failure {
            LoadFailure(reason: failure) { Task { await load() } }
        } else {
            ProgressView()
        }
    }

    private func more(_ recipe: Recipe) -> some View {
        Menu("More", systemImage: "ellipsis") {
            ShareLink("Share a link", item: Service.page("recipes/\(recipe.id)"))
            Button("Delete", systemImage: "trash", role: .destructive) { isAsking = true }
        }
    }

    // MARK: Logging

    private var chosen: AddTarget { target ?? AddTarget(date: app.today, meal: app.currentMeal) }

    /// The stepper and the button. A long press on the button chooses another meal or day; then it is written above.
    private func bottom(_ recipe: Recipe) -> some View {
        let kcal = NumberText.app.marked(recipe.perServing.kcal.map { $0 * servings })
        return PinnedBar {
            if target != nil {
                Text(verbatim: chosen.meal.asTarget + " · " + chosen.date.inWords(today: app.today))
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s3) { controls(recipe, kcal) }
                VStack(alignment: .leading, spacing: Space.s2) { controls(recipe, kcal) }
            }
        }
    }
    @ViewBuilder
    private func controls(_ recipe: Recipe, _ kcal: MarkedNumber) -> some View {
        CountStepper(value: servings, title: String(localized: "Portions")) {
            servings = $0
            app.play(.portion)
        }
        Button("Log · \(kcal.text) kcal") { Task { await log(recipe) } }
            .buttonStyle(.capsule(.action))
            .accessibilityLabel(Text(verbatim: spokenLog(kcal)))
            .contextMenu { targets }
            .accessibilityActions { targets }
    }
    private func spokenLog(_ kcal: MarkedNumber) -> String {
        [chosen.meal.logTitle, chosen.date.inWords(today: app.today), RecipeText.count(servings), Wording.spoken(kcal, Wording.spokenKcal)]
            .joined(separator: ", ")
    }
    @ViewBuilder
    private var targets: some View {
        ForEach(Meal.allCases, id: \.self) { meal in
            Button(meal.asTarget) { target = AddTarget(date: chosen.date, meal: meal) }
        }
        Button("Choose a day", systemImage: "calendar") { isChoosingDay = true }
    }

    private func log(_ recipe: Recipe) async {
        // The second tap of a double one.
        guard !isLogging else { return }
        isLogging = true
        defer { isLogging = false }
        let target = chosen
        guard await app.log([.recipe(recipe, servings: servings, date: target.date, meal: target.meal)]) else { return }
        self.target = nil
        servings = 1
        app.openDiary(target.date)
    }

    // MARK: Loading

    private func load() async {
        guard let store = app.store else { return }
        if recipe == nil { recipe = await store.recipe(id: id) }
        do {
            recipe = try await store.refreshRecipe(id: id)
            failure = nil
            if isToBeEdited, !wasEditorOpened {
                wasEditorOpened = true
                isEditing = true
            }
        } catch {
            if (error as? APIError)?.code == .notFound {
                recipe = nil
                isGone = true
            } else if let reason = ErrorText.optional(error) {
                failure = reason
            }
        }
    }
    private func delete() async {
        guard let store = app.store, await app.attempt({ try await store.deleteRecipe(id: id) }) else { return }
        app.notice = UndoNotice(String(localized: "Deleted"))
        app.play(.deleted)
        dismiss()
    }
}

/// What can be read of a recipe.
private struct RecipePage: View {
    let recipe: Recipe
    let failure: String?
    let retry: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let photo = recipe.photoID {
                        PhotoImage(photoID: photo)
                            .aspectRatio(1.35, contentMode: .fit)
                    }
                    VStack(alignment: .leading, spacing: Space.s4) {
                        head
                        numbers.frame(maxWidth: .infinity, alignment: .leading).card()
                        if let items = recipe.items { ingredients(items).card() } else { noIngredients }
                        RecipeFacts(recipe: recipe).padding(.vertical, -Space.s3).card().id(Self.facts)
                        if let text = recipe.instructions { method(text).card() }
                    }
                    .padding(.horizontal, Space.s5)
                    .padding(.vertical, Space.s4)
                }
                .task { await scrollForDemo(proxy) }
            }
            .photoUnderBar(recipe.photoID != nil)
        }
    }

    private static let facts = "facts"
    /// The picture "recipe-facts" shows the score and the composition.
    private func scrollForDemo(_ proxy: ScrollViewProxy) async {
        #if DEBUG
        guard DemoLaunch.isOn, DemoLaunch.screen == .recipeFacts else { return }
        try? await Task.sleep(for: .milliseconds(500))
        proxy.scrollTo(Self.facts, anchor: .top)
        #endif
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: recipe.name)
                .font(Typo.screenTitle)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            origin
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
        }
    }
    private var origin: Text {
        let facts = RecipeText.facts(recipe, today: app.today, timeZone: app.clock.timeZone)
        guard let author = RecipeText.author(recipe) else { return Text(verbatim: facts) }
        return Text(verbatim: Mark.ai.rawValue + "\u{A0}" + author).foregroundStyle(Theme.ai) + Text(verbatim: " · " + facts)
    }

    private var numbers: some View {
        let kcal = RecipeText.kcal(recipe)
        return VStack(alignment: .leading, spacing: Space.s2) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                MarkedText(kcal, .xl)
                Text("kcal per portion")
                    .font(Typo.rowTitle)
                    .foregroundStyle(Theme.ink2)
            }
            // The font keeps room for accents and tails; digits have neither.
            .padding(.vertical, -Space.s2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(Wording.spoken(kcal, Wording.spokenKcal)) per portion"))
            if kcal.isUnknown {
                Text("The calories of an ingredient are unknown, so the sum is unknown too.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
            MacroBars(values: [Nutrient.protein, .fat, .carbs, .fiber].map { MacroValue($0, recipe.perServing[$0]) })
        }
    }

    private func ingredients(_ items: [Recipe.Item]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let failure { NoteBox(String(localized: "Saved data is shown. \(failure)")).padding(.bottom, Space.s3) }
            ColumnHeader(String(localized: "Ingredients for \(RecipeText.count(recipe.servings))"), trailing: String(localized: "g · kcal"))
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                IngredientLine(item: item).hairline(index > 0)
            }
        }
    }
    /// Opened for the first time without a network: the list of recipes comes without the ingredients.
    @ViewBuilder
    private var noIngredients: some View {
        if let failure {
            NoteBox(String(localized: "The ingredients are not on this iPhone yet. \(failure)"), actionTitle: "Retry", action: retry)
        } else {
            LoadingRow()
        }
    }

    private func method(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            SectionHeader(String(localized: "How to cook"))
            Text(verbatim: text)
                .font(.body)
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "Salmon, fillet   400   832". An estimate has its sign, an unknown number is a dash.
private struct IngredientLine: View {
    let item: Recipe.Item
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var gramsWidth: CGFloat = 48
    @ScaledMetric(relativeTo: .body) private var kcalWidth: CGFloat = 60

    private var kcal: MarkedNumber { NumberText.app.marked(item.nutrients.kcal, .entry(isEstimated: item.foodID == nil)) }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    HStack(alignment: .firstTextBaseline, spacing: Space.s4) {
                        Text(verbatim: Wording.amount(item.grams, unit: "g")).numberStyle(.s).foregroundStyle(Theme.ink2)
                        KcalSum(kcal, .s)
                    }
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                    name
                    Spacer(minLength: 0)
                    Text(verbatim: NumberText.app(item.grams))
                        .numberStyle(.s)
                        .foregroundStyle(Theme.ink2)
                        .frame(minWidth: gramsWidth, alignment: .trailing)
                    MarkedText(kcal, .s)
                        .frame(minWidth: kcalWidth, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }
    private var spoken: String { [item.name, Wording.spokenGrams(item.grams), Wording.spoken(kcal, Wording.spokenKcal)].joined(separator: ", ") }
    private var name: some View {
        Text(verbatim: item.name)
            .font(.body)
            .foregroundStyle(Theme.ink)
            .lineLimit(3)
    }
}

private extension View {
    /// iOS 26 draws the buttons of the bar as glass, so the photo can go up to the edge of the screen. Before it they would be lost on a photo.
    @ViewBuilder
    func photoUnderBar(_ hasPhoto: Bool) -> some View {
        if #available(iOS 26, *), hasPhoto { ignoresSafeArea(edges: .top) } else { self }
    }
}

#if DEBUG
#Preview("Recipe") { NavigationStack { RecipeScreen(id: DemoData.recipeID("bowl")) }.demo() }
#endif
