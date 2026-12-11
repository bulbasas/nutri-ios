import NutriKit
import SwiftUI

/// An empty day: instead of four empty meals, one card with the ways to begin. The most likely one for this hour comes first. Rows of the `List`.
struct StartDayRows: View {
    /// What was eaten the day before at this hour; nil: nothing.
    let offer: RepeatOffer?
    let isToday: Bool
    let repeatMeal: (RepeatOffer) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        SectionHeader(String(localized: "Start the day"), picture: .emptyPlate).cardRow(isFirst: true)
        if let offer {
            RepeatRow(offer: offer, title: isToday ? "\(offer.meal.title) like yesterday" : "\(offer.meal.title) like the day before") { repeatMeal(offer) }
                .cardRow()
        }
        StartRow("Find a product", systemImage: "magnifyingglass") { app.openAdd() }
            .accessibilityIdentifier("find")
            .hairline(offer != nil)
            .cardRow()
        StartRow("Scan a barcode", systemImage: "barcode.viewfinder") { app.openAdd(action: .scan) }
            .hairline()
            .cardRow()
        StartRow("Write it in words", text: "“Two eggs, toast and coffee”. The iPhone reads it, the foods come from the nutri database.",
                 systemImage: "text.bubble") { app.openAdd(action: .phrase()) }
            .hairline()
            .cardRow(isLast: !offersAI)
        if offersAI {
            ConnectAIRow { app.openProfile(.connections) }
                .cardRow(isLast: true)
        }
    }
    /// Only for those who have no AI connected, and only when the server has said so.
    private var offersAI: Bool { app.hasAIConnection == false }
}

private struct StartRow: View {
    private let title: LocalizedStringKey
    private let text: LocalizedStringKey?
    private let systemImage: String
    private let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    init(_ title: LocalizedStringKey, text: LocalizedStringKey? = nil, systemImage: String, action: @escaping () -> Void) {
        self.title = title
        self.text = text
        self.systemImage = systemImage
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: Space.s3) {
                Image(systemName: systemImage)
                    .font(Typo.rowTitle)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Typo.rowTitle)
                    if let text { Text(text).font(Typo.rowSub).foregroundStyle(Theme.ink2) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Theme.ink)
            .padding(.vertical, Space.s2)
            .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
    }
}

/// "◆ Your AI can keep the diary too". In the second ink, with its line in the margin.
private struct ConnectAIRow: View {
    let connect: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: Mark.ai.rawValue + "\u{A0}" + String(localized: "Your AI can keep the diary too"))
                .font(Typo.caption)
                .foregroundStyle(Theme.ai)
                .accessibilityLabel(Text("Your AI can keep the diary too"))
            Text("Tell Claude or ChatGPT “log my lunch”, and the entry appears here with a blue mark.")
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
            Button("Connect", action: connect).buttonStyle(.capsule(.field))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Space.s3)
        .authorMark()
    }
}
