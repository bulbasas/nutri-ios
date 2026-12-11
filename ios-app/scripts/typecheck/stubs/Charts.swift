// Swift Charts for scripts/typecheck/check.sh. See SwiftUI.swift for how to add to it.
import SwiftUI

public protocol Plottable { associatedtype PrimitivePlottable }
extension Double: Plottable { public typealias PrimitivePlottable = Double }
extension Int: Plottable { public typealias PrimitivePlottable = Int }
extension String: Plottable { public typealias PrimitivePlottable = String }
extension Date: Plottable { public typealias PrimitivePlottable = Date }
public struct PlottableValue<Value: Plottable> {
    public static func value(_ label: LocalizedStringKey, _ v: Value) -> PlottableValue<Value> { .init() }
    public static func value(_ label: Text, _ v: Value) -> PlottableValue<Value> { .init() }
    @_disfavoredOverload public static func value<S: StringProtocol>(_ label: S, _ v: Value) -> PlottableValue<Value> { .init() }
}
extension PlottableValue where Value == Date {
    public static func value(_ label: LocalizedStringKey, _ v: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Date> { .init() }
    @_disfavoredOverload public static func value<S: StringProtocol>(_ label: S, _ v: Date, unit: Calendar.Component, calendar: Calendar? = nil) -> PlottableValue<Date> { .init() }
}
@MainActor @preconcurrency public protocol ChartContent { associatedtype Body: ChartContent; @ChartContentBuilder var body: Body { get } }
extension Never: ChartContent {}
extension Optional: ChartContent where Wrapped: ChartContent { public var body: Never { fatalError() } }
public struct _Mark: ChartContent { init() {}; public var body: Never { fatalError() } }
@resultBuilder public struct ChartContentBuilder {
    public static func buildExpression<C: ChartContent>(_ c: C) -> C { c }
    public static func buildBlock() -> _Mark { _Mark() }
    public static func buildBlock<C: ChartContent>(_ c: C) -> C { c }
    public static func buildBlock<each C: ChartContent>(_ c: repeat each C) -> _Mark { _Mark() }
    public static func buildIf<C: ChartContent>(_ c: C?) -> C? { c }
    public static func buildEither<C: ChartContent>(first: C) -> _Mark { _Mark() }
    public static func buildEither<C: ChartContent>(second: C) -> _Mark { _Mark() }
    public static func buildLimitedAvailability<C: ChartContent>(_ c: C) -> _Mark { _Mark() }
}
extension ForEach: ChartContent where Content: ChartContent {
    public typealias Body = Never
    public var body: Never { fatalError() }
    public init(_ d: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> Content) { fatalError() }
    public init(_ d: Data, @ChartContentBuilder content: @escaping (Data.Element) -> Content) where Data.Element: Identifiable, ID == Data.Element.ID { fatalError() }
}
public struct Chart<Content: ChartContent>: View {
    public init(@ChartContentBuilder content: () -> Content) {}
    public init<Data: RandomAccessCollection, C: ChartContent>(_ d: Data, @ChartContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, Data.Element.ID, C>, Data.Element: Identifiable {}
    public init<Data: RandomAccessCollection, ID: Hashable, C: ChartContent>(_ d: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> C) where Content == ForEach<Data, ID, C> {}
    public var body: Never { fatalError() }
}
public struct MarkDimension: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral, Sendable {
    public init(floatLiteral: Double) {}
    public init(integerLiteral: Int) {}
    public static var automatic: MarkDimension { 0 }
    public static func fixed(_ v: CGFloat) -> MarkDimension { 0 }
    public static func ratio(_ v: CGFloat) -> MarkDimension { 0 }
    public static func inset(_ v: CGFloat) -> MarkDimension { 0 }
}
public struct LineMark: ChartContent {
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {}
    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) {}
    public var body: Never { fatalError() }
}
public struct PointMark: ChartContent { public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {}; public var body: Never { fatalError() } }
public struct AreaMark: ChartContent {
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {}
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, stacking: MarkStackingMethod = .standard) {}
    public var body: Never { fatalError() }
}
public struct MarkStackingMethod: Sendable { public static var standard: Self { .init() }; public static var normalized: Self { .init() }; public static var center: Self { .init() }; public static var unstacked: Self { .init() } }
public struct BarMark: ChartContent {
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {}
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) {}
    public var body: Never { fatalError() }
}
public struct RuleMark: ChartContent {
    public init<Y: Plottable>(y: PlottableValue<Y>) {}
    public init<X: Plottable>(x: PlottableValue<X>) {}
    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {}
    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) {}
    public var body: Never { fatalError() }
}
public struct InterpolationMethod: Sendable { public static var linear: Self { .init() }; public static var monotone: Self { .init() }; public static var catmullRom: Self { .init() }; public static var stepCenter: Self { .init() } }
public struct AnnotationPosition: Sendable { public static let automatic = AnnotationPosition(), top = AnnotationPosition(), bottom = AnnotationPosition(), leading = AnnotationPosition(), trailing = AnnotationPosition(), topLeading = AnnotationPosition(), topTrailing = AnnotationPosition(), overlay = AnnotationPosition() }
public struct AnnotationOverflowResolution: Sendable {
    public init(x: Strategy = .automatic, y: Strategy = .automatic) {}
    public struct Strategy: Sendable { public static var automatic: Strategy { .init() }; public static var disabled: Strategy { .init() }; public static var fit: Strategy { .init() }; public static func fit(to: Boundary) -> Strategy { .init() } }
    public struct Boundary: Sendable { public static var chart: Boundary { .init() }; public static var plot: Boundary { .init() }; public static var automatic: Boundary { .init() } }
}
public struct BasicChartSymbolShape: Sendable { public static var circle: BasicChartSymbolShape { .init() }; public static var square: BasicChartSymbolShape { .init() }; public static var diamond: BasicChartSymbolShape { .init() } }
extension ChartContent {
    public func foregroundStyle<S: ShapeStyle>(_ s: S) -> some ChartContent { _Mark() }
    public func foregroundStyle<D: Plottable>(by: PlottableValue<D>) -> some ChartContent { _Mark() }
    public func position<P: Plottable>(by: PlottableValue<P>, axis: Axis? = nil, span: MarkDimension = .automatic) -> some ChartContent { _Mark() }
    public func opacity(_ o: Double) -> some ChartContent { _Mark() }
    public func lineStyle(_ s: StrokeStyle) -> some ChartContent { _Mark() }
    public func interpolationMethod(_ m: InterpolationMethod) -> some ChartContent { _Mark() }
    /// Real: any ChartSymbolShape.
    public func symbol(_ s: BasicChartSymbolShape) -> some ChartContent { _Mark() }
    public func symbol<V: View>(@ViewBuilder symbol: () -> V) -> some ChartContent { _Mark() }
    public func symbolSize(_ s: CGFloat) -> some ChartContent { _Mark() }
    public func cornerRadius(_ r: CGFloat, style: RoundedCornerStyle = .continuous) -> some ChartContent { _Mark() }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some ChartContent { _Mark() }
    public func zIndex(_ v: Double) -> some ChartContent { _Mark() }
    public func annotation<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) -> some ChartContent { _Mark() }
    public func annotation<C: View>(position: AnnotationPosition = .automatic, alignment: Alignment = .center, spacing: CGFloat? = nil, overflowResolution: AnnotationOverflowResolution, @ViewBuilder content: () -> C) -> some ChartContent { _Mark() }
    public func accessibilityLabel(_ t: LocalizedStringKey) -> some ChartContent { _Mark() }
    public func accessibilityLabel(_ t: Text) -> some ChartContent { _Mark() }
    @_disfavoredOverload public func accessibilityLabel<S: StringProtocol>(_ t: S) -> some ChartContent { _Mark() }
    public func accessibilityValue(_ t: LocalizedStringKey) -> some ChartContent { _Mark() }
    public func accessibilityValue(_ t: Text) -> some ChartContent { _Mark() }
    @_disfavoredOverload public func accessibilityValue<S: StringProtocol>(_ t: S) -> some ChartContent { _Mark() }
    public func accessibilityHidden(_ h: Bool) -> some ChartContent { _Mark() }
}

