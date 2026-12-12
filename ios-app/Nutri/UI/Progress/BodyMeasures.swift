import Foundation
import NutriKit

// The body and the activity of "Progress", as on the site (Progress.tsx: Body, the activity strip). No SwiftUI here: tested on Linux.

/// The last measurement of each part of the body that has one: body fat, waist, chest, arm, in this order. A part never measured is not there.
struct BodyRow: Identifiable, Hashable, Sendable {
    enum Part: String, CaseIterable, Sendable {
        case fat = "bodyfat_pct", waist = "waist_cm", chest = "chest_cm", arm = "arm_cm"
    }
    let part: Part
    let date: DiaryDate
    let value: Double
    var id: String { part.rawValue }

    static func rows(_ body: [ProgressReport.BodyMeasure]) -> [BodyRow] {
        Part.allCases.compactMap { part in body.first { $0.kind == part.rawValue }.map { BodyRow(part: part, date: $0.date, value: $0.value) } }
    }

    var title: String {
        switch part {
        case .fat: String(localized: "Body fat")
        case .waist: String(localized: "Waist")
        case .chest: String(localized: "Chest")
        case .arm: String(localized: "Arm")
        }
    }
    /// "18.5 %", "78 cm": one decimal at most.
    var amount: String { BodyRow.amount(value, part) }
    static func amount(_ value: Double, _ part: Part) -> String {
        NumberText.app(value, digits: 1) + "\u{A0}" + (part == .fat ? "%" : String(localized: "cm"))
    }
}

/// Body fat over time: the dots are the measurements, the line a running median of seven of them, so one odd reading of a scale does not bend it.
struct BodySeries: Hashable, Sendable {
    struct Point: Identifiable, Hashable, Sendable {
        let date: DiaryDate
        let value: Double
        let line: Double
        var id: DiaryDate { date }
    }
    let points: [Point]

    init(_ series: [SeriesPoint]) {
        let sorted = series.sorted { $0.date < $1.date }
        points = sorted.enumerated().map { i, p in
            // A trend of the server comes first; there is none for body fat now.
            let near = sorted[max(0, i - 3)...min(sorted.count - 1, i + 3)].map(\.value)
            return Point(date: p.date, value: p.value, line: p.trend ?? Self.median(near))
        }
    }

    /// Two measurements make a line; one does not.
    var canDraw: Bool { points.count > 1 }

    /// The values of the chart, with air above and below. The most extreme 2 % of readings on each side (a 3 % or 48 % from a bad scale) do
    /// not stretch it: those dots stay on the edge.
    var range: ClosedRange<Double> {
        let sorted = points.map(\.value).sorted(), cut = sorted.count >= 30 ? sorted.count / 50 : 0
        let values = sorted.dropFirst(cut).dropLast(cut) + points.map(\.line)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        return (low - 0.5).rounded(.down)...(high + 0.5).rounded(.up)
    }
    /// A measurement far off stays on the edge of the chart.
    func inside(_ value: Double) -> Double { min(max(value, range.lowerBound), range.upperBound) }
    func point(near date: DiaryDate) -> Point? { points.min { abs($0.date.days(since: date)) < abs($1.date.days(since: date)) } }

    static func median(_ values: [Double]) -> Double {
        let s = values.sorted()
        guard !s.isEmpty else { return 0 }
        return s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    }
}

/// The workouts of the last 7 days that the server knows: sent by an AI or a connected app.
enum ActivityText {
    /// nil: no workout, the card says so in words.
    static func numbers(_ week: ProgressReport.WeekExercise?) -> (sessions: String, minutes: String, kcal: String)? {
        guard let week, week.sessions > 0 else { return nil }
        return (NumberText.app(Double(week.sessions)), sum(week.minutes, known: week.minutesKnown, of: week.sessions, unit: String(localized: "min")),
                sum(week.kcal, known: week.kcalKnown, of: week.sessions, unit: Wording.kcal))
    }
    /// "—" when no session knows it, "≥" when only some do: a workout without its time is not 0 minutes.
    private static func sum(_ value: Double, known: Int, of sessions: Int, unit: String) -> String {
        guard known > 0 else { return Mark.unknown.rawValue }
        return (known < sessions ? Mark.atLeast.rawValue + "\u{A0}" : "") + NumberText.app(value) + "\u{A0}" + unit
    }
}
