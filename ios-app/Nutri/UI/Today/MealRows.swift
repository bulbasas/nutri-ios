import NutriKit
import SwiftUI

/// What a row of the journal can ask the diary for. The sheets and dialogs belong to the screen: a row may leave the list while they are open.
struct JournalActions {
    var open: (DiaryEntry) -> Void
    var delete: (DiaryEntry) -> Void
    var move: (DiaryEntry, Meal) -> Void
    /// Asks which meal.
    var chooseMeal: (DiaryEntry) -> Void
    var chooseDay: (DiaryEntry) -> Void
    var resolve: (Journal.Row) -> Void
    var add: (Meal) -> Void
    var repeatMeal: (RepeatOffer) -> Void
}

/// One meal as a card made of rows of the `List`: the head with the sum and "+", the entries, or "Like yesterday" when there are none.
struct MealRows: View {
    let part: Journal.MealPart
    let offer: RepeatOffer?
    let isToday: Bool
    let isNew: (DiaryEntry) -> Bool
    let actions: JournalActions

    var body: some View {
        MealHeader(meal: part.meal, kcal: part.kcal) { actions.add(part.meal) }
            .cardRow(isFirst: true, isLast: part.rows.isEmpty && offer == nil)
            .id(part.meal)
        ForEach(part.rows) { row in
            JournalEntryRow(row: row, isFirst: row.id == part.rows.first?.id, isLast: row.id == part.rows.last?.id, isNew: isNew(row.entry),
                            actions: actions)
        }
        if part.rows.isEmpty, let offer {
            RepeatRow(offer: offer, title: isToday ? "Like yesterday" : "Like the day before") { actions.repeatMeal(offer) }
                .cardRow(isLast: true)
        }
    }
}

private struct JournalEntryRow: View {
    let row: Journal.Row
    let isFirst: Bool
    let isLast: Bool
    let isNew: Bool
    let actions: JournalActions

    private var entry: DiaryEntry { row.entry }
    private var isRefused: Bool { row.rejection != nil }

    var body: some View {
        content
            .authorMark(entry.isByAI, isNew: isNew)
            .cardRow(isLast: isLast)
            .swipeActions(edge: .trailing, allowsFullSwipe: !isRefused) { trailing }
            .swipeActions(edge: .leading, allowsFullSwipe: false) { leading }
            .contextMenu { if !isRefused { menu } }
    }

    /// A dish has the line of its ingredients under the row: two buttons, the row opens the entry, the line its ingredients.
    @ViewBuilder
    private var content: some View {
        if entry.isDish {
            VStack(alignment: .leading, spacing: 0) {
                button
                DishFold(entry: entry)
            }
            .hairline(!isFirst)
        } else {
            button.hairline(!isFirst)
        }
    }

    private var button: some View {
        Button { isRefused ? actions.resolve(row) : actions.open(entry) } label: { label }
            .buttonStyle(.row)
            .accessibilityIdentifier("entry")
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let signature = row.signature {
                AuthorLabel(author: signature.author, detail: signature.isEstimate ? String(localized: "estimate") : nil)
                    .padding(.top, Space.s1)
            }
            EntryRow(row.content)
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if isRefused {
            Button("Not saved") { actions.resolve(row) }.tint(Theme.over)
        } else {
            Button("Delete", role: .destructive) { actions.delete(entry) }.tint(Theme.danger)
        }
    }
    @ViewBuilder
    private var leading: some View {
        if !isRefused { Button("Move") { actions.chooseMeal(entry) }.tint(Theme.ink2) }
    }
    @ViewBuilder
    private var menu: some View {
        Button("Edit", systemImage: "pencil") { actions.open(entry) }
        Menu("Move to", systemImage: "arrow.right") {
            ForEach(Meal.allCases.filter { $0 != entry.meal }, id: \.self) { meal in
                Button(meal.title) { actions.move(entry, meal) }
            }
        }
        Button("To another day", systemImage: "calendar") { actions.chooseDay(entry) }
        Button("Delete", systemImage: "trash", role: .destructive) { actions.delete(entry) }
    }
}

/// "Like yesterday: salmon, buckwheat · 610 kcal" and "Log".
struct RepeatRow: View {
    let offer: RepeatOffer
    let title: LocalizedStringKey
    let log: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s2) {
                    words
                    button
                }
            } else {
                HStack(alignment: .center, spacing: Space.s3) {
                    words
                    Spacer(minLength: 0)
                    button
                }
            }
        }
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Typo.rowTitle)
                .foregroundStyle(Theme.ink)
            Text(verbatim: offer.names + " · " + offer.kcal.text + "\u{A0}" + Wording.kcal)
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 3)
                .accessibilityLabel(Text(verbatim: offer.names + ", " + Wording.spoken(offer.kcal, Wording.spokenKcal)))
        }
        .accessibilityElement(children: .combine)
    }
    private var button: some View {
        Button("Log", action: log)
            .buttonStyle(.capsule)
            .accessibilityLabel(Text("Log \(offer.meal.title): \(offer.names)"))
            .accessibilityIdentifier("repeat")
    }
}

/// The last part of the diary, only when the person lets nutri read Apple Health. What is burned is never added to what is left.
struct ActivityRows: View {
    let date: DiaryDate
    /// The day's target counts activity: what was burned goes to the server and is added to the target.
    var counted: DayActivity?
    @Environment(AppModel.self) private var app
    @State private var activity: HealthActivity?

    var body: some View {
        SectionHeader(String(localized: "Activity"), picture: .activity) {
            Text(verbatim: "Apple Health").font(Typo.caption).foregroundStyle(Theme.ink2)
        }
        .cardRow(isFirst: true)
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: steps).font(Typo.rowTitle).foregroundStyle(Theme.ink)
            Text(verbatim: energy).font(Typo.rowSub).foregroundStyle(Theme.ink2)
            Text(note)
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
                .padding(.top, Space.s1)
        }
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .cardRow(isLast: true)
        .task(id: date) {
            activity = nil
            activity = try? await app.platform.health.activity(on: date, in: app.clock.timeZone)
        }
    }

    /// iOS does not say whether reading is allowed, so it is "no data", never "no access".
    private var steps: String {
        activity?.steps.map { String(localized: "\($0) steps") } ?? String(localized: "No data about steps")
    }
    private var energy: String {
        if let counted {
            guard let kcal = activity?.activeKcal ?? counted.burnedKcal else { return String(localized: "No data about active energy") }
            return String(localized: "\(NumberText.app(kcal)) kcal of active energy") + " · " + String(localized: "+\(NumberText.app(counted.addedKcal)) kcal to the target")
        }
        let place = String(localized: "only on this iPhone")
        guard let kcal = activity?.activeKcal else { return place }
        return String(localized: "\(NumberText.app(kcal)) kcal of active energy") + " · " + place
    }
    private var note: String {
        switch counted?.counted {
        case .half: String(localized: "Half of what is burned is added to the day’s target.")
        case .full: String(localized: "What is burned is added to the day’s target.")
        default: String(localized: "What is burned is not added to what is left.")
        }
    }
}
