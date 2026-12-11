import NutriKit
import SwiftUI
import WidgetKit

/// "Scan" as a circle of the Lock Screen. The same as `ScanControl`, for the row under the clock.
struct ScanWidget: Widget {
    static let kind = "lt.impulsera.nutri.scan.circle"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: ScanProvider()) { _ in ScanCircle() }
            .configurationDisplayName("Scan")
            .description("Opens the barcode scanner of nutri.")
            .supportedFamilies([.accessoryCircular])
    }
}

/// Always the same picture: nothing to read and nothing to reload.
struct ScanProvider: TimelineProvider {
    struct Entry: TimelineEntry { var date = Date() }

    func placeholder(in context: Context) -> Entry { Entry() }
    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) { completion(Entry()) }
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) { completion(Timeline(entries: [Entry()], policy: .never)) }
}

struct ScanCircle: View {
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: "barcode.viewfinder")
                .font(.system(size: 24, weight: .medium))
                .widgetAccentable()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Scan"))
        .widgetURL(Route.scan(meal: nil).url)
        .containerBackground(for: .widget) { Color.clear }
    }
}

#Preview("Scan", as: .accessoryCircular) { ScanWidget() } timeline: { ScanProvider.Entry() }
