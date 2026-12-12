import NutriKit
import SwiftUI

/// "Add": where the food goes, the recent foods with their usual amounts, the search, and the other ways to log.
///
/// One tap on a capsule logs at once. With a list started ("Add another food") the capsules fill the list instead, and everything is logged
/// together. After logging the app returns to the diary, to the day that has changed.
struct AddScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var search = FoodSearch()
    @State private var tray = FoodTray()
    @State private var place: AddPlace?
    /// Opens when the sheet that is on the screen has gone.
    @State private var next: AddPlace?
    /// The diary of the day the food goes to.
    @State private var day: DiaryDay?
    /// Foods whose capsule was tapped and is being logged: the second tap of a double one does nothing.
    @State private var loggingFoods: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                AddHead(day: day) { open(.day) }
                    .journalRow(top: Space.s1, bottom: Space.s3)
                if hasRoomForTools == false, search.isIdle {
                    AddTools(action: choose)
                        .journalRow(bottom: Space.s4)
                }
                FoodList(search: search, spokenCapsule: spokenCapsule, open: open, quickAdd: quickAdd, addToTray: tray.isEmpty ? addToTray : nil)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Add")
            .foodSearchField($search.query)
            .refreshable { await search.refreshRecent(from: app.store) }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
        }
        .task(id: app.versions.recentFoods) { await search.readRecent(from: app.store) }
        .task { await search.refreshRecent(from: app.store) }
        .task(id: search.query) { await search.run(in: app.store) }
        .followDay(app.addTarget.date, $day)
        .onChange(of: app.router.addAction, initial: true) { _, action in
            guard let action else { return }
            app.router.addAction = nil
            switch action {
            case .scan: open(.scanner)
            case .quick: open(.quick(name: ""))
            case .ownFood: open(.ownFood(FoodDraft()))
            case .phrase(let text): open(.phrase(text))
            case .label(let photo): open(.label(barcode: nil, photo: photo))
            case .product(let code): Task { await openProduct(code) }
            }
        }
        .sheet(item: $place.only(\.isSheet), onDismiss: openNext) { AddSheet(place: $0, day: plannedDay, tray: $tray, actions: actions).sheetNotices() }
        .fullScreenCover(item: $place.only(\.isCover), onDismiss: openNext) { AddSheet(place: $0, day: plannedDay, tray: $tray, actions: actions).sheetNotices() }
    }

    /// With larger text the tiles are the first rows of the list: pinned at the bottom they would take half of the screen.
    private var hasRoomForTools: Bool { typeSize <= .xLarge }
    /// The day with everything that is already in the list.
    private var plannedDay: DiaryDay? { day?.adding(tray.entries(for: app.addTarget)) }

    @ViewBuilder
    private var bottom: some View {
        if !tray.isEmpty || (hasRoomForTools && search.isIdle) {
            VStack(spacing: 0) {
                if hasRoomForTools, search.isIdle {
                    // The list fades out before the tiles. The last row scrolls out from under both.
                    LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg], startPoint: .top, endPoint: .bottom)
                        .frame(height: Space.s6)
                    AddTools(action: choose)
                        .padding(.horizontal, Space.s5)
                        .padding(.bottom, Space.s2)
                        .background(Theme.bg)
                }
                if !tray.isEmpty {
                    TrayBar(tray: tray, meal: app.addTarget.meal) { open(.tray) } log: { Task { await actions.log(tray.entries(for: app.addTarget)) } }
                }
            }
        }
    }

    // MARK: Going somewhere

    private var actions: AddActions {
        AddActions(open: open, close: { place = nil }, log: log)
    }
    private func choose(_ tool: AddTool) { open(tool.place) }
    /// One sheet at a time: another one waits until this one has gone.
    private func open(_ new: AddPlace) {
        guard place != nil else { return place = new }
        next = new
        place = nil
    }
    private func openNext() {
        guard let new = next else { return }
        next = nil
        place = new
    }

    /// A code that is known already, without the camera. The search says what is wrong when there is no such product or no network.
    private func openProduct(_ code: String) async {
        guard let food = try? await app.store?.food(barcode: code) else { return search.query = code }
        // The last amount comes from them, and a screen that has just opened may not have read them yet.
        if search.recent == nil { await search.readRecent(from: app.store) }
        open(.amount(search.withLastAmount(food), source: .barcode))
    }

    // MARK: Logging

    /// false: it could not be saved, the sheet stays open and says why.
    @discardableResult
    private func log(_ entries: [NewEntry]) async -> Bool {
        guard await app.log(entries) else { return false }
        next = nil
        place = nil
        // What was gathered in the list stays when something else was logged meanwhile.
        let ids = Set(entries.map(\.id))
        if tray.items.allSatisfy({ ids.contains($0.id) }) { tray = FoodTray() }
        search.clear()
        app.openDiary(app.addTarget.date)
        return true
    }
    private func quickAdd(_ food: Food) {
        guard tray.isEmpty else { return addToTray(food) }
        guard loggingFoods.insert(food.id).inserted else { return }
        let target = app.addTarget, entry = NewEntry.food(food, grams: search.amount(of: food), date: target.date, meal: target.meal)
        Task {
            await log([entry])
            loggingFoods.remove(food.id)
        }
    }
    private func addToTray(_ food: Food) {
        tray.add(food, grams: search.amount(of: food), target: app.addTarget)
        app.play(.portion)
    }
    private func spokenCapsule(_ food: Food) -> String {
        let amount = FoodText.spokenAmount(search.quick(food), of: food)
        return tray.isEmpty ? String(localized: "Log \(amount), \(food.name)") : String(localized: "Add \(amount) to the list, \(food.name)")
    }
}

