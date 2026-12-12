// What "≈", "≥" and "≤" mean, said where they stand: a tap on a sign opens a small bubble next to it, and the first day a sign is on the
// page of a day, one line under the head says it once (MarksHint). The same words as on the site.
import NutriKit
import SwiftUI

extension Mark {
    /// One or two sentences for the bubble of a tap. nil: "—" and "◆" say themselves.
    var explanation: String? {
        switch self {
        case .estimate: String(localized: "≈ means about: it is an estimate, not a number from a table or a label.")
        case .atLeast: String(localized: "≥ means at least: some of the food does not know this value, so there is this much or more.")
        case .atMost: String(localized: "≤ means at most: some of the food does not know its calories, so this much or less is left.")
        case .unknown, .ai: nil
        }
    }
}

extension View {
    /// The sign of `MarkedText`: a tap on it explains it. Inside a button only the sign explains; the rest of the button works as before.
    func markTap(_ mark: Mark) -> some View { modifier(MarkHelp(mark: mark)) }
}

private struct MarkHelp: ViewModifier {
    let mark: Mark
    @State private var isShown = false

    @ViewBuilder
    func body(content: Content) -> some View {
        if let text = mark.explanation {
            content
                // A finger is wider than the sign; the room around it does not move anything.
                .padding(Space.s2)
                .contentShape(Rectangle())
                .padding(-Space.s2)
                .onTapGesture { isShown = true }
                .popover(isPresented: $isShown) {
                    Text(verbatim: text)
                        .font(Typo.rowSub)
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 260, alignment: .leading)
                        .padding(Space.s4)
                        // A bubble next to the sign on the iPhone too, not a sheet over the screen.
                        .presentationCompactAdaptation(.popover)
                }
        } else {
            content
        }
    }
}

/// The line under the head of the day: what "≥" and "≈" mean, with "Hide". See `AppModel.offersMarksHint`.
struct MarksHint: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        NoteBox(String(localized: "≥ means at least: some of the food does not know the value. ≈ means about. Tap a sign to read more."),
                onHide: { app.closeMarksHint() })
            .onAppear { app.sawMarksHint() }
    }
}

#Preview("Signs") {
    VStack(alignment: .leading, spacing: Space.s4) {
        MarkedText(NumberText.app.marked(620, .atMost), .hero)
        MarkedText(NumberText.app.marked(766, .estimate), .l)
        MarkedText(NumberText.app.marked(72, .atLeast), .m)
        MarksHint()
    }
    .padding(Space.s5)
    .background(Theme.bg)
    .demo()
}
