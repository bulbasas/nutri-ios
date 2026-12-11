// What "Progress" and "Profile" need and SwiftUI.swift does not have.
import Accessibility

// How a chart is handed to VoiceOver.
public protocol AXChartDescriptorRepresentable {
    func makeChartDescriptor() -> AXChartDescriptor
    func updateChartDescriptor(_ descriptor: AXChartDescriptor)
}
extension AXChartDescriptorRepresentable { public func updateChartDescriptor(_ descriptor: AXChartDescriptor) {} }
extension View {
    public func accessibilityChartDescriptor<R: AXChartDescriptorRepresentable>(_ representable: R) -> some View { EmptyView() }
    public func onTapGesture(count: Int = 1, coordinateSpace: some CoordinateSpaceProtocol = .local, perform action: @escaping (CGPoint) -> Void) -> some View { EmptyView() }
}
extension DisclosureGroup {
    public init(@ViewBuilder content: @escaping () -> C, @ViewBuilder label: () -> L) {}
    public init(isExpanded: Binding<Bool>, @ViewBuilder content: @escaping () -> C, @ViewBuilder label: () -> L) {}
}
extension TextField { public init(text: Binding<String>, prompt: Text? = nil, @ViewBuilder label: () -> L) {} }