// MARK: Axes

@MainActor @preconcurrency public protocol AxisContent {}
@MainActor @preconcurrency public protocol AxisMark {}
public struct _Axis: AxisContent, AxisMark { init() {} }
@resultBuilder public struct AxisContentBuilder {
    public static func buildExpression<C: AxisContent>(_ c: C) -> _Axis { _Axis() }
    public static func buildBlock(_ c: _Axis...) -> _Axis { _Axis() }
    public static func buildIf(_ c: _Axis?) -> _Axis { _Axis() }
    public static func buildEither(first: _Axis) -> _Axis { _Axis() }
    public static func buildEither(second: _Axis) -> _Axis { _Axis() }
}
@resultBuilder public struct AxisMarkBuilder {
    public static func buildExpression<C: AxisMark>(_ c: C) -> _Axis { _Axis() }
    public static func buildBlock(_ c: _Axis...) -> _Axis { _Axis() }
    public static func buildIf(_ c: _Axis?) -> _Axis { _Axis() }
    public static func buildEither(first: _Axis) -> _Axis { _Axis() }
    public static func buildEither(second: _Axis) -> _Axis { _Axis() }
}
public struct AxisMarkPosition: Sendable { public static let automatic = AxisMarkPosition(), leading = AxisMarkPosition(), trailing = AxisMarkPosition(), top = AxisMarkPosition(), bottom = AxisMarkPosition() }
public struct AxisMarkPreset: Sendable { public static let automatic = AxisMarkPreset(), aligned = AxisMarkPreset(), extended = AxisMarkPreset(), inset = AxisMarkPreset() }
public struct AxisMarkValues: Sendable {
    public static var automatic: AxisMarkValues { .init() }
    public static func automatic(desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues { .init() }
    public static func stride(by: Calendar.Component, count: Int = 1, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil, calendar: Calendar? = nil) -> AxisMarkValues { .init() }
    public static func stride<P: BinaryFloatingPoint>(by: P, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues { .init() }
}
public struct AxisValue { public var index: Int { 0 }; public var count: Int { 0 }; public func `as`<P: Plottable>(_ t: P.Type) -> P? { nil } }
public struct AxisMarks: AxisContent {
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil) {}
    public init<V: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [V], stroke: StrokeStyle? = nil) {}
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, @AxisMarkBuilder content: @escaping (AxisValue) -> _Axis) {}
    public init<V: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [V], @AxisMarkBuilder content: @escaping (AxisValue) -> _Axis) {}
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, @AxisMarkBuilder content: @escaping () -> _Axis) {}
    public init<V: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [V], @AxisMarkBuilder content: @escaping () -> _Axis) {}
}
public struct AxisGridLine: AxisMark { public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) {} }
public struct AxisTick: AxisMark { public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) {} }
public struct AxisValueLabelCollisionResolution: Sendable { public static var automatic: Self { .init() }; public static var disabled: Self { .init() }; public static var greedy: Self { .init() } }
public struct AxisValueLabel: AxisMark {
    public init(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic) {}
    public init<F: FormatStyle>(format: F, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic) where F.FormatInput: Plottable, F.FormatOutput == String {}
    public init<C: View>(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic, @ViewBuilder content: () -> C) {}
}
extension AxisMark { public func foregroundStyle<S: ShapeStyle>(_ s: S) -> some AxisMark { _Axis() }; public func font(_ f: Font?) -> some AxisMark { _Axis() } }

