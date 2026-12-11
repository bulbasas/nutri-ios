import NutriKit
import SwiftUI

/// The card of the weight on "Progress": where it began, the trend and the target, how far it is, the chart, "Log weight".
struct WeightSection: View {
    let model: ProgressModel
    @Binding var period: WeightPeriod
    /// Opens the form: nil for today.
    let weigh: (DiaryDate?) -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.dynamicTypeSize) private var typeSize

    private var trend: WeightTrend? { model.trend(period, today: app.today) }
    private var saved: Date? { model.weightsSavedAt[period].flatMap { model.weightsFailure != nil || app.isWaitingForNetwork || !app.isOnline ? $0 : nil } }
    private var report: ProgressReport.Weight? { model.report?.weight }
    /// The newest one: of the chart, which knows what waits on the phone, else of the report.
    private var current: Double? { trend?.latest?.trend ?? report?.current ?? model.lastWeight(today: app.today) }
    private var weeklyChange: Double? {
        // With weighings on the way the server's number is old.
        model.pendingWeights.isEmpty ? report?.weeklyChangeKg ?? trend?.weeklyChange : trend?.weeklyChange ?? report?.weeklyChangeKg
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            SectionHeader(String(localized: "Weight"), picture: .weight) {
                if let weeklyChange {
                    Text("\(WeightTrend.signed(weeklyChange)) kg a week")
                        .font(Typo.caption)
                        .foregroundStyle(Theme.ink2)
                        .multilineTextAlignment(.trailing)
                }
            }
            if let current {
                WeightStrip(start: report?.first?.kg, trend: current, goal: report?.goalKg)
                way(from: current)
                periods
                chart
                if let saved { SavedChartNote(date: saved) }
            } else {
                Text("Log your weight to see the trend.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
            fromHealth
            actions
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// How far it is to the target; without one, the way to set it.
    @ViewBuilder
    private func way(from kg: Double) -> some View {
        if let goal = report?.goalKg {
            Group {
                // Less than a glass of water.
                if abs(kg - goal) < 0.3 { Text("The weight is at the target") } else { Text("\(NumberText.app(abs(kg - goal), digits: 1)) kg to the target") }
            }
            .font(Typo.rowSub)
            .foregroundStyle(Theme.ink2)
        } else {
            Button("Set a target weight") { app.openProfile(.person) }.buttonStyle(.capsule(.field))
        }
    }

    @ViewBuilder
    private var chart: some View {
        if let trend {
            if trend.points.count > 1 {
                WeightChart(trend: trend)
            } else {
                Text("There are no two weighings in this period yet.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
                    .padding(.vertical, Space.s3)
            }
        } else if let failure = model.weightsFailure {
            NoteBox(failure, actionTitle: "Retry") { Task { await model.refreshWeights(app, period) } }
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 170)
        }
    }

    @ViewBuilder
    private var periods: some View {
        let picker = Picker("Period", selection: $period) {
            ForEach(WeightPeriod.allCases) { Text(verbatim: $0.title).tag($0) }
        }
        // Four words do not fit into one row with the largest text.
        if typeSize.isAccessibilitySize { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
    }

    /// The person lets nutri read the weight but has not asked to send it: shown here, logged only with a tap.
    @ViewBuilder
    private var fromHealth: some View {
        if let found = model.healthWeight {
            let date = DiaryDate(found.moment, in: app.clock.timeZone)
            if date <= app.today, report?.latest.map({ $0.date < date }) ?? true, model.pendingWeights[date] == nil {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Apple Health: \(NumberText.app(found.kg, digits: 1)) kg, \(ProgressDate.day(date))")
                        .font(Typo.rowSub)
                        .foregroundStyle(Theme.ink)
                    // Past `app.logWeight`: that one would write the weight back to Health.
                    Button("Add to the diary") { Task { await app.change(.saved) { try await $0.logWeight(found.kg, on: date) } } }
                        .buttonStyle(.capsule(.field))
                }
            }
        }
    }

    private var actions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s4) { buttons }
            VStack(alignment: .leading, spacing: Space.s1) { buttons }
        }
    }
    @ViewBuilder
    private var buttons: some View {
        Button("Log weight") { weigh(nil) }
            .buttonStyle(.capsule)
        if current != nil {
            NavigationLink { WeighingsScreen(model: model, weigh: weigh) } label: {
                Text("All weighings").font(Typo.rowSub.weight(.semibold)).foregroundStyle(Theme.ink).frame(minHeight: Space.tap)
            }
            .buttonStyle(.plain)
        }
    }
}

