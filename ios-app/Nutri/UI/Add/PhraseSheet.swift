import NutriKit
import SwiftUI

/// A meal in words: "200 g of curd, two eggs". The words are taken apart on the phone, without an AI; the foods are looked for in the
/// database. Nothing is in the diary until the person presses the button.
struct PhraseSheet: View {
    private let day: DiaryDay?
    private let actions: AddActions
    @State private var text: String
    @State private var draft: FoodLogDraft?
    @State private var original: FoodLogDraft?
    @State private var isWorking = false
    @State private var foundNothing = false
    @State private var isAsking = false
    @State private var edit: Edit?
    @FocusState private var isFocused: Bool
    @Environment(AppModel.self) private var app

    private enum Edit: Hashable, Identifiable {
        case grams(UUID)
        case food(UUID)
        var id: Self { self }
    }

    /// With a text it is taken apart at once.
    init(text: String = "", day: DiaryDay?, actions: AddActions) {
        _text = State(initialValue: text)
        self.day = day
        self.actions = actions
    }

    var body: some View {
        NavigationStack {
            Group {
                if let draft { review(draft) } else { writing }
            }
            .background(Theme.bg)
            .navigationTitle(draft == nil ? Text("What did you eat?") : Text("Check it"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { if isChanged { isAsking = true } else { actions.close() } }
                }
            }
        }
        .interactiveDismissDisabled(isChanged || isWorking)
        .confirmationDialog("Close without saving?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive, action: actions.close)
        }
        .sheet(item: $edit) { editor($0).sheetNotices() }
    }
    private var isChanged: Bool { draft != nil && draft != original }

    // MARK: Writing

