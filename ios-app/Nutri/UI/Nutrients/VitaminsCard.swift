// The vitamins and minerals in one look: a row of "Today" and a part of "Progress". A tap opens the whole list (NutrientsSheet). Under those of
// today, when it is worth it, the way to "What fills the gaps".
// Both appear only when the server sends vitamins; an older one sends none, then there is nothing here.
import NutriKit
import SwiftUI

/// What the list of vitamins shows.
enum NutrientRange: Hashable, Sendable {
    /// The day that is open in the diary.
    case day
    /// The average of the last days.
    case days(Int)
}

/// "Today": the vitamins and minerals of the day, a row of the journal. While the server looks up those of a new food, the day is read again.
///
///     VitaminsRow(day: state.day)
struct VitaminsRow: View {
    let day: DiaryDay
    @Environment(AppModel.self) private var app
    @State private var catalogue: NutrientCatalogue?

    /// The server needs some seconds for a food it has not seen before.
    private static let pause = Duration.seconds(6), tries = 10
    private struct Lookup: Hashable {
        let date: DiaryDate
        let isOn: Bool
    }

    var body: some View {
        let hasSums = day.nutrients != nil && day.norms != nil && !day.entries.isEmpty
        if hasSums || day.nutrientsComing {
            let table = catalogue.flatMap { NutrientTable($0, day: day) }.flatMap { $0.main.isEmpty ? nil : $0 }
            let offersGaps = GapsPlan.canOffer(day, isOnline: app.isOnline)
            let isEmpty = table == nil && !day.nutrientsComing && !offersGaps
            VStack(alignment: .leading, spacing: 0) {
                if !isEmpty {
                    VStack(alignment: .leading, spacing: Space.s3) {
                        if let table {
                            CombButton(title: String(localized: "Vitamins and minerals"), table: table) { app.router.sheet = .nutrients(.day) }
                        }
                        if day.nutrientsComing {
                            Text("Looking up vitamins for new foods…")
                                .font(Typo.micro)
                                .foregroundStyle(Theme.ink2)
                        }
                        // As on the site: in the card of the vitamins, under them.
                        if offersGaps { GapsLink(day: day).hairline(table != nil || day.nutrientsComing) }
                    }
                    .card()
                }
            }
            // Never without a height: a list may not show such a row at all, and then its tasks would not start.
            .frame(maxWidth: .infinity, minHeight: 1, alignment: .leading)
            .loadsCatalogue($catalogue)
            .task(id: Lookup(date: day.date, isOn: day.nutrientsComing)) { await waitForVitamins() }
            .journalRow(bottom: isEmpty ? 0 : Space.s4)
        }
    }

    /// Ends by itself when the day comes without the mark: then the task has another id.
    private func waitForVitamins() async {
        guard day.nutrientsComing else { return }
        for _ in 0..<Self.tries {
            do { try await Task.sleep(for: Self.pause) } catch { return }
            _ = try? await app.store?.refreshDay(day.date)
        }
    }
}

/// "Progress": the average of the period.
///
///     VitaminsAverage(stats: stats, days: period.rawValue)
struct VitaminsAverage: View {
    let stats: PeriodStats
    let days: Int
    @Environment(AppModel.self) private var app
    @State private var catalogue: NutrientCatalogue?

    var body: some View {
        if stats.nutrients != nil, stats.norms != nil, stats.loggedDays > 0 {
            VStack(alignment: .leading, spacing: 0) {
                if let catalogue, let table = NutrientTable(catalogue, stats: stats), !table.main.isEmpty {
                    CombButton(title: String(localized: "Vitamins on average"), table: table) { app.router.sheet = .nutrients(.days(days)) }
                        .card()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .loadsCatalogue($catalogue)
        }
    }
}

/// "5 of 27 reach the norm", the comb, and what is furthest from the norm.
private struct CombButton: View {
    let title: String
    let table: NutrientTable
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: Space.s2) {
                HStack(spacing: Space.s3) {
                    SectionPicture(picture: .vitamins)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: title).font(Typo.rowTitle.weight(.semibold)).foregroundStyle(Theme.ink)
                        Text(verbatim: NutrientText.reached(table)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(Typo.caption)
                        .foregroundStyle(Theme.ink3)
                        .accessibilityHidden(true)
                }
                CombView(table: table, height: 40)
                if let lowest = NutrientText.lowest(table) {
                    Text(verbatim: lowest).font(Typo.micro).foregroundStyle(Theme.ink2)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("vitamins")
    }
}

extension View {
    fileprivate func loadsCatalogue(_ catalogue: Binding<NutrientCatalogue?>) -> some View { modifier(CatalogueLoader(catalogue: catalogue)) }
}

/// The names of the nutrients: from the phone, or from the server the first time and once a day. Asked again when the network is back.
private struct CatalogueLoader: ViewModifier {
    @Binding var catalogue: NutrientCatalogue?
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.task(id: app.isOnline) {
            guard catalogue == nil, let store = app.store, let names = try? await store.nutrientCatalogue() else { return }
            catalogue = names
        }
    }
}

#Preview("Vitamins of the day") { DiaryScreen().demo() }
#Preview("Vitamins on average") { ProgressScreen().demo() }
