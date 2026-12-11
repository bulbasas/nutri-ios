import SwiftUI

// Everything that decides how nutri looks: number and text styles, movement, haptics. The values themselves (Theme, Space, Radius, Rule, the sizes
// of the numbers, the durations) are in Tokens.swift, made from apps-shared/tokens.json. Screens name a role ("ink2", "numM", "s5") and never a
// value, so the look can be changed there without touching them. Compiled into the app and the widgets.

// MARK: - Type

/// Numbers: rounded, bold, digits of equal width; they grow with Dynamic Type. Use `.numberStyle(.m)`.
enum NumberStyle {
    /// The main number of the day, the days on target.
    case hero
    /// Calories of a recipe portion.
    case xl
    /// The main number of a widget.
    case widget
    /// The total in an amount sheet, the weight.
    case l
    /// Calories of an entry, the sum of a meal, the small numbers next to the main one.
    case m
    /// Grams, numbers of a widget row.
    case s
    /// Numbers of the charts.
    case xs

    /// The system style it grows with.
    var relative: Font.TextStyle {
        switch self {
        case .hero, .xl, .widget: .largeTitle
        case .l: .title
        case .m, .s: .body
        case .xs: .caption
        }
    }
    /// The main number stops growing here: beyond it the words grow, the number is large already.
    var largest: DynamicTypeSize { self == .hero ? .accessibility1 : .accessibility5 }

    func font(size: CGFloat) -> Font {
        Font.system(size: size, weight: weight, design: .rounded).monospacedDigit()
    }
}

private struct NumberStyleModifier: ViewModifier {
    private let style: NumberStyle
    @ScaledMetric private var size: CGFloat

    init(_ style: NumberStyle) {
        self.style = style
        _size = ScaledMetric(wrappedValue: style.size, relativeTo: style.relative)
    }
    func body(content: Content) -> some View {
        content.font(style.font(size: size))
    }
}

extension View {
    func numberStyle(_ style: NumberStyle) -> some View {
        modifier(NumberStyleModifier(style)).dynamicTypeSize(...style.largest)
    }
}

/// Words: system styles, so Dynamic Type, Cyrillic and Lithuanian letters need no care. Nothing is smaller than `micro`.
enum Typo {
    static let screenTitle = Font.largeTitle.weight(.bold)
    /// The name of a meal or of a section.
    static let section = Font.title3.weight(.bold)
    static let rowTitle = Font.body.weight(.medium)
    static let rowSub = Font.subheadline
    /// Labels, the AI signature.
    static let caption = Font.footnote.weight(.semibold)
    /// Units under numbers.
    static let micro = Font.caption
    static let button = Font.body.weight(.semibold)
}

// MARK: - Movement

/// With Reduce Motion everything becomes a short fade: take animations through `Motion.of(_:reduce:)` or the modifiers below.
enum Motion {
    static func of(_ animation: Animation, reduce: Bool) -> Animation { reduce ? quick : animation }
    static func rowTransition(reduce: Bool) -> AnyTransition {
        reduce ? .opacity : .move(edge: .top).combined(with: .opacity)
    }
}

private struct FillAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: V
    func body(content: Content) -> some View {
        content.animation(Motion.of(Motion.fill, reduce: reduceMotion), value: value)
    }
}

private struct RollingDigits<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: V
    func body(content: Content) -> some View {
        content
            .contentTransition(reduceMotion ? .opacity : .numericText())
            .animation(Motion.of(Motion.fill, reduce: reduceMotion), value: value)
    }
}

extension View {
    /// Bars and rulers: grow when `value` changes.
    func fillAnimation<V: Equatable>(_ value: V) -> some View { modifier(FillAnimation(value: value)) }
    /// Numbers: the digits roll when `value` changes.
    func rollingDigits<V: Equatable>(_ value: V) -> some View { modifier(RollingDigits(value: value)) }
}

// MARK: - Haptics

/// What the phone answers with. Going over the target answers with nothing.
enum Haptic: Hashable, Sendable {
    /// An entry is saved (into the offline queue too), a deleted one is back.
    case saved
    case barcodeFound
    /// The portion was changed with a button or a step.
    case portion
    case deleted
    /// The server refused, or the input is wrong.
    case failed

    var feedback: SensoryFeedback {
        switch self {
        case .saved: .success
        case .barcodeFound: .impact(weight: .medium)
        case .portion: .selection
        case .deleted: .impact(weight: .light)
        case .failed: .error
        }
    }
}
