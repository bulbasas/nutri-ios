import NutriKit
import SwiftUI

/// The rows of "Add": the recent foods, or what was found. For a `List`.
struct FoodList: View {
    let search: FoodSearch
    /// Offers to log only the calories and to photograph a label. Not for an ingredient of a recipe.
    var allowsQuickEntry = true
    let spokenCapsule: (Food) -> String
    let open: (AddPlace) -> Void
    let quickAdd: (Food) -> Void
    /// "Add to a list" in the menu of a row; nil: there is no list, or the capsules fill it already.
    var addToTray: ((Food) -> Void)?

    var body: some View {
        if search.isIdle { recent } else { found }
    }

    // MARK: Recent

    @ViewBuilder
    private var recent: some View {
        if let foods = search.recent, !foods.isEmpty {
            ColumnHeader(String(localized: "Recent · per 100 g")).journalRow()
            rows(foods)
        } else if let failure = search.recentFailure {
            NoteBox(failure).journalRow()
        } else if search.recent == nil {
            LoadingRow().journalRow()
        } else {
            EmptyState("Recent foods will be here", systemImage: "clock",
                       text: "Find a product by its name or barcode, describe the meal in words or log only the calories.")
                .journalRow()
        }
    }

    // MARK: Found

    @ViewBuilder
    private var found: some View {
        if case .failed(let reason) = search.state {
            NoteBox(reason, isWarning: true).journalRow(bottom: Space.s3)
        }
        if !search.foods.isEmpty || !search.shopFoods.isEmpty {
            if !search.foods.isEmpty {
                ColumnHeader(String(localized: "Found · per 100 g")).journalRow()
                rows(search.foods)
            }
            // Under the foods of the database, which stay where they are, saying where they come from.
            if !search.shopFoods.isEmpty {
                ColumnHeader(String(localized: "Products from shops · Open Food Facts")).journalRow(top: search.foods.isEmpty ? 0 : Space.s4)
                rows(search.shopFoods)
            }
            if search.state == .done, !search.isAskingShops { if search.isFromPhone { offlineNote } else { ownFoodRow } }
        } else if search.state == .searching || search.isAskingShops {
            LoadingRow().journalRow()
        } else if search.foundNothing {
            if let code = search.barcode, !search.isFromPhone {
                UnknownBarcode(code: code, allowsLabel: allowsQuickEntry, open: open).journalRow(top: Space.s4)
            } else {
                NothingFound(text: search.text, isFromPhone: search.isFromPhone, allowsQuickEntry: allowsQuickEntry, open: open).journalRow(top: Space.s4)
            }
        }
    }
    private var offlineNote: some View {
        Text("These are the foods this iPhone knows. The shared database is available with a connection.")
            .font(Typo.rowSub)
            .foregroundStyle(Theme.ink2)
            .journalRow(top: Space.s4, bottom: Space.s4)
    }
    private var ownFoodRow: some View {
        Button("Create your own food") { open(.ownFood(FoodDraft(name: search.text))) }
            .buttonStyle(.capsule(.field))
            .journalRow(top: Space.s4, bottom: Space.s4)
    }

    private func rows(_ foods: [Food]) -> some View {
        ForEach(foods) { food in
            FoodRow(food: food, quick: search.quick(food), spokenCapsule: spokenCapsule(food)) {
                open(.amount(search.withLastAmount(food), source: search.barcode == nil ? .search : .barcode))
            } onCapsule: {
                quickAdd(food)
            }
            .listAction(addToTray.map { add in { add(food) } })
            .hairline(food.id != foods.first?.id)
            .journalRow()
        }
    }
}

private extension View {
    /// "Add to a list" under a long press and among the actions of VoiceOver.
    @ViewBuilder
    func listAction(_ add: (() -> Void)?) -> some View {
        if let add {
            contextMenu { Button("Add to a list", systemImage: "text.badge.plus", action: add) }
                .accessibilityAction(named: Text("Add to a list"), add)
        } else {
            self
        }
    }
}

/// The search has found nothing: log it in another way.
private struct NothingFound: View {
    let text: String
    let isFromPhone: Bool
    let allowsQuickEntry: Bool
    let open: (AddPlace) -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Nothing found", systemImage: "magnifyingglass")
        } description: {
            if isFromPhone {
                Text("No connection: only the foods this iPhone knows were looked through.")
            } else {
                Text("Nothing was found for “\(text)”. Try a shorter name.")
            }
        } actions: {
            if allowsQuickEntry { Button("Quick entry") { open(.quick(name: text)) }.buttonStyle(.capsule) }
            Button("Create your own food") { open(.ownFood(FoodDraft(name: text))) }.buttonStyle(.capsule(.field))
        }
    }
}

/// Nobody knows the barcode: the product can be added by hand.
struct UnknownBarcode: View {
    let code: String
    var allowsLabel = true
    let open: (AddPlace) -> Void

    var body: some View {
        ContentUnavailableView {
            Label {
                Text("This product is not in the database")
            } icon: {
                LargePicture(picture: .barcode)
            }
        } description: {
            Text(verbatim: code)
        } actions: {
            if allowsLabel { Button("Photograph the label") { open(.label(barcode: code)) }.buttonStyle(.capsule) }
            Button("Enter by hand") { open(.ownFood(FoodDraft(barcode: code))) }.buttonStyle(.capsule(.field))
        }
    }
}

struct LoadingRow: View {
    var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity, minHeight: 120)
    }
}
