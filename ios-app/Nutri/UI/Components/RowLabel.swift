import SwiftUI

/// The icon and the name of a row in a form. With accessibility sizes the system carries the second line on under the icon; here it starts where
/// the first one does. Smaller sizes are left to the system.
struct RowLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View { RowLabel(configuration: configuration) }

    private struct RowLabel: View {
        let configuration: LabelStyleConfiguration
        @Environment(\.dynamicTypeSize) private var typeSize
        @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

        var body: some View {
            if typeSize.isAccessibilitySize {
                HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                    configuration.icon.frame(width: iconWidth)
                    configuration.title.multilineTextAlignment(.leading)
                }
            } else {
                Label(configuration)
            }
        }
    }
}

/// A row with a value: at the right, or under the name with accessibility sizes.
struct ValueLabel<Value: View>: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let value: Value
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: LocalizedStringKey, systemImage: String, @ViewBuilder value: () -> Value) {
        self.title = title
        self.systemImage = systemImage
        self.value = value()
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            Label {
                VStack(alignment: .leading, spacing: Space.s1) {
                    Text(title)
                    value.foregroundStyle(Theme.ink2)
                }
            } icon: {
                Image(systemName: systemImage)
            }
        } else {
            LabeledContent { value.foregroundStyle(Theme.ink2) } label: { Label(title, systemImage: systemImage) }
        }
    }
}

#Preview("Rows: accessibility size") {
    Form {
        Label("Consent to health data", systemImage: "checkmark.shield")
        ValueLabel("Daily targets", systemImage: "target") { Text(verbatim: "2 300 kcal") }
    }
    .labelStyle(RowLabelStyle())
    .dynamicTypeSize(.accessibility3)
}
