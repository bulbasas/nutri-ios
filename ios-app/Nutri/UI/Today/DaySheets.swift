import NutriKit
import SwiftUI

extension Binding where Value == DiaryDate {
    /// For `DatePicker`. Noon: whatever time zone the picker counts in, the day stays the same.
    func noon(in timeZone: TimeZone) -> Binding<Date> {
        Binding<Date>(get: { wrappedValue.moment(hour: 12, in: timeZone) }, set: { wrappedValue = DiaryDate($0, in: timeZone) })
    }
}

/// A month to choose a day from, with "Today" and "Yesterday". A choice closes the sheet.
struct DayPicker: View {
    let title: LocalizedStringKey
    let date: DiaryDate
    let choose: (DiaryDate) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    /// Tomorrow's food can be written down today: the same edge as the arrows of the diary.
    static func latest(_ app: AppModel) -> Date { app.latestDate.moment(hour: 23, in: app.clock.timeZone) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.s3) {
                    HStack(spacing: Space.s3) {
                        quick("Today", app.today)
                        quick("Yesterday", app.today.adding(days: -1))
                        Spacer(minLength: 0)
                    }
                    DatePicker("Date", selection: selection.noon(in: app.clock.timeZone), in: ...Self.latest(app), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .tint(Theme.ink)
                }
                .padding(.horizontal, Space.s5)
            }
            .background(Theme.surface)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    private var selection: Binding<DiaryDate> { Binding(get: { date }, set: { pick($0) }) }
    private func quick(_ title: LocalizedStringKey, _ day: DiaryDate) -> some View {
        Button(title) { pick(day) }.buttonStyle(.capsule(day == date ? .outline : .field))
    }
    private func pick(_ day: DiaryDate) {
        dismiss()
        if day != date { choose(day) }
    }
}

/// The calendar button of the diary.
struct CalendarSheet: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        DayPicker(title: "Choose a day", date: app.date) { date in Task { await app.show(date) } }
    }
}

/// Behind the large number: the meals, every nutrient the diary knows, and the entries that do not know theirs.
struct DayDetailsSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroll in
                ScrollView {
                    if let day = app.day?.counted {
                        VStack(alignment: .leading, spacing: Space.s6) {
                            meals(day)
                            nutrients(day)
                            gaps(day)
                            #if DEBUG
                            // The picture for the store shows the cake with dashes: the bottom of the screen is cut off under the caption.
                            if DemoLaunch.isOn, DemoLaunch.screen == .dayDetails { Color.clear.frame(height: 80).id("demo-end") }
                            #endif
                        }
                        .padding(Space.s5)
                    }
                }
                #if DEBUG
                .task { await DemoLaunch.scroll(scroll, to: "demo-end", anchor: .bottom, on: .dayDetails) }
                #endif
            }
            .background(Theme.surface)
            .navigationTitle(Text(verbatim: DayText.title(app.date, today: app.today)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.large])
    }

    private func meals(_ day: DiaryDay) -> some View {
        VStack(spacing: 0) {
            SectionHeader(String(localized: "Eaten")) {
                KcalSum(NumberText.app.marked(day.totals.kcal, .sum(isIncomplete: day.isIncomplete(.kcal))))
            }
            ForEach(Meal.allCases, id: \.self) { meal in
                // Nothing logged is a real zero.
                DetailRow(title: meal.title, number: Journal.sum(day.entries(of: meal)) ?? NumberText.app.marked(0), unit: Wording.kcal, spoken: Wording.spokenKcal)
                    .hairline(meal != .breakfast)
            }
        }
    }

    private func nutrients(_ day: DiaryDay) -> some View {
        VStack(spacing: 0) {
            SectionHeader(String(localized: "Nutrients"))
            ForEach(Nutrient.allCases.filter { $0 != .kcal }, id: \.self) { n in
                DetailRow(title: n.title, number: NumberText.app.marked(day.totals[n], .sum(isIncomplete: day.isIncomplete(n)), digits: 1), unit: Wording.gram,
                          goal: day.goals?[n], spoken: Wording.spokenGrams)
                    .hairline(n != .protein)
            }
        }
    }

    /// Entries without calories or macros: from here they can be opened and completed.
    @ViewBuilder
    private func gaps(_ day: DiaryDay) -> some View {
        let gaps = day.entries.filter { entry in Nutrient.main.contains { entry.nutrients[$0] == nil } }
        if !gaps.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(String(localized: "Not everything is known"))
                Text("The totals count only what is known, so the real amounts are higher.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
                    .padding(.bottom, Space.s2)
                ForEach(gaps) { entry in
                    Button { app.router.sheet = .entry(entry) } label: { EntryRow(RowContent(entry)).hairline() }
                        .buttonStyle(.row)
                }
            }
        }
    }
}