public protocol ScaleDomain {}
extension ClosedRange: ScaleDomain where Bound: Plottable {}
extension Array: ScaleDomain where Element: Plottable {}
public struct AutomaticScaleDomain: ScaleDomain {}
extension ScaleDomain where Self == AutomaticScaleDomain { public static var automatic: AutomaticScaleDomain { .init() }; public static func automatic(includesZero: Bool? = nil, reversed: Bool? = nil) -> AutomaticScaleDomain { .init() } }
public struct ScaleType: Sendable { public static let linear = ScaleType(), date = ScaleType(), category = ScaleType(), log = ScaleType() }
public struct ChartProxy { public func value<P: Plottable>(atX: CGFloat, as: P.Type = P.self) -> P? { nil }; public func position<P: Plottable>(forX: P) -> CGFloat? { nil } }
public struct ChartPlotContent: View { public var body: Never { fatalError() } }
extension View {
    public func chartXAxis(_ v: Visibility) -> some View { EmptyView() }
    public func chartYAxis(_ v: Visibility) -> some View { EmptyView() }
    public func chartXAxis<C: AxisContent>(@AxisContentBuilder content: () -> C) -> some View { EmptyView() }
    public func chartYAxis<C: AxisContent>(@AxisContentBuilder content: () -> C) -> some View { EmptyView() }
    public func chartXScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> some View { EmptyView() }
    public func chartYScale<D: ScaleDomain>(domain: D, type: ScaleType? = nil) -> some View { EmptyView() }
    public func chartXSelection<P: Plottable>(value: Binding<P?>) -> some View { EmptyView() }
    public func chartLegend(_ v: Visibility) -> some View { EmptyView() }
    public func chartForegroundStyleScale<D: Plottable & Hashable, S: ShapeStyle>(_ m: KeyValuePairs<D, S>) -> some View { EmptyView() }
    public func chartPlotStyle<C: View>(@ViewBuilder content: @escaping (ChartPlotContent) -> C) -> some View { EmptyView() }
    public func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View { EmptyView() }
    public func chartBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View { EmptyView() }
    public func chartScrollableAxes(_ a: Axis.Set) -> some View { EmptyView() }
    public func chartXVisibleDomain<P: Plottable & Numeric>(length: P) -> some View { EmptyView() }
}
