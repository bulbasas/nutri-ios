import SwiftUI

/// The card that the numbers of a screen lie on: the surface, round corners, a soft shadow in the light theme. In the dark one the lighter
/// surface is enough.
///
///     MacroBars(values: values).card()
///
/// In a `List` every row has its own piece of the card behind it, so the rows keep their swipes and menus:
///
///     EntryRow(content).listRowBackground(CardPiece(isFirst: false, isLast: true))
struct CardPiece: View {
    var isFirst = true
    var isLast = true
    @Environment(\.colorScheme) private var colorScheme

    /// Further than the shadow goes.
    private static let reach: CGFloat = 30

    var body: some View {
        let top = isFirst ? Radius.card : 0, bottom = isLast ? Radius.card : 0
        UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top)
            .fill(Theme.surface)
            .shadow(color: shadow, radius: 9, x: 0, y: 6)
            // A piece goes on behind its neighbours and is cut at the border: so the shadow at the sides has no gaps and no seams.
            .padding(.top, isFirst ? 0 : -Self.reach)
            .padding(.bottom, isLast ? 0 : -Self.reach)
            .mask {
                Rectangle()
                    .padding(.horizontal, -Self.reach)
                    .padding(.top, isFirst ? -Self.reach : 0)
                    .padding(.bottom, isLast ? -Self.reach : 0)
            }
            .accessibilityHidden(true)
    }

    private var shadow: Color { colorScheme == .dark ? .clear : Theme.ink.opacity(0.07) }
}

extension View {
    /// Puts the view on a card of its own, as wide as there is room.
    func card() -> some View {
        padding(Space.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { CardPiece() }
    }
}

#Preview("Cards") {
    VStack(spacing: Space.s4) {
        Text(verbatim: "One card").card()
        VStack(spacing: 0) {
            Text(verbatim: "First row").padding(Space.s4).frame(maxWidth: .infinity).background { CardPiece(isLast: false) }
            Text(verbatim: "Second row").padding(Space.s4).frame(maxWidth: .infinity).background { CardPiece(isFirst: false, isLast: false) }
            Text(verbatim: "Last row").padding(Space.s4).frame(maxWidth: .infinity).background { CardPiece(isFirst: false) }
        }
    }
    .padding(Space.s5)
    .background(Theme.bg)
}
