import NutriKit
import SwiftUI

/// "3 foods · ≈ 640 kcal" and the button that logs them all. A tap on the words opens the list.
struct TrayBar: View {
    let tray: FoodTray
    let meal: Meal
    let open: () -> Void
    let log: () -> Void

    var body: some View {
        PinnedBar {
            Button(action: open) { SumLine(count: tray.items.count, kcal: tray.kcal, isLink: true) }
                .buttonStyle(.plain)
            Button(meal.logTitle, action: log).buttonStyle(.capsule(.action))
        }
    }
}

/// "3 foods" on the left, "≈ 640 kcal" on the right.
struct SumLine: View {
    let count: Int
    let kcal: MarkedNumber
    /// More quiet words after the number of foods.
    var detail: String?
    var isLink = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            Text(verbatim: [words, detail].compactMap { $0 }.joined(separator: " · "))
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
            if isLink {
                Image(systemName: "chevron.up")
                    .font(Typo.micro)
                    .foregroundStyle(Theme.ink2)
                    .accessibilityHidden(true)
            }
            Spacer(minLength: 0)
            KcalSum(kcal, .l)
        }
        .frame(minHeight: Space.tap)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    private var words: String { String(localized: "\(count) foods") }
}

/// What was gathered: the amounts can be changed, a food can be taken out, everything is logged together.
struct TraySheet: View {
    @Binding var tray: FoodTray
    /// With everything in the list.
    let day: DiaryDay?
    let actions: AddActions
    @State private var edited: FoodTray.Item?
    @Environment(AppModel.self) private var app

    var body: some View {
        NavigationStack {
            List {
                TargetMenus { actions.open(.day) }
                    .journalRow(bottom: Space.s3)
                ForEach(tray.items) { item in
                    row(item)
                        .hairline()
                        .journalRow()
                        .swipeActions { Button("Delete", role: .destructive) { remove(item) } }
                }
                if let day { DayPreview(day: day).journalRow(top: Space.s5, bottom: Space.s4) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("Logged together")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", action: actions.close) } }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PinnedBar {
                    SumLine(count: tray.items.count, kcal: tray.kcal)
                    Button(app.addTarget.meal.logTitle) { Task { _ = await actions.log(tray.entries(for: app.addTarget)) } }
                        .buttonStyle(.capsule(.action))
                }
            }
        }
        .sheet(item: $edited) { item in
            AmountSheet(food: item.food, grams: item.grams, actionTitle: String(localized: "Done")) { grams in
                tray.setGrams(grams, of: item.id)
                edited = nil
            }
        }
    }

    private func row(_ item: FoodTray.Item) -> some View {
        HStack(alignment: .center, spacing: Space.s3) {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: item.food.name)
                    .font(Typo.rowTitle)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(3)
                AmountCapsule(FoodText.amount(item.grams, of: item.food),
                              spoken: String(localized: "Amount: \(FoodText.spokenAmount(item.grams, of: item.food))")) { edited = item }
            }
            Spacer(minLength: 0)
            MarkedText(item.kcal, .m)
                .accessibilityLabel(Text(verbatim: Wording.spoken(item.kcal, Wording.spokenKcal)))
        }
        .padding(.vertical, Space.s2)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Delete")) { remove(item) }
    }
    private func remove(_ item: FoodTray.Item) {
        tray.remove(item.id)
        app.play(.deleted)
        if tray.isEmpty { actions.close() }
    }
}