    private var writing: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s3) {
                TextEditor(text: $text)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 140)
                    .padding(Space.s3)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Radius.r2, style: .continuous))
                    .focused($isFocused)
                    .accessibilityLabel(Text("What did you eat?"))
                Text("For example: 200 g of curd, two eggs and a cup of coffee with milk. You can dictate with the keyboard.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
                if foundNothing { NoteBox(String(localized: "No food was found in these words. Try to write it another way."), isWarning: true) }
            }
            .padding(Space.s5)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedBar {
                Button { Task { await parse() } } label: {
                    if isWorking { ProgressView().tint(Theme.onAction) } else { Text("Take apart") }
                }
                .buttonStyle(.capsule(.action))
                .disabled(isWorking || phrase.isEmpty)
            }
        }
        .onChange(of: text) { foundNothing = false }
        // Coming back from the draft to change the words, the text is there but must wait for the button.
        .task { if original == nil, !phrase.isEmpty { await parse() } else { isFocused = true } }
    }
    private var phrase: String { String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(PhraseParser.maxLength)) }

    private func parse() async {
        guard let store = app.store else { return }
        isWorking = true
        defer { isWorking = false }
        var new = PhraseParser.draft(from: phrase, language: .app)
        guard !new.items.isEmpty else { return foundNothing = true }
        let recent = await store.recentFoods()?.value ?? []
        await new.findFoods(recent: recent) { try await store.searchFoods($0).foods }
        // "Yesterday for breakfast": the menus at the top show it, and can change it.
        if let offset = new.dayOffset { app.addTarget.date = app.today.adding(days: offset) }
        if let meal = new.items.first?.meal, new.items.allSatisfy({ $0.meal == meal }) {
            app.addTarget.meal = meal
            for i in new.items.indices { new.items[i].meal = nil }
        }
        isFocused = false
        original = new
        draft = new
    }

    // MARK: Checking

    private func review(_ draft: FoodLogDraft) -> some View {
        List {
            VStack(alignment: .leading, spacing: Space.s2) {
                Text(verbatim: phrase)
                    .font(Typo.rowTitle)
                    .foregroundStyle(Theme.ink)
                    .padding(Space.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.field, in: RoundedRectangle(cornerRadius: Radius.r2, style: .continuous))
                Text("Taken apart on this iPhone. The names of the foods are looked for in the nutri database.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
                HStack(spacing: Space.s2) {
                    MealMenu()
                    Button("Change the words") { self.draft = nil }.buttonStyle(.capsule(.field))
                }
                if app.addTarget.date != app.today {
                    Text(verbatim: app.addTarget.date.inWords(today: app.today))
                        .font(Typo.rowSub)
                        .foregroundStyle(Theme.ink2)
                }
            }
            .journalRow(top: Space.s3, bottom: Space.s3)
            ForEach(draft.items) { item in
                DraftRow(item: item) { change(item.id) { $0.isIncluded.toggle() } } grams: {
                    edit = .grams(item.id)
                } food: { food in
                    change(item.id) { $0.select(food) }
                } search: {
                    edit = .food(item.id)
                }
                .hairline()
                .journalRow()
                .swipeActions { Button("Delete", role: .destructive) { remove(item.id) } }
                .accessibilityAction(named: Text("Delete")) { remove(item.id) }
            }
            if let day, !entries.isEmpty { DayPreview(day: day.adding(entries)).journalRow(top: Space.s5, bottom: Space.s4) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PinnedBar {
                if !draft.canLog, !draft.included.isEmpty {
                    Text("Choose the food and the amount of every ticked item, or untick it.")
                        .font(Typo.rowSub)
                        .foregroundStyle(Theme.ink2)
                }
                SumLine(count: draft.included.count, kcal: DraftText.kcal(draft))
                Button(app.addTarget.meal.logTitle) { Task { _ = await actions.log(entries) } }
                    .buttonStyle(.capsule(.action))
                    .disabled(!draft.canLog)
            }
        }
    }
    private var entries: [NewEntry] { draft?.entries(date: app.addTarget.date, meal: app.addTarget.meal) ?? [] }

    private func change(_ id: UUID, _ work: (inout FoodLogDraft.Item) -> Void) {
        guard let i = draft?.items.firstIndex(where: { $0.id == id }) else { return }
        if var item = draft?.items[i] {
            work(&item)
            draft?.items[i] = item
        }
    }
    private func remove(_ id: UUID) {
        draft?.items.removeAll { $0.id == id }
        app.play(.deleted)
        if draft?.items.isEmpty == true { draft = nil }
    }

    @ViewBuilder
    private func editor(_ edit: Edit) -> some View {
        switch edit {
        case .grams(let id):
            if let item = draft?.items.first(where: { $0.id == id }), let food = item.food {
                AmountSheet(food: food, grams: item.grams, actionTitle: String(localized: "Done")) { grams in
                    change(id) { $0.setGrams(grams) }
                    self.edit = nil
                }
            }
        case .food(let id):
            FoodChooser(query: draft?.items.first { $0.id == id }?.name ?? "") { food, grams in
                change(id) { item in
                    item.select(food)
                    if let grams { item.setGrams(grams) }
                }
                self.edit = nil
            }
        }
    }
}

/// The words of a draft.
enum DraftText {
    /// A usual weight, "about 200 g" and an estimated food all give "≈".
    static func isEstimate(_ item: FoodLogDraft.Item) -> Bool {
        if item.food?.isEstimated ?? (item.estimate != nil) { return true }
        switch item.gramsOrigin {
        case .typical, .ai: return true
        case .edited, .missing: return false
        case .stated, .product: return item.amount?.isApproximate ?? false
        }
    }
    static func kcal(_ item: FoodLogDraft.Item) -> MarkedNumber {
        NumberText.app.marked(item.nutrients?.kcal, .entry(isEstimated: isEstimate(item)))
    }
    static func kcal(_ draft: FoodLogDraft) -> MarkedNumber {
        let sum = draft.totals
        return NumberText.app.marked(sum.totals.kcal, .sum(isIncomplete: sum.incomplete.contains(.kcal), hasEstimates: draft.included.contains(where: isEstimate)))
    }
    /// "from the database · 82 kcal per 100 g"
    static func source(_ item: FoodLogDraft.Item) -> String? {
        item.food.map { food in (food.isMine ? String(localized: "own food") : String(localized: "from the database")) + " · " + FoodText.energy(food) }
    }
    /// What has to be looked at, in words.
    static func doubt(_ item: FoodLogDraft.Item) -> String? {
        switch item.problem {
        case .noFood: return item.candidates.isEmpty ? String(localized: "This food was not found. Look for it by another name.") : String(localized: "Choose which food it is.")
        case .noGrams: return String(localized: "The amount was not said. Enter it.")
        case .unknownCalories: return String(localized: "The calories are unknown. Choose a food.")
        case nil: break
        }
        guard item.needsCheck, let grams = item.grams, let food = item.food else { return nil }
        if item.confidence == .low { return String(localized: "There are similar foods with other calories. Check the choice.") }
        let amount = FoodText.amount(grams, of: food)
        return item.gramsOrigin == .typical ? String(localized: "The weight was not said, the usual \(amount) is taken. Check it.")
            : String(localized: "The amount is approximate. Check it.")
    }
}

/// One food of the draft: the tick, the name, where it comes from, the doubt in words, the amount and the choice of the food.
private struct DraftRow: View {
    let item: FoodLogDraft.Item
    let toggle: () -> Void
    let grams: () -> Void
    let food: (Food) -> Void
    let search: () -> Void
    @ScaledMetric(relativeTo: .body) private var tickSide: CGFloat = 24

    var body: some View {
        HStack(alignment: .top, spacing: Space.s1) {
            Button(action: toggle) {
                Image(systemName: item.isIncluded ? "checkmark.circle.fill" : "circle")
                    .resizable()
                    .scaledToFit()
                    .frame(width: tickSide, height: tickSide)
                    .foregroundStyle(item.isIncluded ? Theme.ink : Theme.ink3)
                    .frame(minWidth: Space.tap, minHeight: Space.tap, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: name))
            .accessibilityValue(item.isIncluded ? Text("will be logged") : Text("will not be logged"))
            VStack(alignment: .leading, spacing: Space.s1) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                    Text(verbatim: name)
                        .font(Typo.rowTitle)
                        .foregroundStyle(Theme.ink)
                        .lineLimit(3)
                        .accessibilityHidden(true)
                    Spacer(minLength: 0)
                    MarkedText(DraftText.kcal(item), .m)
                        .accessibilityLabel(Text(verbatim: Wording.spoken(DraftText.kcal(item), Wording.spokenKcal)))
                }
                if let source = DraftText.source(item) {
                    Text(verbatim: source).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                }
                // Another meal than the one in the menu: "eggs for breakfast, soup for lunch".
                if let meal = item.meal {
                    Text(verbatim: meal.asTarget).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                }
                if item.isIncluded, let doubt = DraftText.doubt(item) {
                    Text(verbatim: doubt).font(Typo.rowSub.weight(.semibold)).foregroundStyle(Theme.over)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s2) { controls }
                    VStack(alignment: .leading, spacing: 0) { controls }
                }
            }
            .opacity(item.isIncluded ? 1 : 0.5)
        }
        .padding(.vertical, Space.s2)
        .accessibilityElement(children: .contain)
    }

    private var name: String { item.food?.name ?? item.name }

    @ViewBuilder
    private var controls: some View {
        if let chosen = item.food {
            let amount = item.grams.map { FoodText.amount($0, of: chosen) } ?? NumberText.unknown
            let spoken = item.grams.map { FoodText.spokenAmount($0, of: chosen) } ?? String(localized: "unknown")
            AmountCapsule(amount, isDoubtful: item.gramsOrigin == .typical || item.gramsOrigin == .missing,
                          spoken: String(localized: "Amount: \(spoken)"), action: grams)
        }
        Menu {
            ForEach(item.candidates) { candidate in
                Button(candidate.name + " · " + FoodText.energy(candidate)) { food(candidate) }
            }
            Button("Find another food", systemImage: "magnifyingglass", action: search)
        } label: {
            MenuLabel(text: item.food == nil ? String(localized: "Choose the food") : String(localized: "Another food"))
        }
    }
}