/// What a sheet of "Add" can do.
struct AddActions {
    let open: (AddPlace) -> Void
    let close: () -> Void
    let log: ([NewEntry]) async -> Bool
}

/// What "Add" opens over itself.
enum AddPlace: Hashable, Identifiable {
    case amount(Food, source: EntrySource)
    case tray
    case quick(name: String)
    case ownFood(FoodDraft)
    /// In words. With a text it is taken apart at once.
    case phrase(String)
    case day
    case scanner
    /// The camera for a nutrition label, then the form. The barcode comes from the scanner. With a photo the camera is not needed.
    case label(barcode: String?, photo: Data? = nil)

    var id: Self { self }
    var isCover: Bool {
        switch self {
        case .scanner, .label: true
        case .amount, .tray, .quick, .ownFood, .phrase, .day: false
        }
    }
    var isSheet: Bool { !isCover }
}

private extension Binding where Value == AddPlace? {
    /// The place when it is of this kind: one state serves the sheets and the covers.
    @MainActor
    func only(_ kind: KeyPath<AddPlace, Bool>) -> Binding<AddPlace?> {
        Binding(get: { wrappedValue.flatMap { $0[keyPath: kind] ? $0 : nil } }, set: { new in
            // A closing sheet must not close what has been opened in its place.
            if new != nil || wrappedValue?[keyPath: kind] == true { wrappedValue = new }
        })
    }
}

/// The sheets of "Add" by their place.
private struct AddSheet: View {
    let place: AddPlace
    let day: DiaryDay?
    @Binding var tray: FoodTray
    let actions: AddActions
    @Environment(AppModel.self) private var app
    /// One for the open sheet: "Log" pressed twice, also while the sheet is closing, logs the food once.
    @State private var entryID = LocalID.make()