/// The first weight, the smoothed one of today, the target: three columns, with accessibility text sizes three rows.
private struct WeightStrip: View {
    let start: Double?
    let trend: Double
    let goal: Double?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.s2) { cells { EmptyView() } }
        } else {
            HStack(alignment: .top, spacing: Space.s3) { cells { Theme.line.frame(width: Rule.hair) } }
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    @ViewBuilder
    private func cells<Line: View>(@ViewBuilder _ line: () -> Line) -> some View {
        cell(String(localized: "Start"), start)
        line()
        cell(String(localized: "Trend"), trend)
        line()
        cell(String(localized: "Target"), goal)
    }
    private func cell(_ title: String, _ kg: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(Typo.caption).foregroundStyle(Theme.ink2).lineLimit(1).minimumScaleFactor(0.7)
            HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                MarkedText(NumberText.app.marked(kg, digits: 1), .m)
                if kg != nil { Text("kg").font(Typo.micro).foregroundStyle(Theme.ink2) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: kg.map { String(localized: "\(NumberText.app($0, digits: 1)) kilograms") } ?? String(localized: "not set")))
    }
}

/// Every weighing, the newest first: to correct one or to delete it.
struct WeighingsScreen: View {
    let model: ProgressModel
    let weigh: (DiaryDate?) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        Group {
            if let trend = model.trend(.all, today: app.today) {
                if trend.points.isEmpty {
                    EmptyState("No weighings yet", systemImage: "scalemass", actionTitle: "Log weight") { weigh(nil) }
                } else {
                    list(trend.points.reversed())
                }
            } else if let failure = model.weightsFailure {
                LoadFailure(reason: failure) { Task { await model.refreshWeights(app, .all) } }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.bg)
        .navigationTitle("Weighings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button("Log weight", systemImage: "plus") { weigh(nil) } }
        }
        .task(id: app.pendingCount) {
            await model.readWeights(app, .all)
            if app.pendingCount == 0 { await model.refreshWeights(app, .all) }
            await model.readPhone(app)
        }
    }

    private func list(_ points: [WeightTrend.Point]) -> some View {
        List(points) { point in
            Button { weigh(point.date) } label: { WeighingRow(point: point).hairline(point.id != points.first?.id) }
                .buttonStyle(.row)
                .swipeActions {
                    Button("Delete", role: .destructive) { Task { await app.deleteWeight(on: point.date) } }
                }
                .journalRow()
        }
        .listStyle(.plain)
    }
}

private struct WeighingRow: View {
    let point: WeightTrend.Point

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                day
                Spacer(minLength: Space.s3)
                number
            }
            VStack(alignment: .leading, spacing: Space.s1) {
                day
                number
            }
        }
        .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    private var day: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: ProgressDate.withYear(point.date)).font(Typo.rowTitle).foregroundStyle(Theme.ink)
            if point.isWaiting {
                Label("Waiting for the network", systemImage: "clock").font(Typo.micro).foregroundStyle(Theme.ink2)
            }
        }
    }
    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            MarkedText(NumberText.app.marked(point.kg, digits: 2), .m)
            Text("kg").font(Typo.micro).foregroundStyle(Theme.ink2)
        }
    }
}

#Preview("Weighings") { WeighingsPreview().demo() }

private struct WeighingsPreview: View {
    @State private var model = ProgressModel()
    var body: some View { NavigationStack { WeighingsScreen(model: model) { _ in } } }
}
