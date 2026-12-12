import SwiftUI

/// A note in the flow of the screen: something to know or to check. When a whole screen has failed, use `LoadFailure`.
///
///     NoteBox(String(localized: "The terms have been updated. Please confirm again."))
///     NoteBox(reason, isWarning: true, actionTitle: "Retry") { ... }
///     NoteBox(offer, actionTitle: "Move") { ... } onHide: { ... }
///     NoteBox(hint, onHide: { ... })                                  // only "Hide"
struct NoteBox: View {
    private let text: String
    private let isWarning: Bool
    private let actionTitle: LocalizedStringKey?
    private let action: () -> Void
    private let onHide: (() -> Void)?

    /// `text` is a ready text: `String(localized:)`, `ErrorText`.
    init(_ text: String, isWarning: Bool = false, actionTitle: LocalizedStringKey? = nil, action: @escaping () -> Void = {}) {
        self.text = text
        self.isWarning = isWarning
        self.actionTitle = actionTitle
        self.action = action
        onHide = nil
    }
    /// An offer: with a second button, "Hide".
    init(_ text: String, actionTitle: LocalizedStringKey, action: @escaping () -> Void, onHide: @escaping () -> Void) {
        self.text = text
        isWarning = false
        self.actionTitle = actionTitle
        self.action = action
        self.onHide = onHide
    }
    /// A hint to read once: its only button is "Hide".
    init(_ text: String, onHide: @escaping () -> Void) {
        self.text = text
        isWarning = false
        actionTitle = nil
        action = {}
        self.onHide = onHide
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            if isWarning {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Theme.over)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if actionTitle != nil || onHide != nil {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Space.s5) { buttons }
                        VStack(alignment: .leading, spacing: 0) { buttons }
                    }
                }
            }
        }
        .font(Typo.rowSub)
        .foregroundStyle(Theme.ink)
        .padding(Space.s3)
        .background(Theme.note, in: RoundedRectangle(cornerRadius: Radius.r2, style: .continuous))
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var buttons: some View {
        if let actionTitle { button(actionTitle, action) }
        if let onHide { button("Hide", onHide) }
    }
    private func button(_ title: LocalizedStringKey, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .underline()
                .font(Typo.rowSub.weight(.semibold))
                .frame(minHeight: Space.tap, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Nothing is here yet, or there is no access: one sentence and at most one button.
///
///     EmptyState("No recipes yet", systemImage: "frying.pan", text: "Create the first one.", actionTitle: "New recipe") { ... }
///     EmptyState("No recipes yet", systemImage: "frying.pan", picture: .recipes)     // a drawing in place of the symbol
struct EmptyState: View {
    private let title: LocalizedStringKey
    private let systemImage: String
    private let picture: Picture?
    private let text: LocalizedStringKey?
    private let actionTitle: LocalizedStringKey?
    private let action: () -> Void

    init(_ title: LocalizedStringKey, systemImage: String, picture: Picture? = nil, text: LocalizedStringKey? = nil, actionTitle: LocalizedStringKey? = nil,
         action: @escaping () -> Void = {}) {
        self.title = title
        self.systemImage = systemImage
        self.picture = picture
        self.text = text
        self.actionTitle = actionTitle
        self.action = action
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title)
            } icon: {
                if let picture { LargePicture(picture: picture) } else { Image(systemName: systemImage) }
            }
        } description: {
            if let text { Text(text) }
        } actions: {
            if let actionTitle {
                Button(actionTitle, action: action).buttonStyle(.capsule)
            }
        }
    }
}

/// A screen that could not be loaded and has nothing saved to show. `reason` comes from `ErrorText`.
struct LoadFailure: View {
    private let title: LocalizedStringKey
    private let reason: String?
    private let retry: () -> Void

    init(_ title: LocalizedStringKey = "Could not load", reason: String? = nil, retry: @escaping () -> Void) {
        self.title = title
        self.reason = reason
        self.retry = retry
    }

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "wifi.exclamationmark")
        } description: {
            if let reason { Text(verbatim: reason) }
        } actions: {
            Button("Retry", action: retry).buttonStyle(.capsule)
        }
    }
}

#Preview("Notes") {
    VStack(spacing: Space.s4) {
        NoteBox("The terms have been updated. Please confirm again.")
        NoteBox("The daily limit of entries is reached.", isWarning: true, actionTitle: "Retry") {}
        NoteBox("The diary follows the time in Vilnius, this iPhone the time in Tokyo.", actionTitle: "Use the time of this iPhone") {} onHide: {}
    }
    .padding(Space.s5)
    .background(Theme.bg)
}
#Preview("Empty") {
    EmptyState("No recipes yet", systemImage: "frying.pan", picture: .recipes, text: "Create the first one.", actionTitle: "New recipe") {}
        .background(Theme.bg)
}
#Preview("Could not load") {
    LoadFailure(reason: "No connection.") {}
        .background(Theme.bg)
}
