#if DEBUG
import SwiftUI

/// The widgets in their real sizes on one page, for a screenshot: a script cannot put them on the Home Screen of a simulator.
/// The same views as in the widgets; the glass, the tint and the place on the screen are iOS's own and are not here.
struct WidgetsGallery: View {
    /// Of an iPhone 393 points wide.
    private enum Size {
        static let small = CGSize(width: 158, height: 158)
        static let medium = CGSize(width: 338, height: 158)
        static let circle = CGSize(width: 72, height: 72)
        static let rectangle = CGSize(width: 160, height: 72)
        static let corner: CGFloat = 24
    }
    private let face = DiaryFace.sample

    var body: some View {
        ScrollView {
            VStack(spacing: Space.s6) {
                homeScreen
                lockScreen
            }
            .padding(.vertical, Space.s8)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Theme.field)
    }

    private var homeScreen: some View {
        VStack(alignment: .leading, spacing: Space.s5) {
            tile(Size.small) { SmallDay(face: face, isHidden: false) }
            tile(Size.medium) { MediumDay(face: face, isHidden: false) }
        }
    }
    private func tile(_ size: CGSize, @ViewBuilder _ content: () -> some View) -> some View {
        content()
            .padding(Space.s4)
            .frame(width: size.width, height: size.height)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Size.corner, style: .continuous))
    }

    /// White on dark, as over a photo.
    private var lockScreen: some View {
        VStack(spacing: Space.s4) {
            InlineDay(face: face).font(Typo.rowTitle)
            HStack(spacing: Space.s4) {
                CircleDay(face: face, isHidden: false).frame(width: Size.circle.width, height: Size.circle.height)
                RectangleDay(face: face, isHidden: false).frame(width: Size.rectangle.width, height: Size.rectangle.height)
            }
        }
        .foregroundStyle(Theme.ink)
        .tint(Theme.ink)
        .frame(width: Size.medium.width, height: Size.medium.height)
        .background(Theme.bg, in: RoundedRectangle(cornerRadius: Size.corner, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

#Preview("Widgets") { WidgetsGallery() }
#endif
