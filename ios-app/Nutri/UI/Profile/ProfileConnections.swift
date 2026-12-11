import NutriKit
import SwiftUI
import UIKit

/// "AI connections": the address for Claude or ChatGPT, who is connected, how to disconnect, and what they have done.
struct ProfileConnectionsScreen: View {
    @Environment(AppModel.self) private var app
    @State private var connections: [AIConnection]?
    @State private var failure: String?
    @State private var asked: AIConnection?
    @State private var isHelpOpen = false
    @State private var isCopied = false

    var body: some View {
        Form {
            Section {
                Text("Claude, ChatGPT and other AIs can read and keep your diary. What they log is marked with ◆.")
            } header: {
                LargePicture(picture: .aiNote).frame(maxWidth: .infinity).padding(.bottom, Space.s2)
            }
            if let address = app.config?.mcpURL, !address.isEmpty { server(address) }
            list
            rights
            Section {
                NavigationLink { ProfileAuditScreen() } label: { Text("AI activity log") }
            }
        }
        .foregroundStyle(Theme.ink)
        .profileForm("AI connections")
        .refreshable { await load() }
        .task { await load() }
        .confirmationDialog("Disconnect this AI?", isPresented: isAsking, titleVisibility: .visible, presenting: asked) { connection in
            Button("Disconnect", role: .destructive) { Task { await revoke(connection) } }
        } message: { connection in
            Text("\(connection.name) will lose access to the diary. What it has logged stays.")
        }
    }
    private var isAsking: Binding<Bool> { Binding(get: { asked != nil }, set: { if !$0 { asked = nil } }) }

    private func server(_ address: String) -> some View {
        Section {
            Text(verbatim: address).font(Typo.rowSub).textSelection(.enabled)
            Button(isCopied ? "Copied" : "Copy the address") {
                UIPasteboard.general.string = address
                isCopied = true
                app.play(.saved)
            }
            DisclosureGroup(isExpanded: $isHelpOpen) {
                Text("Claude: Settings → Connectors → Add custom connector, paste the address.")
                Text("ChatGPT: Settings → Apps & Connectors → developer mode → create.")
                Text("Then sign in to nutri on the page that opens and confirm the access.")
            } label: { Text("How to connect") }
                .tint(Theme.ink)
        } header: { Text("MCP server address") }
    }

    private var list: some View {
        Section {
            if let connections {
                if connections.isEmpty { Text("No connections").foregroundStyle(Theme.ink2) }
                ForEach(connections) { connection in
                    ConnectionRow(connection: connection, zone: app.clock.timeZone) { asked = connection }
                        .swipeActions { Button("Disconnect", role: .destructive) { asked = connection } }
                }
            } else if let failure {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: failure).foregroundStyle(Theme.ink2)
                    Button("Retry") { Task { await load() } }.buttonStyle(.capsule(.field))
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        } header: { Text("Connected") }
    }

    /// What is agreed to on the page of the connection.
    private var rights: some View {
        Section {
            Text("Read the diary, foods, recipes, targets, weight and activity; see the language and time zone")
            Text("Log and change food, recipes, targets and weight")
        } header: { Text("What a connected AI can do") }
            .font(Typo.rowSub)
            .foregroundStyle(Theme.ink2)
    }

    private func load() async {
        do {
            let found = try await app.session.api.connections()
            connections = found
            failure = nil
            if found.isEmpty { isHelpOpen = true }
        } catch { failure = ErrorText.optional(error) ?? failure }
    }
    private func revoke(_ connection: AIConnection) async {
        guard await app.attempt({ try await app.session.api.revokeConnection(id: connection.id) }) else { return }
        connections?.removeAll { $0.id == connection.id }
        app.play(.deleted)
    }
}

private struct ConnectionRow: View {
    let connection: AIConnection
    let zone: TimeZone
    let disconnect: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s3) {
                words
                Spacer(minLength: Space.s3)
                button
            }
            VStack(alignment: .leading, spacing: 0) {
                words
                button
            }
        }
    }
    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: connection.name).font(Typo.rowTitle)
            Text(connection.canWrite ? "Reading and writing" : "Reading only").font(Typo.rowSub).foregroundStyle(Theme.ink2)
            lastUsed.font(Typo.micro).foregroundStyle(Theme.ink2)
        }
        .accessibilityElement(children: .combine)
    }
    private var lastUsed: Text {
        guard let used = connection.lastUsedAt else { return Text("Not used yet") }
        return Text("Last used: \(ProfileDate.moment(used, in: zone))")
    }
    private var button: some View {
        Button(action: disconnect) {
            Text("Disconnect")
                .font(Typo.rowSub.weight(.semibold))
                .foregroundStyle(Theme.danger)
                .frame(minHeight: Space.tap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel(Text("Disconnect \(connection.name)"))
    }
}

/// What the connected AIs have changed, the newest first.
private struct ProfileAuditScreen: View {
    @Environment(AppModel.self) private var app
    @State private var actions: [AuditAction]?
    @State private var failure: String?

    var body: some View {
        content
            .background(Theme.bg)
            .navigationTitle("AI activity log")
            .navigationBarTitleDisplayMode(.inline)
            .task { await load() }
    }
    @ViewBuilder
    private var content: some View {
        if let actions {
            if actions.isEmpty {
                EmptyState("Nothing here yet", systemImage: "list.bullet", text: "Here you will see what a connected AI logs, changes or deletes.")
            } else {
                List(actions) { action in
                    row(action)
                        .hairline(action.id != actions.first?.id)
                        .journalRow()
                }
                .listStyle(.plain)
            }
        } else if let failure {
            LoadFailure(reason: failure) { Task { await load() } }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    private func row(_ action: AuditAction) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: action.title).font(Typo.rowTitle).foregroundStyle(Theme.ink)
            Text(verbatim: details(action)).font(Typo.micro).foregroundStyle(Theme.ink2)
        }
        .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
    private func details(_ action: AuditAction) -> String {
        let who = action.connection ?? "nutri"
        return [who, action.at.map { ProfileDate.moment($0, in: app.clock.timeZone) }].compactMap { $0 }.joined(separator: " · ")
    }
    private func load() async {
        do {
            actions = try await app.session.api.auditLog()
            failure = nil
        } catch { failure = ErrorText.optional(error) ?? failure }
    }
}

#Preview("AI connections") { NavigationStack { ProfileConnectionsScreen() }.demo() }
