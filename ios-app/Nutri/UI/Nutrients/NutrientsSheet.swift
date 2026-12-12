import NutriKit
import Observation
import SwiftUI

/// All vitamins, minerals and the rest of the composition: of the day that is open in the diary, or the average of 7 or 30 days.
/// The same rules as on the site (Nutrients.tsx); they are in `NutrientTable`.
///
///     app.router.sheet = .nutrients(.day)
struct NutrientsSheet: View {
    private let opened: NutrientRange
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var range: NutrientRange
    @State private var model = NutrientListModel()
    @State private var filter = NutrientFilter.all
    @State private var page: ServicePage?

    init(_ range: NutrientRange) {
        opened = range
        _range = State(initialValue: range)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s6) {
                    periods
                    content
                }
                .padding(Space.s5)
            }
            .background(Theme.surface)
            .navigationTitle("Nutrients")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.large])
        .servicePage($page)
        .task(id: range) { await model.load(app, range) }
    }

    /// A day logged meanwhile changes under the open list.
    private var day: DiaryDay? { range == .day ? app.day?.day : nil }
    private var table: NutrientTable? {
        guard let catalogue = model.catalogue else { return nil }
        return switch range {
        case .day: day.flatMap { NutrientTable(catalogue, day: $0) }
        case .days(let count): model.stats[count].flatMap { NutrientTable(catalogue, stats: $0) }
        }
    }
    private var hasNoEntries: Bool {
        switch range {
        case .day: day?.entries.isEmpty == true
        case .days(let count): model.stats[count].map { $0.loggedDays == 0 } ?? false
        }
    }

    @ViewBuilder
    private var content: some View {
        if let table {
            if let failure = model.failure {
                NoteBox(String(localized: "Saved data is shown. \(failure)"), actionTitle: "Retry") { retry() }
            }
            head(table)
            if range == .day, let day { GapsLink(day: day, isPushed: true) }
            list(table)
        } else if !model.isReady(range) {
            ProgressView().frame(maxWidth: .infinity, minHeight: 240)
        } else if let failure = model.failure {
            LoadFailure(reason: failure) { retry() }
        } else if hasNoEntries {
            Text("Nothing is logged in this period.").font(Typo.rowSub).foregroundStyle(Theme.ink2)
        } else {
            Text("The server does not send vitamins and minerals yet.").font(Typo.rowSub).foregroundStyle(Theme.ink2)
        }
    }
    private func retry() { Task { await model.load(app, range) } }

    // MARK: The head

    /// "Progress" can show 90 days: then this list can too.
    private var ranges: [NutrientRange] {
        let usual: [NutrientRange] = [.day, .days(7), .days(30)]
        return usual.contains(opened) ? usual : usual + [opened]
    }
    @ViewBuilder
    private var periods: some View {
        let picker = Picker("Period", selection: $range) {
            ForEach(ranges, id: \.self) { Text(verbatim: title($0)).tag($0) }
        }
        if typeSize.isAccessibilitySize { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }
    private func title(_ range: NutrientRange) -> String {
        switch range {
        case .day: app.isToday ? String(localized: "Today") : ProgressDate.dayShort(app.date)
        case .days(7): String(localized: "7 days")
        case .days(30): String(localized: "30 days")
        case .days(90): String(localized: "90 days")
        case .days(let count): String(localized: "\(count) days")
        }
    }
    /// "10 Dec · eaten ≥ 1 750 kcal", "Average of 7 days"
    private var subtitle: String {
        switch range {
        case .day:
            guard let day else { return "" }
            let eaten = NumberText.app.total(day.totals.kcal, isIncomplete: day.isIncomplete(.kcal)) + "\u{A0}" + Wording.kcal
            return ProgressDate.dayShort(day.date) + " · " + String(localized: "eaten") + " " + eaten
        case .days(let count): return String(localized: "Average of \(count) days")
        }
    }

    private func head(_ table: NutrientTable) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: subtitle).font(Typo.rowSub).foregroundStyle(Theme.ink2)
            lead(table)
            CombView(table: table)
            if typeSize.isAccessibilitySize {
                part("Vitamins", NutrientText.reached(table, .vitamins))
                part("Minerals", NutrientText.reached(table, .minerals))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                    part("Vitamins", NutrientText.reached(table, .vitamins))
                    Spacer(minLength: 0)
                    part("Minerals", NutrientText.reached(table, .minerals))
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("nutrients-head")
    }
    @ViewBuilder
    private func lead(_ table: NutrientTable) -> some View {
        let number = Text("\(table.reachedCount) of \(table.main.count)").numberStyle(.l).foregroundStyle(Theme.ink)
        let words = Text("vitamins and minerals reach the norm").font(Typo.rowSub).foregroundStyle(Theme.ink)
        if typeSize.isAccessibilitySize {
            number
            words
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                number.fixedSize()
                words
            }
        }
    }
    private func part(_ title: LocalizedStringKey, _ count: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            Text(title).foregroundStyle(Theme.ink2)
            Text(verbatim: count).foregroundStyle(Theme.ink)
        }
        .font(Typo.caption)
    }

    // MARK: The list

    @ViewBuilder
    private func list(_ table: NutrientTable) -> some View {
        let entries = day?.entries ?? []
        let others = table.others, origins = NutrientOrigin.parts(of: entries)
        if !others.isEmpty {
            VStack(spacing: 0) { ForEach(others) { NutrientGroupFold(group: $0, entries: entries) } }
        }
        if !origins.isEmpty { NutrientOriginsView(parts: origins) }
        filters(table)
        section(String(localized: "Vitamins"), .vitamins, table, entries)
        section(String(localized: "Minerals"), .minerals, table, entries)
        footer(table)
    }

    @ViewBuilder
    private func filters(_ table: NutrientTable) -> some View {
        let picker = Picker("Vitamins and minerals", selection: $filter) {
            ForEach(NutrientFilter.allCases, id: \.self) { Text(verbatim: $0.title + " " + String($0.rows(table).count)).tag($0) }
        }
        if typeSize.isAccessibilitySize { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }

    @ViewBuilder
    private func section(_ title: String, _ group: NutrientCatalogue.Group, _ table: NutrientTable, _ entries: [DiaryEntry]) -> some View {
        // What has no norm stands after the rest, and only in the whole list.
        let rows = filter.rows(table).filter { $0.item.group == group } + (filter == .all ? table.rest(group) : [])
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title) {
                    Text(verbatim: NutrientText.reached(table, group)).font(Typo.caption).foregroundStyle(Theme.ink2)
                }
                ForEach(rows) { NutrientRowView(row: $0, entries: entries) }
            }
        }
    }

    private func footer(_ table: NutrientTable) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("The sign ≥ and hatching: some of the food does not know the value, so there is at least this much. A dash: none of it knows.")
            Text("The norms are reference values for healthy adults, not a prescription.")
            if table.hasAssumedNorms { Text("The profile has no sex or year of birth, so the more cautious norm is used.") }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s3) { buttons(table) }
                VStack(alignment: .leading, spacing: 0) { buttons(table) }
            }
        }
        .font(Typo.micro)
        .foregroundStyle(Theme.ink2)
    }
    @ViewBuilder
    private func buttons(_ table: NutrientTable) -> some View {
        if table.hasAssumedNorms { Button("Fill in the profile") { app.openProfile(.person) }.buttonStyle(.capsule(.field)) }
        Button("Data sources") { page = .sources }.buttonStyle(.capsule(.field))
    }
}