    var body: some View {
        let target = app.addTarget
        switch place {
        case .amount(let food, let source):
            AmountSheet(food: food, actionTitle: tray.isEmpty ? target.meal.logTitle : String(localized: "Add to the list"),
                        meal: target.meal, day: day, onMore: tray.isEmpty ? { addToTray(food, $0, source) } : nil) { grams in
                if tray.isEmpty {
                    Task { _ = await actions.log([.food(food, grams: grams, date: target.date, meal: target.meal, source: source, id: entryID)]) }
                } else {
                    addToTray(food, grams, source)
                }
            }
        case .tray:
            TraySheet(tray: $tray, day: day, actions: actions)
        case .day:
            DayPicker(title: "Choose a day", date: target.date) { app.addTarget.date = $0 }
        case .quick(let name):
            QuickSheet(name: name, meal: target.meal, day: day) { entry in await actions.log([entry]) }
        case .ownFood(let draft):
            FoodFormSheet(draft: draft) { actions.open(.amount($0, source: .manual)) }
        case .phrase(let text):
            PhraseSheet(text: text, day: day, actions: actions)
        case .scanner:
            ScannerScreen(day: day, actions: actions)
        case .label(let barcode, let photo):
            LabelScreen(barcode: barcode, photo: photo) { actions.open(.amount($0, source: .manual)) }
        }
    }
    private func addToTray(_ food: Food, _ grams: Double, _ source: EntrySource) {
        tray.add(food, grams: grams, source: source, target: app.addTarget)
        app.play(.portion)
        actions.close()
    }
}

// MARK: - The top

/// "Left today 550 kcal" and two menus: the meal and the day.
private struct AddHead: View {
    let day: DiaryDay?
    let chooseDay: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            if let line = day?.headline.line, let day {
                Text(verbatim: line)
                    .font(Typo.caption)
                    .foregroundStyle(Theme.ink2)
                    .accessibilityLabel(Text(verbatim: Wording.spoken(day.headline, goal: day.goals?.kcal)))
            }
            TargetMenus(chooseDay: chooseDay)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Where the food goes: "to Dinner ⌄" "today ⌄". One under the other when they do not fit.
struct TargetMenus: View {
    let chooseDay: () -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s2) { menus }
            VStack(alignment: .leading, spacing: 0) { menus }
        }
    }

    @ViewBuilder
    private var menus: some View {
        MealMenu()
        let today = app.today
        Menu {
            ForEach([1, 0, -1, -2], id: \.self) { offset in
                let date = today.adding(days: offset)
                Button(date.inWords(today: today)) { app.addTarget.date = date }
            }
            Button("Choose a day", systemImage: "calendar", action: chooseDay)
        } label: {
            MenuLabel(text: app.addTarget.date.inWords(today: today))
        }
        .accessibilityLabel(Text("Day: \(app.addTarget.date.inWords(today: today))"))
    }
}
struct MealMenu: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var app = app
        Menu {
            Picker("Meal", selection: $app.addTarget.meal) {
                ForEach(Meal.allCases, id: \.self) { meal in Text(verbatim: meal.title).tag(meal) }
            }
            .pickerStyle(.inline)
        } label: {
            MenuLabel(text: app.addTarget.meal.asTarget)
        }
        .accessibilityLabel(Text("Meal: \(app.addTarget.meal.title)"))
    }
}

extension View {
    /// iOS 26 puts the field of the "Add" tab at the bottom, under the thumb. Before it the field stays under the title, and so it does
    /// from iOS 27 on: there the search tab is an ordinary page again and would hide the field until the list is pulled down.
    @ViewBuilder
    fileprivate func foodSearchField(_ text: Binding<String>) -> some View {
        if isSearchFieldInTheTabBar {
            searchable(text: text, prompt: "Product or barcode")
        } else {
            searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: "Product or barcode")
        }
    }
}

/// Only iOS 26 moves the field of the search tab into the bar at the bottom.
private var isSearchFieldInTheTabBar: Bool {
    if #available(iOS 27, *) { return false }
    if #available(iOS 26, *) { return true }
    return false
}

#Preview("Add") { AddScreen().demo() }
#Preview("Add: no connection") { AddScreen().demo(.offline) }
#Preview("Add: accessibility size") { AddScreen().demo().dynamicTypeSize(.accessibility2) }
