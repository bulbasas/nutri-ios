import NutriKit
import SwiftUI
import UIKit

// The three things a person can always do with the account, also without the consent: take the data out, leave, erase everything.
// Rows of a `Form`: the consent screen and the profile have them.

/// Asks the server for everything it has about the person, then offers to save or send the file.
struct ExportDataRow: View {
    @Environment(AppModel.self) private var app
    @State private var file: ExportFile?
    @State private var isWorking = false

    var body: some View {
        Button { Task { await export() } } label: {
            HStack {
                Label("Export data", systemImage: "square.and.arrow.down")
                Spacer(minLength: 0)
                if isWorking { ProgressView() }
            }
        }
        .foregroundStyle(Theme.ink)
        .disabled(isWorking)
        .sheet(item: $file) { file in
            ShareSheet(url: file.url) {
                ExportFile.removeAll()
                self.file = nil
            }
            .ignoresSafeArea()
            .presentationDetents([.medium, .large])
        }
    }

    private func export() async {
        isWorking = true
        defer { isWorking = false }
        await app.attempt {
            file = try ExportFile(try await app.session.api.exportData(), date: app.today)
        }
    }
}

/// Everything the server has about the person, as a file. It is on the phone only until it has been handed over: after the share sheet, on
/// sign-out and at the next start it is removed.
struct ExportFile: Identifiable {
    private static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("export", isDirectory: true)
    let url: URL
    var id: URL { url }

    init(_ data: Data, date: DiaryDate) throws {
        Self.removeAll()
        try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        url = Self.folder.appendingPathComponent("nutri-\(date).json")
        // Readable only while the phone is unlocked.
        try data.write(to: url, options: [.atomic, .completeFileProtection])
    }
    static func removeAll() { try? FileManager.default.removeItem(at: folder) }
}

/// The share sheet of iOS. Unlike `ShareLink` it says when the file has been handed over.
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    /// Saved, sent or closed.
    let onDone: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.completionWithItemsHandler = { activity, isCompleted, _, _ in
            // Somebody who has gone back from one app may still choose another one.
            if isCompleted || activity == nil { onDone() }
        }
        return sheet
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct SignOutRow: View {
    @Environment(AppModel.self) private var app
    @State private var unsent: Int?
    @State private var isWorking = false

    var body: some View {
        Button { Task { unsent = await app.unsentChanges() } } label: { Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right") }
            .foregroundStyle(Theme.ink)
            .disabled(isWorking)
            .confirmationDialog("Sign out?", isPresented: isAsking, titleVisibility: .visible, presenting: unsent) { _ in
                Button("Sign out", role: .destructive) { leave(cleaningHealth: false) }
                if app.mayRemoveFromHealth {
                    Button("Sign out and remove the records from Health", role: .destructive) { leave(cleaningHealth: true) }
                }
            } message: { Text(verbatim: message(unsent: $0)) }
    }
    private func message(unsent count: Int) -> String {
        let diary = count > 0 ? String(localized: "\(count) changes were not sent and will be lost. The rest of the diary stays in the account.")
            : String(localized: "The diary stays in the account. It is removed from this iPhone.")
        return app.mayRemoveFromHealth ? diary + " " + String(localized: "What nutri has written to Apple Health stays there unless you remove it.") : diary
    }
    private func leave(cleaningHealth: Bool) {
        isWorking = true
        Task {
            defer { isWorking = false }
            if cleaningHealth {
                // Not out yet when it fails: later nutri would not be able to finish it.
                do { try await app.removeFromHealth() } catch { return app.reportHealth(error) }
            }
            await app.signOut()
        }
    }
    private var isAsking: Binding<Bool> { Binding(get: { unsent != nil }, set: { if !$0 { unsent = nil } }) }
}

struct DeleteAccountRow: View {
    @Environment(AppModel.self) private var app
    @State private var isAsking = false
    @State private var isWorking = false

    var body: some View {
        Button(role: .destructive) { isAsking = true } label: {
            HStack {
                Label("Delete account", systemImage: "trash")
                Spacer(minLength: 0)
                if isWorking { ProgressView() }
            }
        }
        .foregroundStyle(Theme.danger)
        .disabled(isWorking)
        .confirmationDialog("Delete account?", isPresented: $isAsking, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) { Task { await delete(cleaningHealth: false) } }
            if app.mayRemoveFromHealth {
                Button("Delete everything, also from Health", role: .destructive) { Task { await delete(cleaningHealth: true) } }
            }
        } message: {
            Text("The diary, weights, recipes and photos are erased for good, on this iPhone and on the server. This cannot be undone.")
        }
    }

    private func delete(cleaningHealth: Bool) async {
        isWorking = true
        defer { isWorking = false }
        if cleaningHealth {
            do { try await app.removeFromHealth() } catch { return app.reportHealth(error) }
        }
        await app.attempt { try await app.deleteAccount() }
    }
}
