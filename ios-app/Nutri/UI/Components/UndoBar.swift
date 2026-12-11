import SwiftUI

/// "Deleted · Undo": what has just happened and a way back. One at a time; a new one takes the place of the old one.
struct UndoNotice: Identifiable {
    /// How long it stays on the screen. A UI test needs more time to find the button.
    @MainActor static var seconds = 5.0

    let id = UUID()
    let text: String
    let undo: (() -> Void)?

    /// `text` is a ready text: "Deleted", "Logged to Lunch". Without `undo` the capsule only says what happened.
    init(_ text: String, undo: (() -> Void)? = nil) {
        self.text = text
        self.undo = undo
    }
}

extension View {
    /// Shows the notice as a capsule at the bottom, reads it aloud and takes it away after 5 seconds (10 with VoiceOver).
    /// The tabs have it already: set `AppModel.notice`. A sheet that logs or deletes something needs `sheetNotices`.
    func undoBar(_ notice: Binding<UndoNotice?>) -> some View { modifier(UndoBar(notice: notice)) }
    /// For the content of a sheet or a full-screen cover: while it is open, `AppModel.notice` is shown here and not under it.
    func sheetNotices() -> some View { modifier(SheetNotices()) }
}

private struct SheetNotices: ViewModifier {
    @Environment(AppModel.self) private var app
    @State private var id = UUID()

    func body(content: Content) -> some View {
        @Bindable var app = app
        content
            .undoBar(app.noticeHosts.last == id ? $app.notice : .constant(nil))
            .onAppear { if !app.noticeHosts.contains(id) { app.noticeHosts.append(id) } }
            .onDisappear { app.noticeHosts.removeAll { $0 == id } }
    }
}

private struct UndoBar: ViewModifier {
    @Binding var notice: UndoNotice?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) { capsule }
            .animation(Motion.of(Motion.row, reduce: reduceMotion), value: notice?.id)
            .task(id: notice?.id) { await countDown() }
    }

    @ViewBuilder
    private var capsule: some View {
        if let shown = notice {
            UndoCapsule(notice: shown) { notice = nil }
                .id(shown.id)
                .padding(.horizontal, Space.s5)
                .padding(.bottom, Space.s2)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        }
    }

    /// A sheet that closes hands its notice over to the screen under it: the words are read aloud only once.
    @MainActor private static var announced: UUID?

    private func countDown() async {
        guard let shown = notice else { return }
        if Self.announced != shown.id { AccessibilityNotification.Announcement(shown.text).post() }
        Self.announced = shown.id
        // A new notice or a closed screen cancels this one.
        do { try await Task.sleep(for: .seconds(voiceOver ? max(10, UndoNotice.seconds) : UndoNotice.seconds)) } catch { return }
        if notice?.id == shown.id { notice = nil }
    }
}

private struct UndoCapsule: View {
    let notice: UndoNotice
    let close: () -> Void

    var body: some View {
        HStack(spacing: Space.s3) {
            Text(verbatim: notice.text)
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink)
                .lineLimit(2)
            if let undo = notice.undo { button(undo) }
        }
        .padding(.leading, Space.s5)
        .padding(.trailing, notice.undo == nil ? Space.s5 : Space.s3)
        .frame(minHeight: Space.tap)
        .glassCapsule()
        .accessibilityElement(children: .contain)
    }

    private func button(_ undo: @escaping () -> Void) -> some View {
        Button {
            undo()
            close()
        } label: {
            Text("Undo")
                .font(Typo.rowSub.weight(.bold))
                .foregroundStyle(Theme.ink)
                .frame(minWidth: Space.tap, minHeight: Space.tap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("undo")
    }
}

extension View {
    /// The system's glass under something that floats over the content. Content itself is always flat.
    @ViewBuilder
    func glassCapsule() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: Capsule())
        } else {
            background(.regularMaterial, in: Capsule())
                .overlay { Capsule().strokeBorder(Theme.line, lineWidth: Rule.hair) }
        }
    }
}

private struct UndoBarPreview: View {
    @State private var notice: UndoNotice? = UndoNotice("Deleted") {}

    var body: some View {
        Button("Show") { notice = UndoNotice("Logged to Lunch") {} }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
            .undoBar($notice)
    }
}

#Preview("Undo") { UndoBarPreview() }
