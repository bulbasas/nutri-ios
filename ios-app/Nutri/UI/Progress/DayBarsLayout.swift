import Foundation
import NutriKit

/// Where the bars of a day chart stand, in points from the top left corner. No SwiftUI here: tested on Linux, drawn by `DayBars`.
///
/// The chart is drawn by hand and not by Swift Charts: a `BarMark` has no outline, no hatching and no dashes, and these carry the meaning here.
struct DayBarsLayout: Equatable, Sendable {
    struct Bar: Identifiable, Equatable, Sendable {
        let day: DayValue
        let isToday: Bool
        /// The whole width the day has, with the air around the bar.
        let slot: CGRect
        /// What is known. Empty when the day has no entries or nobody knows the value.
        let solid: CGRect
        /// The part over the target, the upper piece of `solid`.
        let over: CGRect?
        /// "And something more": above the known part, or on the ground when nothing is known.
        let hatch: CGRect?
        /// From the ground to the lower edge of the number above the bar, so that the line of the target does not cross the number.
        let numberLift: CGFloat

        var id: DiaryDate { day.date }
    }
    struct GridLine: Equatable, Sendable {
        let value: Double
        let y: CGFloat
    }

    let size: CGSize
    let bars: [Bar]
    /// The ground all bars stand on.
    let ground: CGFloat
    let goalY: CGFloat?
    /// Narrow bars have no numbers: two or three lines give the scale.
    let grid: [GridLine]

    /// - Parameters:
    ///   - numberRoom: the height of a number above a bar; 0 for narrow bars.
    ///   - footRoom: the place for the mark of the chosen day, under the ground.
    init(_ chart: DayChart, size: CGSize, isWide: Bool, numberRoom: CGFloat = 0, footRoom: CGFloat = 0) {
        self.size = size
        let ground = max(0, size.height - footRoom)
        self.ground = ground
        let hatchHeight: CGFloat = isWide ? 12 : 7
        let room = numberRoom > 0 ? numberRoom + 4 : 2
        let free = max(1, ground - room - (chart.hasUnknown ? hatchHeight : 0))
        let top = max(chart.goal ?? 0, chart.highest)
        let scale = top > 0 ? free / top : 0
        let goalHeight = chart.goal.map { $0 * scale }
        goalY = goalHeight.map { ground - $0 }

        let step = size.width / CGFloat(max(1, chart.days.count))
        let width = step * (isWide ? 0.84 : 0.74)
        bars = chart.days.enumerated().map { index, day in
            let x = CGFloat(index) * step, left = x + (step - width) / 2
            func box(_ from: CGFloat, _ to: CGFloat) -> CGRect { CGRect(x: left, y: ground - to, width: width, height: max(0, to - from)) }
            let height = (day.value ?? 0) * scale
            let isHatched = day.isLogged && !day.isFull
            let end = height + (isHatched ? hatchHeight : 0)
            var lift = end + 2
            if let goalHeight, goalHeight > lift - 2, goalHeight < lift + numberRoom { lift = goalHeight + 2 }
            return Bar(day: day, isToday: day.date == chart.today, slot: CGRect(x: x, y: 0, width: step, height: ground), solid: box(0, height),
                       over: chart.isOver(day) ? box(goalHeight ?? 0, height) : nil, hatch: isHatched ? box(height, end) : nil, numberLift: lift)
        }
        grid = isWide || scale == 0 ? [] : Self.gridValues(upTo: top).map { GridLine(value: $0, y: ground - $0 * scale) }
    }

    /// The day at a place, for a tap. Looks for the nearest one with entries when bars are narrower than a finger.
    func day(at x: CGFloat, reach: CGFloat = 22) -> DiaryDate? {
        let logged = bars.filter(\.day.isLogged)
        guard let nearest = logged.min(by: { abs($0.slot.midX - x) < abs($1.slot.midX - x) }) else { return nil }
        return abs(nearest.slot.midX - x) <= max(reach, nearest.slot.width / 2) ? nearest.day.date : nil
    }

    /// Two or three round numbers up to the highest one: 1000 and 2000 for 2640, 50 and 100 for 130.
    static func gridValues(upTo top: Double) -> [Double] {
        guard top > 0, top.isFinite else { return [] }
        let power = pow(10, floor(log10(top)))
        let step = [0.2, 0.5, 1, 2, 5].map { $0 * power }.first { top / $0 < 4 } ?? power
        return Array(stride(from: step, through: top, by: step))
    }
}
