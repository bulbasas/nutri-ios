import NutriKit
import SwiftUI
import WidgetKit

/// What is left today: small and medium on the Home Screen; circle, rectangle and line on the Lock Screen.
struct DiaryWidget: Widget {
    static let kind = "lt.impulsera.nutri.day"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: DiaryProvider()) { entry in
            DiaryWidgetView(face: entry.face)
        }
        .configurationDisplayName("What is left today")
        .description("Calories of today against your target.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct DiaryEntryMoment: TimelineEntry {
    var date: Date
    var face: DiaryFace
}

/// Reads the file the app has left in the App Group. Never asks the network.
struct DiaryProvider: TimelineProvider {
    func placeholder(in context: Context) -> DiaryEntryMoment { DiaryEntryMoment(date: Date(), face: .sample) }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (DiaryEntryMoment) -> Void) {
        let now = Date()
        // The gallery shows an example; a person's own day would look like an empty widget before the first entry.
        completion(DiaryEntryMoment(date: now, face: context.isPreview ? .sample : DiaryFace(StorageFolders.snapshots()?.load(), at: now)))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<DiaryEntryMoment>) -> Void) {
        let now = Date(), snapshot = StorageFolders.snapshots()?.load()
        let entries = DiaryFace.timeline(snapshot, from: now).map { DiaryEntryMoment(date: $0.date, face: $0.face) }
        completion(Timeline(entries: entries, policy: DiaryFace.nextLook(snapshot, from: now).map { .after($0) } ?? .never))
    }
}

struct DiaryWidgetView: View {
    let face: DiaryFace
    @Environment(\.widgetFamily) private var family
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        content
            // Reads what the eyes see: nothing while iOS hides the numbers.
            .accessibilityElement(children: family == .systemMedium ? .contain : .ignore)
            .accessibilityLabel(Text(verbatim: family == .systemMedium ? "nutri" : face.spoken(isHidden: isHidden)))
            .widgetURL(Route.diary(nil).url)
            .containerBackground(for: .widget) { isOnLockScreen ? Color.clear : Theme.surface }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular: CircleDay(face: face, isHidden: isHidden)
        case .accessoryRectangular: RectangleDay(face: face, isHidden: isHidden)
        case .accessoryInline: InlineDay(face: face)
        case .systemMedium: MediumDay(face: face, isHidden: isHidden)
        default: SmallDay(face: face, isHidden: isHidden)
        }
    }
    /// Locked, and the person does not want data there; or the grey placeholder. iOS covers the texts by itself, drawings are ours to hide.
    private var isHidden: Bool { !redactionReasons.isEmpty }
    private var isOnLockScreen: Bool { [.accessoryCircular, .accessoryRectangular, .accessoryInline].contains(family) }
}

#Preview("Small", as: .systemSmall) { DiaryWidget() } timeline: {
    DiaryEntryMoment(date: .now, face: .sample)
    DiaryEntryMoment(date: .now, face: .newDay(goalKcal: 2300))
    DiaryEntryMoment(date: .now, face: .none)
}
#Preview("Medium", as: .systemMedium) { DiaryWidget() } timeline: {
    DiaryEntryMoment(date: .now, face: .sample)
    DiaryEntryMoment(date: .now, face: .newDay(goalKcal: nil))
    DiaryEntryMoment(date: .now, face: .none)
}
#Preview("Circle", as: .accessoryCircular) { DiaryWidget() } timeline: {
    DiaryEntryMoment(date: .now, face: .sample)
    DiaryEntryMoment(date: .now, face: .none)
}
#Preview("Rectangle", as: .accessoryRectangular) { DiaryWidget() } timeline: {
    DiaryEntryMoment(date: .now, face: .sample)
    DiaryEntryMoment(date: .now, face: .newDay(goalKcal: 2300))
}
#Preview("Line", as: .accessoryInline) { DiaryWidget() } timeline: {
    DiaryEntryMoment(date: .now, face: .sample)
}