/// Which of the vitamins and minerals are shown.
enum NutrientFilter: Hashable, CaseIterable {
    case all, below, unknown

    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .below: String(localized: "Below the norm")
        case .unknown: String(localized: "Too little data")
        }
    }
    func rows(_ table: NutrientTable) -> [NutrientRow] {
        switch self {
        case .all: table.main
        case .below: table.below
        case .unknown: table.unknown
        }
    }
}

/// What the list has loaded. The day itself is the one of the diary: it changes with every entry.
@MainActor @Observable
final class NutrientListModel {
    private(set) var catalogue: NutrientCatalogue?
    private(set) var stats: [Int: PeriodStats] = [:]
    private(set) var failure: String?
    private var ready: Set<NutrientRange> = []

    /// Asked once: what is not there now is not coming by itself.
    func isReady(_ range: NutrientRange) -> Bool { ready.contains(range) }

    /// What the phone has is shown at once, then the server is asked.
    func load(_ app: AppModel, _ range: NutrientRange) async {
        guard let store = app.store else { return }
        failure = nil
        ready.remove(range)
        do {
            if catalogue == nil { catalogue = try await store.nutrientCatalogue() }
            switch range {
            case .day:
                // Kept on the phone from before the server had vitamins.
                if let day = app.day?.day, day.nutrients == nil {
                    await app.refresh()
                    if app.day?.day.nutrients == nil { failure = app.dayFailure }
                }
            case .days(let count):
                if stats[count] == nil { stats[count] = await store.stats(days: count)?.value }
                stats[count] = try await store.refreshStats(days: count)
            }
        } catch {
            // Another period has been chosen meanwhile: it says itself how it goes.
            if Task.isCancelled { return }
            // A server without vitamins does not know the address of their names.
            if (error as? APIError)?.code != .notFound { failure = ErrorText.optional(error) }
        }
        if !Task.isCancelled { ready.insert(range) }
    }
}

#Preview("Nutrients") { NutrientsSheet(.day).demo() }
#Preview("Nutrients: average") { NutrientsSheet(.days(7)).demo() }
#Preview("Nutrients: accessibility size") { NutrientsSheet(.day).demo().dynamicTypeSize(.accessibility2) }
