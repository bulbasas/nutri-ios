// The four signs of nutri and the numbers that carry them. No SwiftUI here: tested on Linux, used by the app, the widgets and Siri.
import Foundation
import NutriKit

/// The product's own language (apps-shared/README.md, "The four signs"). The same everywhere, the web app and MCP included.
enum Mark: String, CaseIterable, Sendable {
    /// Someone named the number by eye: the AI or the person.
    case estimate = "≈"
    /// Some entries do not know the value, so a sum is too low ...
    case atLeast = "≥"
    /// ... and what is left of the target is too high.
    case atMost = "≤"
    /// Not known. Zero is written only when it is zero.
    case unknown = "—"
    /// Written by an AI connection (MCP).
    case ai = "◆"
}

/// How far a number can be trusted. Says which sign it gets; there is no other place in the app that decides this.
enum Certainty: Hashable, Sendable {
    case exact, estimate, atLeast, atMost

    /// A total. "At least" wins over "about": it says in which direction the number is wrong.
    static func sum(isIncomplete: Bool, hasEstimates: Bool = false) -> Certainty {
        isIncomplete ? .atLeast : hasEstimates ? .estimate : .exact
    }
    /// What is left of a target: the mirror of the total.
    static func remainder(isIncomplete: Bool) -> Certainty { isIncomplete ? .atMost : .exact }
    /// One entry.
    static func entry(isEstimated: Bool) -> Certainty { isEstimated ? .estimate : .exact }

    var mark: Mark? {
        switch self {
        case .exact: nil
        case .estimate: .estimate
        case .atLeast: .atLeast
        case .atMost: .atMost
        }
    }
}

/// A number ready for the screen: the sign and the digits apart, because the sign is drawn lighter.
struct MarkedNumber: Hashable, Sendable {
    /// nil: unknown.
    let value: Double?
    let certainty: Certainty
    /// "1 750"; empty when unknown.
    let digits: String

    var isUnknown: Bool { value == nil }
    /// "≈", "≥", "≤", "—" or nothing.
    var mark: Mark? { isUnknown ? .unknown : certainty.mark }
    /// "≥ 1 750", "484" or "—".
    var text: String {
        guard let mark else { return digits }
        return isUnknown ? mark.rawValue : mark.rawValue + "\u{A0}" + digits
    }
}

extension NumberText {
    /// The one function that puts signs on numbers. `digits`: at most so many decimals.
    func marked(_ value: Double?, _ certainty: Certainty = .exact, digits: Int = 0) -> MarkedNumber {
        guard let value, value.isFinite else { return MarkedNumber(value: nil, certainty: certainty, digits: "") }
        return MarkedNumber(value: value, certainty: certainty, digits: self(value, digits: digits))
    }
}

/// The main number of a day: what is left, what is over the target, or what was eaten when there is no target.
///
/// Up to 10 % over the target the day is still on target, as in Progress (`TargetDays.isOnTarget`): the number is calm, how much over the
/// target it is. Red and "Over target" only beyond that (`TargetDays.isOver`).
struct DayHeadline: Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        case left
        /// Over the target, but within 10 % of it.
        case onTarget
        case over
        case eaten
    }

    let kind: Kind
    /// Never negative. nil: nothing can be said.
    let value: Double?
    let certainty: Certainty

    /// `eaten` is nil when the day has entries and none of them knows its calories: then what is left is not known either, as on the server.
    init(eaten: Double?, goal: Double?, isIncomplete: Bool) {
        let target = goal.flatMap { $0 > 0 ? $0 : nil }
        guard let eaten, let target else {
            kind = target == nil ? .eaten : .left
            value = eaten
            certainty = eaten == nil ? .exact : .sum(isIncomplete: isIncomplete)
            return
        }
        let left = target - eaten
        kind = left >= 0 ? .left : TargetDays.isOver(eaten, goal: target) ? .over : .onTarget
        value = abs(left)
        certainty = left < 0 ? .sum(isIncomplete: isIncomplete) : .remainder(isIncomplete: isIncomplete)
    }
}
