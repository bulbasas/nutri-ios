import NutriKit
import SwiftUI

/// "Progress" in cards, as on the site 0.8.0 (Progress.tsx): the days on target, one nutrient by day, the averages, the weight, the body,
/// the workouts of the week.
///
/// Facts without reproach. Days that are not known in full say so and are not counted in an average; days without entries are gaps.
struct ProgressScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model = ProgressModel()
    @State private var period = ProgressPeriod.week
    /// What the chart by day shows.
    @State private var nutrient = Nutrient.kcal
    @State private var weightPeriod = WeightPeriod.quarter
    @State private var chosen: DiaryDate?
    @State private var weighing: WeighingTarget?

    /// What makes the screen load again. With changes on the way to the server its answer would be old: it is asked when they have arrived.
    private struct Occasion: Hashable {
        var period: ProgressPeriod
        var weightPeriod: WeightPeriod
        var today: DiaryDate
        var isOnline: Bool
        var isWaiting: Bool
        var pendingCount: Int
    }
    private var occasion: Occasion {
        Occasion(period: period, weightPeriod: weightPeriod, today: app.today, isOnline: app.isOnline, isWaiting: app.pendingCount > 0, pendingCount: app.pendingCount)
    }

    var body: some View {
        NavigationStack {
            content
                .background(Theme.bg)
                .navigationTitle("Progress")
        }
        .task(id: occasion) {
            // With everything sent the phone is read after the answer, or a weight would blink away in between.
            if app.pendingCount > 0 || !model.isOpened { await model.readPhone(app) }
            await model.readCharts(app, period, weightPeriod)
            if app.pendingCount == 0 || model.stats[period] == nil || model.weights[weightPeriod] == nil { await model.refresh(app, period, weightPeriod) }
        }
        .task(id: app.settings.health) { await model.followHealth(app) }
        .onChange(of: period) { chosen = nil }
        // "Weigh in" from a reminder, Siri or a link.
        .onChange(of: app.router.isWeighing, initial: true) { _, isWeighing in
            guard isWeighing else { return }
            app.router.isWeighing = false
            weighing = WeighingTarget(date: app.today)
        }
        .sheet(item: $weighing) { WeighingSheet(target: $0, model: model).sheetNotices() }
    }

    @ViewBuilder
    private var periods: some View {
        let picker = Picker("Period", selection: $period) {
            ForEach(ProgressPeriod.allCases) { Text(verbatim: $0.title).tag($0) }
        }
        // Three words do not fit into one row with the largest text.
        if typeSize.isAccessibilitySize { picker.pickerStyle(.menu).tint(Theme.ink) } else { picker.pickerStyle(.segmented) }
    }

    @ViewBuilder
    private var content: some View {
        if !model.isOpened {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.hasNothing, let failure = model.reportFailure {
            LoadFailure(reason: failure) { Task { await model.refresh(app, period, weightPeriod) } }
        } else {
            sections
        }
    }

    private var sections: some View {
        ScrollViewReader { proxy in
            ScrollView {
                cards.task { await scrollForDemo(proxy) }
            }
            .refreshable { await model.refresh(app, period, weightPeriod) }
        }
    }
    /// The picture "progress-body" shows the body and the workouts, under the weight.
    private func scrollForDemo(_ proxy: ScrollViewProxy) async {
        #if DEBUG
        guard DemoLaunch.isOn, DemoLaunch.screen == .progressBody else { return }
        try? await Task.sleep(for: .milliseconds(500))
        proxy.scrollTo(BodySection.anchor, anchor: .top)
        #endif
    }

    private var cards: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            if let failure = model.reportFailure {
                NoteBox(String(localized: "Saved data is shown. \(failure)"), actionTitle: "Retry") { Task { await model.refresh(app, period, weightPeriod) } }
            }
            if hasDiary { days } else { beginning }
            if let stats = model.stats[period] { VitaminsAverage(stats: stats, days: period.rawValue) }
            WeightSection(model: model, period: $weightPeriod) { weighing = WeighingTarget(date: $0 ?? app.today) }
            BodySection(rows: model.bodyRows, bodyFat: model.bodyFatSeries).id(BodySection.anchor)
            ActivitySection(week: model.report?.exercise)
            if let totals = model.report?.totals, let since = totals.firstDate {
                Text(verbatim: String(localized: "Diary kept since \(ProgressDate.withYear(since))") + " · " + String(localized: "\(totals.entries) entries"))
                    .font(Typo.micro)
                    .foregroundStyle(Theme.ink2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Space.s5)
        .padding(.top, Space.s2)
        .padding(.bottom, Space.s8)
    }

    /// A new account has no days to draw yet.
    private var hasDiary: Bool { (model.report?.totals?.entries ?? 1) > 0 || model.todayDiary?.entries.isEmpty == false }

    private var beginning: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text("Log your food for a few days, and the days on target will appear here.").font(Typo.rowTitle).foregroundStyle(Theme.ink)
            Button("Log food") { app.openAdd(date: app.today) }.buttonStyle(.capsule(.action))
        }
        .card()
    }

    @ViewBuilder
    private var days: some View {
        periods
        if let calories = model.chart(.kcal, period, today: app.today), let shown = model.chart(nutrient, period, today: app.today) {
            DaysSection(model: model, calories: calories, shown: shown, period: period, nutrient: $nutrient, chosen: $chosen)
        } else if let failure = model.statsFailure {
            NoteBox(failure, actionTitle: "Retry") { Task { await model.refreshStats(app, period) } }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 240)
        }
    }
}

