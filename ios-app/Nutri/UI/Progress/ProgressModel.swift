import Foundation
import NutriKit
import Observation

/// What "Progress" has loaded. Every part comes and fails by itself: without the charts the weight still shows.
///
/// Everything is kept on the phone by `DiaryStore`: the last answer is shown at once and stays when the server cannot be asked.
@MainActor @Observable
final class ProgressModel {
    private(set) var report: ProgressReport?
    private(set) var reportFailure: String?
    private(set) var stats: [ProgressPeriod: PeriodStats] = [:]
    /// When the days of a period were loaded; nil after an answer of the server in this session.
    private(set) var statsSavedAt: [ProgressPeriod: Date] = [:]
    private(set) var statsFailure: String?
    private(set) var weights: [WeightPeriod: [SeriesPoint]] = [:]
    private(set) var weightsSavedAt: [WeightPeriod: Date] = [:]
    private(set) var weightsFailure: String?
    /// Weights the server does not have yet.
    private(set) var pendingWeights: [DiaryDate: FieldChange<Double>] = [:]
    /// Today as the phone knows it.
    private(set) var todayDiary: DiaryDay?
    /// The last weighing in Apple Health, when the person lets nutri read it.
    private(set) var healthWeight: HealthWeight?
    /// All measurements of body fat, for its chart. nil: not loaded, or never measured.
    private(set) var bodyFat: [SeriesPoint]?

    /// Something of the first loading has come, or has failed.
    var isOpened: Bool { report != nil || reportFailure != nil }
    var hasNothing: Bool { report == nil && stats.isEmpty && weights.isEmpty }

    /// From the phone, at once.
    func readPhone(_ app: AppModel) async {
        guard let store = app.store else { return }
        pendingWeights = await store.pendingWeights
        let state = await store.day()
        todayDiary = state.loadedAt != nil || !state.day.entries.isEmpty ? state.day : nil
        if report == nil { report = await store.progress()?.value }
    }
    /// The charts as they were the last time. What the server has answered in this session is newer.
    func readCharts(_ app: AppModel, _ period: ProgressPeriod, _ weightPeriod: WeightPeriod) async {
        if stats[period] == nil, let saved = await app.store?.stats(days: period.rawValue), stats[period] == nil {
            stats[period] = saved.value
            statsSavedAt[period] = saved.savedAt
        }
        await readWeights(app, weightPeriod)
        if bodyFat == nil, let saved = await app.store?.series(.bodyFat, .all), bodyFat == nil { bodyFat = saved.value.points }
    }
    func readWeights(_ app: AppModel, _ period: WeightPeriod) async {
        guard weights[period] == nil, let saved = await app.store?.series(.weight, period.series), weights[period] == nil else { return }
        weights[period] = saved.value.points
        weightsSavedAt[period] = saved.savedAt
    }

    func refresh(_ app: AppModel, _ period: ProgressPeriod, _ weightPeriod: WeightPeriod) async {
        async let report: Void = refreshReport(app)
        async let stats: Void = refreshStats(app, period)
        async let weights: Void = refreshWeights(app, weightPeriod)
        _ = await (report, stats, weights)
        await refreshBodyFat(app)
        await readPhone(app)
    }
    /// Asked only when the report has a measurement of body fat, as on the site: without one there is no chart. Not loaded, it is simply not drawn.
    func refreshBodyFat(_ app: AppModel) async {
        guard let store = app.store, hasBodyFat else { return }
        if let series = try? await store.refreshSeries(.bodyFat, .all) { bodyFat = series.points }
    }
    var bodyRows: [BodyRow] { BodyRow.rows(report?.body ?? []) }
    /// nil without a measurement in the report: a chart kept from before would show what is gone.
    var bodyFatSeries: BodySeries? { hasBodyFat ? bodyFat.map(BodySeries.init) : nil }
    private var hasBodyFat: Bool { report?.body.contains { $0.kind == MetricSeries.Kind.bodyFat.rawValue } == true }
    private func refreshReport(_ app: AppModel) async {
        guard let store = app.store else { return }
        do {
            report = try await store.refreshProgress()
            reportFailure = nil
        } catch { reportFailure = ErrorText.optional(error) ?? reportFailure }
    }
    func refreshStats(_ app: AppModel, _ period: ProgressPeriod) async {
        guard let store = app.store else { return }
        do {
            stats[period] = try await store.refreshStats(days: period.rawValue)
            statsSavedAt[period] = nil
            statsFailure = nil
        } catch { statsFailure = ErrorText.optional(error) ?? statsFailure }
    }
    func refreshWeights(_ app: AppModel, _ period: WeightPeriod) async {
        guard let store = app.store else { return }
        do {
            weights[period] = try await store.refreshSeries(.weight, period.series).points
            weightsSavedAt[period] = nil
            weightsFailure = nil
        } catch { weightsFailure = ErrorText.optional(error) ?? weightsFailure }
    }

    func chart(_ nutrient: Nutrient, _ period: ProgressPeriod, today: DiaryDate) -> DayChart? {
        stats[period].map { DayChart(nutrient, $0, period: period, today: today, live: todayDiary) }
    }
    /// nil while the weights are not loaded.
    func trend(_ period: WeightPeriod, today: DiaryDate) -> WeightTrend? {
        weights[period].map { WeightTrend($0, pending: pendingWeights, goal: report?.weight.goalKg, period: period, today: today) }
    }
    /// The last weight that is known, whatever period is on the screen.
    func lastWeight(today: DiaryDate) -> Double? {
        let waiting = pendingWeights.filter { $0.key <= today }.max { $0.key < $1.key }
        if let waiting, case .set(let kg) = waiting.value, waiting.key >= report?.weight.latest?.date ?? waiting.key { return kg }
        return report?.weight.latest?.kg
    }

    /// Listens to the weights of Apple Health while the screen is open. They are only shown: nothing is sent.
    func followHealth(_ app: AppModel) async {
        healthWeight = nil
        guard app.settings.health.readsWeight, !app.settings.health.addsWeightToDiary else { return }
        var known: [UUID: HealthWeight] = [:]
        let start = app.today.adding(days: -30).start(in: app.clock.timeZone)
        do {
            for try await changes in app.platform.health.weights(since: start, after: nil) {
                for weight in changes.added { known[weight.id] = weight }
                for id in changes.deleted { known[id] = nil }
                healthWeight = known.values.max { $0.moment < $1.moment }
            }
        } catch {}
    }
}
