// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import UIKit
@_exported import FoundationMissing
@MainActor @preconcurrency public protocol View { associatedtype Body: View; @ViewBuilder @MainActor @preconcurrency var body: Body { get } }
extension Never: View { public var body: Never { fatalError() } }
public struct EmptyView: View { public nonisolated init() {}; public var body: Never { fatalError() } }
public struct TupleView<T>: View { nonisolated init() {}; public var body: Never { fatalError() } }
public struct CondView<A, B>: View { nonisolated init() {}; public var body: Never { fatalError() } }
extension Optional: View where Wrapped: View { public var body: Never { fatalError() } }
@resultBuilder public struct ViewBuilder {
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<C: View>(_ c: C) -> C { c }
    public static func buildBlock<each C: View>(_ c: repeat each C) -> TupleView<(repeat each C)> { TupleView() }
    public static func buildExpression<C: View>(_ c: C) -> C { c }
    public static func buildIf<C: View>(_ c: C?) -> C? { c }
    public static func buildEither<A: View, B: View>(first: A) -> CondView<A, B> { CondView() }
    public static func buildEither<A: View, B: View>(second: B) -> CondView<A, B> { CondView() }
}
public struct LocalizedStringKey: ExpressibleByStringInterpolation { public init(stringLiteral value: String) {} }
public struct Text: View, Equatable {
    public nonisolated init(_ k: LocalizedStringKey) {}
    @_disfavoredOverload public nonisolated init(_ r: LocalizedStringResource) {}
    public nonisolated init(verbatim: String) {}
    public nonisolated func font(_ f: Font?) -> Text { self }
    public nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> Text { self }
    public var body: Never { fatalError() }
}
public struct Label<T: View, I: View>: View { nonisolated init(x: Int) {}; public nonisolated init(@ViewBuilder title: () -> T, @ViewBuilder icon: () -> I) {}; public var body: Never { fatalError() } }
extension Label where T == Text, I == Image { public nonisolated init(_ k: LocalizedStringKey, systemImage: String) { self.init(x: 0) } }
public struct Button<L: View>: View { nonisolated init(x: Int) {}; public var body: Never { fatalError() } }
extension Button where L == Text { public nonisolated init(_ k: LocalizedStringKey, action: @escaping @MainActor () -> Void) { self.init(x: 0) } }
public struct ContentUnavailableView<L: View, D: View, A: View>: View {
    public nonisolated init(@ViewBuilder label: () -> L, @ViewBuilder description: () -> D = { EmptyView() }, @ViewBuilder actions: () -> A = { EmptyView() }) {}
    public var body: Never { fatalError() }
}
public struct OpenURLAction: Sendable { @MainActor public func callAsFunction(_ url: URL) {} }
public struct EnvironmentValues: Sendable {
    public init() {}
    public var openURL: OpenURLAction { OpenURLAction() }
    public var dynamicTypeSize: DynamicTypeSize { get { .large } set {} }
    public var accessibilityReduceMotion: Bool { false }
    public var colorScheme: ColorScheme { get { .light } set {} }
    public var accessibilityDifferentiateWithoutColor: Bool { false }
    public var redactionReasons: RedactionReasons { get { [] } set {} }
}
@propertyWrapper public struct Environment<V> { public init(_ k: KeyPath<EnvironmentValues, V>) {}; public var wrappedValue: V { fatalError() } }
@MainActor @preconcurrency public protocol UIViewControllerRepresentable: View where Body == Never {
    associatedtype UIViewControllerType: UIViewController
    associatedtype Coordinator = Void
    typealias Context = UIViewControllerRepresentableContext<Self>
    func makeUIViewController(context: Context) -> UIViewControllerType
    func updateUIViewController(_ c: UIViewControllerType, context: Context)
    static func dismantleUIViewController(_ c: UIViewControllerType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
}
extension UIViewControllerRepresentable { public static func dismantleUIViewController(_ c: UIViewControllerType, coordinator: Coordinator) {}; public var body: Never { fatalError() } }
extension UIViewControllerRepresentable where Coordinator == Void { public func makeCoordinator() {} }
@MainActor public struct UIViewControllerRepresentableContext<R: UIViewControllerRepresentable> { public let coordinator: R.Coordinator }

// MARK: What Shared and the widgets use

public struct RedactionReasons: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let placeholder = Self(rawValue: 1), privacy = Self(rawValue: 2) }
public enum DynamicTypeSize: Int, Hashable, Comparable, CaseIterable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public var isAccessibilitySize: Bool { self >= .accessibility1 }
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}
public protocol ShapeStyle: Sendable {}
public struct Color: ShapeStyle, Hashable {
    public init(_ name: String) {}
    init() {}
    public static let primary = Color(), secondary = Color(), clear = Color()
    public func opacity(_ o: Double) -> Color { self }
}
extension Color: View { public var body: Never { fatalError() } }
extension ShapeStyle where Self == Color { public static var primary: Color { Color() }; public static var secondary: Color { Color() } }
public struct Font: Hashable, Sendable {
    public struct Weight: Hashable, Sendable { let r: Int; public static let medium = Self(r: 5), semibold = Self(r: 6), bold = Self(r: 7), heavy = Self(r: 8) }
    public enum Design: Hashable, Sendable { case `default`, serif, rounded, monospaced }
    public enum TextStyle: CaseIterable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
    public static let largeTitle = Font(), title3 = Font(), body = Font(), subheadline = Font(), footnote = Font(), caption = Font()
    public static func system(size: CGFloat, weight: Weight? = nil, design: Design? = nil) -> Font { Font() }
    public func weight(_ w: Weight) -> Font { self }
    public func monospacedDigit() -> Font { self }
}
public struct Image: View { public init(_ name: String) {}; public init(decorative name: String, bundle: Bundle? = nil) {}; public init(systemName: String) {}; public func resizable() -> Image { self }; public var body: Never { fatalError() } }
public struct HorizontalAlignment: Sendable { public static let leading = Self(), center = Self(), trailing = Self() }
public struct VerticalAlignment: Sendable { public static let top = Self(), center = Self(), bottom = Self(), firstTextBaseline = Self() }
public struct Alignment: Sendable { public static let leading = Self(), center = Self(), trailing = Self(), top = Self(), bottom = Self(), topLeading = Self() }
public struct VStack<C: View>: View { public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct HStack<C: View>: View { public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct ZStack<C: View>: View { public init(alignment: Alignment = .center, @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct Group<C: View>: View { public init(@ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct Spacer: View { public init(minLength: CGFloat? = nil) {}; public var body: Never { fatalError() } }
public struct ForEach<D: RandomAccessCollection, C: View>: View where D.Element: Identifiable { public init(_ data: D, @ViewBuilder content: @escaping (D.Element) -> C) {}; public var body: Never { fatalError() } }
public struct Link<L: View>: View { public init(destination: URL, @ViewBuilder label: () -> L) {}; public var body: Never { fatalError() } }
public struct Axis: Sendable { public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) } }
public struct ViewThatFits<C: View>: View { public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> C) {}; public var body: Never { fatalError() } }
public struct Gauge<L: View, V: View>: View { public init<N: BinaryFloatingPoint>(value: N, in bounds: ClosedRange<N> = 0...1, @ViewBuilder label: () -> L, @ViewBuilder currentValueLabel: () -> V) {}; public var body: Never { fatalError() } }
public protocol GaugeStyle {}
public struct AccessoryCircularCapacityGaugeStyle: GaugeStyle {}
extension GaugeStyle where Self == AccessoryCircularCapacityGaugeStyle { public static var accessoryCircularCapacity: Self { Self() } }
public enum ColorScheme: CaseIterable, Sendable { case light, dark }
public enum ContentMode: Hashable, CaseIterable, Sendable { case fit, fill }
public enum TextAlignment: Hashable, CaseIterable, Sendable { case leading, center, trailing }
public struct Angle: Hashable, Sendable { public static func degrees(_ degrees: Double) -> Angle { Angle() } }
public enum CGLineCap: Int32, Sendable { case butt, round, square }
public protocol Shape: View {}
extension Shape { public var body: Never { fatalError() }; public nonisolated func fill<S: ShapeStyle>(_ content: S) -> some View { EmptyView() } }
public struct Rectangle: InsettableShape { public init() {} }
public struct UnevenRoundedRectangle: InsettableShape { public init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0) {} }
public protocol InsettableShape: Shape {}
public struct Capsule: InsettableShape { public init() {} }
public struct RoundedRectangle: InsettableShape { public init(cornerRadius: CGFloat) {} }
public struct ContainerBackgroundPlacement: Sendable { public static let widget = Self() }
public struct AccessibilityChildBehavior: Hashable, Sendable { public static let ignore = Self(), contain = Self(), combine = Self() }
public struct Edge: Sendable { let r: Int; public static let top = Edge(r: 1), bottom = Edge(r: 2)
    public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let top = Set(rawValue: 1), bottom = Set(rawValue: 2), leading = Set(rawValue: 4), trailing = Set(rawValue: 8), vertical: Set = [.top, .bottom], horizontal: Set = [.leading, .trailing], all: Set = [.vertical, .horizontal] } }
extension View {
    public nonisolated func font(_ f: Font?) -> some View { self }
    public nonisolated func foregroundStyle<S: ShapeStyle>(_ s: S) -> some View { self }
    public nonisolated func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    public nonisolated func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View { self }
    public nonisolated func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View { self }
    public nonisolated func padding(_ length: CGFloat) -> some View { self }
    public nonisolated func fixedSize() -> some View { self }
    public nonisolated func fixedSize(horizontal: Bool, vertical: Bool) -> some View { self }
    public nonisolated func lineLimit(_ n: Int?) -> some View { self }
    public nonisolated func minimumScaleFactor(_ f: CGFloat) -> some View { self }
    public nonisolated func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    public nonisolated func background<S: ShapeStyle, T: InsettableShape>(_ style: S, in shape: T) -> some View { self }
    public nonisolated func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    public nonisolated func mask<Mask: View>(alignment: Alignment = .center, @ViewBuilder _ mask: () -> Mask) -> some View { self }
    public nonisolated func shadow(color: Color = .primary, radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    public nonisolated func aspectRatio(_ aspectRatio: CGFloat? = nil, contentMode: ContentMode) -> some View { self }
    public nonisolated func scaledToFit() -> some View { self }
    public nonisolated func multilineTextAlignment(_ alignment: TextAlignment) -> some View { self }
    public nonisolated func clipShape<S: Shape>(_ shape: S) -> some View { self }
    public nonisolated func containerBackground<V: View>(for container: ContainerBackgroundPlacement, alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { self }
    public nonisolated func privacySensitive(_ sensitive: Bool = true) -> some View { self }
    public nonisolated func gaugeStyle<S: GaugeStyle>(_ style: S) -> some View { self }
    public nonisolated func dynamicTypeSize<T: RangeExpression>(_ range: T) -> some View where T.Bound == DynamicTypeSize { self }
    public nonisolated func accessibilityHidden(_ hidden: Bool) -> some View { self }
    public nonisolated func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { self }
    public nonisolated func accessibilityLabel(_ label: Text) -> some View { self }
    public nonisolated func animation<V: Equatable>(_ a: Animation?, value: V) -> some View { self }
    public nonisolated func contentTransition(_ t: ContentTransition) -> some View { self }
    public nonisolated func modifier<M: ViewModifier>(_ m: M) -> some View { self }
}
@MainActor @preconcurrency public protocol ViewModifier { associatedtype Body: View; typealias Content = ViewModifierContent; @ViewBuilder func body(content: Content) -> Body }
public struct ViewModifierContent: View { public var body: Never { fatalError() } }
@propertyWrapper public struct ScaledMetric<V: BinaryFloatingPoint> { public init(wrappedValue: V, relativeTo: Font.TextStyle = .body) { self.wrappedValue = wrappedValue }; public let wrappedValue: V }
public struct Animation: Hashable, Sendable { public static func spring(response: Double = 0.5, dampingFraction: Double = 0.8) -> Animation { Animation() }; public static func easeOut(duration: Double) -> Animation { Animation() } }
public struct ContentTransition: Sendable { public static let opacity = Self(); public static func numericText(countsDown: Bool = false) -> Self { Self() } }
public struct AnyTransition { public static let opacity = AnyTransition(); public static func move(edge: Edge) -> AnyTransition { AnyTransition() }; public func combined(with: AnyTransition) -> AnyTransition { self } }
public struct SensoryFeedback: Equatable, Sendable { public enum Weight: Sendable { case light, medium, heavy }; public static let success = Self(), selection = Self(), error = Self(); public static func impact(weight: Weight = .medium, intensity: Double = 1) -> Self { Self() } }
public protocol VectorArithmetic: AdditiveArithmetic { mutating func scale(by rhs: Double); var magnitudeSquared: Double { get } }
extension Double: VectorArithmetic { public mutating func scale(by rhs: Double) { self *= rhs }; public var magnitudeSquared: Double { self * self } }
public protocol Animatable { associatedtype AnimatableData: VectorArithmetic; var animatableData: AnimatableData { get set } }
public struct UnitPoint: Hashable, Sendable { public static let center = Self(), topLeading = Self() }
public struct StrokeStyle: Equatable, Sendable { public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, dash: [CGFloat] = []) {} }
public struct Path: Equatable, Sendable { public init() {}; public init(_ rect: CGRect) {}; public init(roundedRect: CGRect, cornerRadius: CGFloat) {}; public mutating func move(to: CGPoint) {}; public mutating func addLine(to: CGPoint) {}
    public mutating func addRelativeArc(center: CGPoint, radius: CGFloat, startAngle: Angle, delta: Angle) {} }
public struct GraphicsContext {
    public struct Shading: Sendable { public static func color(_ c: Color) -> Shading { Shading() } }
    public struct ResolvedText { public func measure(in size: CGSize) -> CGSize { size } }
    public mutating func clip(to path: Path) {}
    public func fill(_ path: Path, with shading: Shading) {}
    public func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) {}
    public func resolve(_ text: Text) -> ResolvedText { ResolvedText() }
    public func draw(_ text: ResolvedText, at point: CGPoint, anchor: UnitPoint = .center) {}
}
public struct Canvas: View { public init(renderer: @escaping (inout GraphicsContext, CGSize) -> Void) {}; public var body: Never { fatalError() } }
