import NutriKit
import SwiftUI

/// The other ways to log.
enum AddTool: CaseIterable, Identifiable {
    case scanner, label, phrase, quick, ownFood
    var id: Self { self }

    var title: String {
        switch self {
        case .scanner: String(localized: "Scanner")
        case .label: String(localized: "Label")
        case .phrase: String(localized: "In words")
        case .quick: String(localized: "Quick")
        case .ownFood: String(localized: "Own food")
        }
    }
    /// VoiceOver says more than the tile has room for.
    var spoken: String {
        switch self {
        case .scanner: String(localized: "Scan a barcode")
        case .label: String(localized: "Photograph the label")
        case .phrase: String(localized: "Describe the meal in words")
        case .quick: String(localized: "Quick entry: only calories")
        case .ownFood: String(localized: "Create your own food")
        }
    }
    var systemImage: String {
        switch self {
        case .scanner: "barcode.viewfinder"
        case .label: "doc.text.viewfinder"
        case .phrase: "text.bubble"
        case .quick: "bolt"
        case .ownFood: "square.and.pencil"
        }
    }
    var place: AddPlace {
        switch self {
        case .scanner: .scanner
        case .label: .label(barcode: nil)
        case .phrase: .phrase("")
        case .quick: .quick(name: "")
        case .ownFood: .ownFood(FoodDraft())
        }
    }
}

/// The tiles: in one row, or in two columns with large text.
struct AddTools: View {
    let action: (AddTool) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize <= .xLarge {
            HStack(spacing: Space.s2) { tiles }
                .fixedSize(horizontal: false, vertical: true)
        } else {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Space.s2), GridItem(.flexible())], spacing: Space.s2) { tiles }
        }
    }
    private var tiles: some View {
        ForEach(AddTool.allCases) { tool in
            Button { action(tool) } label: { AddTile(tool: tool) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: tool.spoken))
        }
    }
}

private struct AddTile: View {
    let tool: AddTool
    @ScaledMetric(relativeTo: .caption) private var iconHeight: CGFloat = 22

    var body: some View {
        VStack(spacing: Space.s1) {
            Image(systemName: tool.systemImage)
                .font(Typo.rowTitle)
                .frame(height: iconHeight)
            Text(verbatim: tool.title)
                .font(Typo.micro.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, Space.s1)
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, minHeight: Space.row, maxHeight: .infinity)
        .background(Theme.field, in: RoundedRectangle(cornerRadius: Radius.r3, style: .continuous))
        .contentShape(Rectangle())
    }
}
