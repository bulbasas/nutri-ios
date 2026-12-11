import Foundation
import NutriKit

// The words of "4 of 5 full days on target", those of the web. No SwiftUI here: tested on Linux.

extension TargetDays {
    /// After the number of days on target: "of 5 full days on target".
    var ofFull: String { String(localized: "of \(full.count) full days on target") }
    /// "On target: 2 070 to 2 530 kcal". nil without a target.
    var meaning: String? {
        range.map { String(localized: "On target: \(NumberText.app($0.lowerBound)) to \(NumberText.app($0.upperBound)) kcal") }
    }
    /// "None of them is on target yet, 2 070 to 2 530 kcal". nil without a target.
    var noneOnTarget: String? {
        range.map { String(localized: "None of them is on target yet, \(NumberText.app($0.lowerBound)) to \(NumberText.app($0.upperBound)) kcal") }
    }
    /// Why the other days are not counted: "Nothing logged: Fri. Not everything logged: Tue. Today is not over yet." nil: all are.
    /// - Parameter isNamed: the days by name, for a week; otherwise how many.
    func others(isNamed: Bool, isTodayLogged: Bool) -> String? {
        func list(_ days: [DiaryDate]) -> String {
            isNamed ? days.map(ProgressDate.weekdayShort).joined(separator: ", ") : String(localized: "\(days.count) days")
        }
        var words: [String] = []
        if !empty.isEmpty { words.append(String(localized: "Nothing logged: \(list(empty)).")) }
        if !partly.isEmpty { words.append(String(localized: "Not everything logged: \(list(partly)).")) }
        if !notLoaded.isEmpty { words.append(String(localized: "Not loaded: \(list(notLoaded)).")) }
        if isTodayLogged, !full.isEmpty { words.append(String(localized: "Today is not over yet.")) }
        return words.isEmpty ? nil : words.joined(separator: " ")
    }
}
