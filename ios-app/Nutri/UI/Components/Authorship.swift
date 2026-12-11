import NutriKit
import SwiftUI

/// Who wrote an entry or a recipe when it was not the person: the name of the AI connection and the time, as far as they are known.
/// The person's own entries carry nothing: that is the usual case.
struct Authorship: Hashable, Sendable {
    /// "Claude"; nil when the server did not say which connection it was.
    var name: String?
    /// "13:12"; nil when it is not known or was on another day than the one of the entry.
    var time: String?

    /// "logged by Claude at 13:12". The sign ◆ is drawn by `AuthorLabel`.
    var text: String {
        let who = name ?? String(localized: "AI")
        guard let time else { return String(localized: "logged by \(who)") }
        return String(localized: "logged by \(who) at \(time)")
    }
}

extension Authorship {
    /// nil: the person wrote the entry.
    init?(_ entry: DiaryEntry, in timeZone: TimeZone = .current) {
        guard entry.isByAI else { return nil }
        // The server says "AI" when the connection is gone: then in the person's language.
        name = entry.loggedBy == "AI" ? nil : entry.loggedBy
        if let moment = entry.createdAt, DiaryDate(moment, in: timeZone) == entry.date {
            time = moment.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: timeZone))
        }
    }
}

/// "◆ logged by Claude at 13:12" in the second ink.
struct AuthorLabel: View {
    let author: Authorship
    /// Quiet words after the signature: "estimate".
    var detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            Text(verbatim: Mark.ai.rawValue + "\u{A0}" + author.text)
                .foregroundStyle(Theme.ai)
            if let detail {
                Text(verbatim: "· " + detail)
                    .foregroundStyle(Theme.ink2)
            }
        }
        .font(Typo.caption)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [author.text, detail].compactMap { $0 }.joined(separator: ", ")))
    }
}

/// The blue line at the left edge of what the AI wrote. It stands in the margin of the screen, so the rows keep their place.
/// On a new entry it appears slowly, once.
private struct AuthorMark: ViewModifier {
    let isShown: Bool
    let isNew: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
    @State private var hasAppeared = false

    func body(content: Content) -> some View {
        content.overlay(alignment: .leading) {
            if isShown {
                line
                    .frame(width: 2.5)
                    .offset(x: -Space.s3)
                    .opacity(isNew && !hasAppeared ? 0 : 1)
                    .onAppear { appear() }
                    .accessibilityHidden(true)
            }
        }
    }

    private var line: some View {
        let dash: [CGFloat] = withoutColor ? [6, 4] : []
        return VerticalLine().stroke(Theme.ai, style: StrokeStyle(lineWidth: 2.5, dash: dash))
    }
    private func appear() {
        guard isNew, !hasAppeared else { return }
        withAnimation(Motion.of(Motion.aiMark, reduce: reduceMotion)) { hasAppeared = true }
    }
}

private struct VerticalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}

extension View {
    /// The blue line of the AI in the left margin. Rows that follow each other give one unbroken line.
    func authorMark(_ isShown: Bool = true, isNew: Bool = false) -> some View {
        modifier(AuthorMark(isShown: isShown, isNew: isNew))
    }
}

#Preview("Written by the AI") {
    VStack(alignment: .leading, spacing: Space.s5) {
        AuthorLabel(author: Authorship(name: "Claude", time: "13:12"), detail: "estimate").authorMark(isNew: true)
        AuthorLabel(author: Authorship(name: "ChatGPT")).authorMark()
        AuthorLabel(author: Authorship()).authorMark()
    }
    .padding(Space.s5)
    .background(Theme.bg)
}