private struct DetailRow: View {
    let title: String
    let number: MarkedNumber
    let unit: String
    var goal: Double?
    let spoken: (Double) -> String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            Text(verbatim: title).font(Typo.rowTitle).foregroundStyle(Theme.ink)
            Spacer(minLength: Space.s3)
            MarkedText(number, .s)
            Text(verbatim: goal.map { "/ " + NumberText.app($0) + "\u{A0}" + unit } ?? unit)
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
        }
        .frame(minHeight: Space.tap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: words))
    }

    private var words: String {
        let amount = Wording.spoken(number, spoken)
        guard let goal else { return String(localized: "\(title): \(amount)") }
        return String(localized: "\(title): \(amount) of \(NumberText.app(goal))")
    }
}

/// Everything the server has refused, also of other days, weights and products: each with the reason, "Retry" and "Delete".
struct RejectedSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(app.rejected) { refusal in
                        RejectedRow(refusal: refusal, today: app.today)
                            .hairline(refusal.id != app.rejected.first?.id)
                    }
                }
                .padding(Space.s5)
            }
            .background(Theme.surface)
            .navigationTitle("Not saved")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .onChange(of: app.rejected.isEmpty) { _, isEmpty in if isEmpty { dismiss() } }
    }
}

private struct RejectedRow: View {
    let refusal: RejectedOperation
    let today: DiaryDate
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            Text(verbatim: RejectedText.title(refusal)).font(Typo.rowTitle).foregroundStyle(Theme.ink)
            if let place = RejectedText.place(refusal, today: today) { Text(verbatim: place).font(Typo.rowSub).foregroundStyle(Theme.ink2) }
            Text(verbatim: ErrorText.text(refusal.error)).font(Typo.rowSub).foregroundStyle(Theme.over)
            HStack(spacing: Space.s3) {
                Button("Retry") { Task { await app.retryRejected(refusal.id) } }.buttonStyle(.capsule)
                Button("Delete", role: .destructive) { Task { await app.discardRejected(refusal.id) } }.buttonStyle(.capsule(.warning))
            }
            .padding(.top, Space.s1)
        }
        .padding(.vertical, Space.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum RejectedText {
    /// "Borscht with sour cream", "Weight 64.2 kg", the name of a product.
    static func title(_ refusal: RejectedOperation) -> String {
        if let entry = refusal.entry { return entry.name }
        switch refusal.operation.operation {
        case .createFood(_, let food): return food.name
        case .logWeight(_, let kg): return String(localized: "Weight: \(NumberText.app(kg, digits: 1)) kg")
        case .deleteWeight: return String(localized: "Deleting a weight")
        case .addEntry, .updateEntry, .deleteEntry, .restoreEntry: return ""
        }
    }
    /// "Yesterday · Lunch"
    static func place(_ refusal: RejectedOperation, today: DiaryDate) -> String? {
        if let entry = refusal.entry { return DayText.title(entry.date, today: today) + " · " + entry.meal.title }
        switch refusal.operation.operation {
        case .logWeight(let date, _), .deleteWeight(let date): return DayText.title(date, today: today)
        default: return nil
        }
    }
}

#Preview("Day in detail") { DayDetailsSheet().demo() }
#Preview("Calendar") { CalendarSheet().demo() }
