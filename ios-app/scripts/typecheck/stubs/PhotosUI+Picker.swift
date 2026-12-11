// The picker of PhotosUI. `PhotosPickerItem` itself is in PhotosUI.swift.
import SwiftUI
public struct PHPickerFilter: Equatable, Hashable, Sendable { public static var images: PHPickerFilter { .init() }; public static var videos: PHPickerFilter { .init() }; public static func any(of: [PHPickerFilter]) -> PHPickerFilter { .images } }
extension PhotosPickerItem: Equatable, Hashable { public static func == (a: Self, b: Self) -> Bool { true }; public func hash(into h: inout Hasher) {}; public var itemIdentifier: String? { nil } }
public struct PhotosPicker<Label: View>: View {
    public init(selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter? = nil, @ViewBuilder label: () -> Label) {}
    public init(selection: Binding<[PhotosPickerItem]>, maxSelectionCount: Int? = nil, matching: PHPickerFilter? = nil, @ViewBuilder label: () -> Label) {}
    public var body: Never { fatalError() }
}
extension PhotosPicker where Label == Text { public init(_ titleKey: LocalizedStringKey, selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter? = nil) {} }
extension View { public func photosPicker(isPresented: Binding<Bool>, selection: Binding<PhotosPickerItem?>, matching: PHPickerFilter? = nil) -> some View { EmptyView() } }