// MARK: - The days

/// The cards of a period: the days on target, one nutrient by day, the averages.
private struct DaysSection: View {
    let model: ProgressModel
    let calories: DayChart
    /// The nutrient of the chart.
    let shown: DayChart
    let period: ProgressPeriod
    @Binding var nutrient: Nutrient
    @Binding var chosen: DiaryDate?
    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Counted with the calories, for every chart.
    private var target: TargetDays { calories.target }
    private var saved: Date? { model.statsSavedAt[period].flatMap { model.statsFailure != nil || app.isWaitingForNetwork || !app.isOnline ? $0 : nil } }
    private var macros: [DayChart] { Nutrient.macros.compactMap { model.chart($0, period, today: app.today) } }

    var body: some View {
        if calories.hasEntries {
            TargetDaysView(calories: calories, period: period, setTarget: { app.openProfile(.targets) }, open: { app.openDiary($0) }).card()
            byDay.card()
            // Without a full day the head has said so already.
            if !target.full.isEmpty { averages.card() }
        } else {
            VStack(alignment: .leading, spacing: Space.s2) {
                Text("Nothing is logged in this period.").font(Typo.rowTitle).foregroundStyle(Theme.ink2)
                if let saved { SavedChartNote(date: saved, hasUnloadedDays: calories.hasUnloaded) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    // MARK: By day

    private var byDay: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            SectionHeader(String(localized: "By day"))
            nutrients
            DayBars(chart: shown, period: period, height: 168, chosen: $chosen) { app.openDiary($0) }
            if !period.hasWideBars { choice }
            if let saved { SavedChartNote(date: saved, hasUnloadedDays: calories.hasUnloaded) }
            if shown.hasUnknown {
                Text("Hatched: some entries of the day do not know the value, so there is at least this much.")
                    .font(Typo.micro)
                    .foregroundStyle(Theme.ink2)
            }
        }
    }
    @ViewBuilder
    private var nutrients: some View {
        let picker = Picker("By day", selection: $nutrient) {
            ForEach(Nutrient.main, id: \.self) { Text(verbatim: name($0)).tag($0) }
        }
        // Four words do not fit into one row with the largest text.
        if typeSize.isAccessibilitySize { picker.pickerStyle(.menu).tint(Theme.ink) } else { picker.pickerStyle(.segmented) }
    }
    /// Short where a quarter of the row is too narrow for the word.
    private func name(_ nutrient: Nutrient) -> String { typeSize.isAccessibilitySize ? nutrient.title : nutrient.shortTitle }

    /// Under the chart of a month and longer, where a bar is too narrow for its number.
    @ViewBuilder
    private var choice: some View {
        if let chosen, let day = shown.days.first(where: { $0.date == chosen }) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s3) {
                    numbers(day)
                    Spacer(minLength: 0)
                    openButton(chosen)
                }
                VStack(alignment: .leading, spacing: Space.s1) {
                    numbers(day)
                    openButton(chosen)
                }
            }
            .frame(minHeight: Space.row)
        } else {
            Text("Tap a day to see its numbers.")
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
                .frame(minHeight: Space.row, alignment: .leading)
                .accessibilityHidden(true)
        }
    }
    private func numbers(_ day: DayValue) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: ProgressDate.full(day.date)).font(Typo.caption).foregroundStyle(Theme.ink2)
            HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                MarkedText(day.number, .s)
                Text(verbatim: shown.nutrient == .kcal ? Wording.kcal : Wording.gram).font(Typo.micro.weight(.semibold)).foregroundStyle(Theme.ink2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: ProgressDate.full(day.date)))
        .accessibilityValue(Text(verbatim: shown.spoken(day)))
    }
    private func openButton(_ date: DiaryDate) -> some View {
        Button("Open the day") { app.openDiary(date) }.buttonStyle(.capsule(.field))
    }

    // MARK: The averages

    private var averages: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            SectionHeader(String(localized: "Average per day")) { KcalSum(NumberText.app.marked(calories.average)) }
            MacroBars(values: macros.map { MacroValue($0.nutrient, $0.average, goal: $0.goal) }, note: .percent)
            if calories.goal != nil, macros.allSatisfy({ $0.goal == nil }) {
                Button("Set macro targets") { app.openProfile(.targets) }.buttonStyle(.capsule(.field))
            }
            Text("Full days counted: \(target.full.count). Today and days with unknown values are not counted.").font(Typo.micro).foregroundStyle(Theme.ink2)
        }
    }
}

/// Under a chart the server could not be asked about: how old it is, and that its last days are missing rather than empty.
struct SavedChartNote: View {
    let date: Date
    var hasUnloadedDays = false
    @Environment(AppModel.self) private var app

    var body: some View {
        let moment = ProfileDate.moment(date, in: app.clock.timeZone)
        Text(verbatim: String(localized: "Saved on this iPhone: \(moment).") + (hasUnloadedDays ? " " + String(localized: "The days after it are not loaded.") : ""))
            .font(Typo.micro)
            .foregroundStyle(Theme.ink2)
    }
}

#Preview("Progress") { ProgressScreen().demo() }
#Preview("Progress: offline") { ProgressScreen().demo(.offline) }
#Preview("Progress: accessibility size") { ProgressScreen().demo().dynamicTypeSize(.accessibility2) }