/// The search for one food of the draft. A tap chooses the food, the capsule the food with its amount.
struct FoodChooser: View {
    let onChoose: (Food, Double?) -> Void
    @State private var search: FoodSearch
    @State private var ownFood: FoodDraft?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    init(query: String, onChoose: @escaping (Food, Double?) -> Void) {
        self.onChoose = onChoose
        let search = FoodSearch()
        search.query = query
        _search = State(initialValue: search)
    }

    var body: some View {
        NavigationStack {
            List {
                FoodList(search: search, allowsQuickEntry: false, spokenCapsule: spokenCapsule) { place in
                    switch place {
                    case .amount(let food, _): onChoose(food, nil)
                    case .ownFood(let draft): ownFood = draft
                    default: break
                    }
                } quickAdd: { food in
                    onChoose(food, search.amount(of: food))
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("Choose the food")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Product or barcode")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .navigationDestination(item: $ownFood) { draft in FoodFormSheet(draft: draft) { onChoose($0, nil) } }
        }
        .task { await search.readRecent(from: app.store) }
        .task(id: search.query) { await search.run(in: app.store) }
    }
    private func spokenCapsule(_ food: Food) -> String {
        let amount = FoodText.spokenAmount(search.quick(food), of: food)
        return String(localized: "Choose \(amount), \(food.name)")
    }
}

#Preview("In words") { PhraseSheet(day: .sample, actions: AddActions(open: { _ in }, close: {}, log: { _ in true })).demo() }
