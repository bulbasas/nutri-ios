import NutriKit
import SwiftUI

enum ProfileHealthText {
    static func failure(_ error: any Error) -> String? {
        guard let failure = error as? HealthFailure else { return ErrorText.optional(error) }
        return text(failure)
    }
    static func text(_ failure: HealthFailure) -> String {
        switch failure {
        case .notAvailable: String(localized: "Apple Health is not available on this device.")
        case .notAllowed: String(localized: "Access is closed. Open Health, then your picture, Apps, nutri.")
        case .locked: String(localized: "Health is closed while the iPhone is locked. nutri will try again later.")
        }
    }
}

/// "Apple Health": every direction has its own switch and all are off at first. iOS asks when a switch is turned on.
struct ProfileHealthScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @State private var isWorking = false
    /// The person said no to iOS: only Health itself can change it.
    @State private var isDenied = false
    @State private var failure: String?
    @State private var activity: HealthActivity?
    @State private var isAskingRemoval = false

    private var health: AppSettings.HealthSettings { app.settings.health }

    var body: some View {
        Form {
            if !app.platform.health.isAvailable {
                Text("Apple Health is not available on this device.")
            } else {
                Section { Text("nutri can write food and weight to Apple Health and read weight and activity from it. Nothing is read or written until you turn it on.") }
                if isDenied || app.healthFailure == .notAllowed { denied }
                write
                readWeight
                readSteps
                removal
            }
        }
        .foregroundStyle(Theme.ink)
        .profileForm("Apple Health")
        .disabled(isWorking)
        .task(id: health.readsActivity) { await readActivity() }
    }

    private var denied: some View {
        Section {
            Text("Access is closed. Open Health, then your picture, Apps, nutri.")
            Button("Open Health") { openURL(SystemLinks.healthApp) }
        }
    }

    private var write: some View {
        Section {
            Toggle("Food and nutrients", isOn: binding(health.writesFood) { on in note(try await app.writeFoodToHealth(on), on) })
            Toggle("Weight", isOn: binding(health.writesWeight) { on in note(try await app.writeWeightToHealth(on), on) })
        } header: {
            Text("Write to Health")
        } footer: {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text("Food is written from the day you turn this on. Unknown values are not written. Carbs are written without fibre.")
                if let writeFailure { Text(verbatim: writeFailure).foregroundStyle(Theme.over) }
            }
        }
    }
    /// `.notAllowed` has its own section above.
    private var writeFailure: String? {
        if let failure { return failure }
        guard let last = app.healthFailure, last != .notAllowed else { return nil }
        return ProfileHealthText.text(last)
    }

    private var readWeight: some View {
        Section {
            Toggle("Weight", isOn: binding(health.readsWeight) { try await app.readFromHealth(.weight, $0) })
            if health.readsWeight {
                Toggle("Add weight to the nutri diary", isOn: Binding(get: { health.addsWeightToDiary }, set: { app.addHealthWeightsToDiary($0) }))
                    .padding(.leading, Space.s4)
            }
        } header: {
            Text("Read from Health")
        } footer: {
            if health.readsWeight {
                Text("Weight from Health will be kept on the nutri server with your diary. An AI you connected will see it too.")
            } else {
                Text("The weight is shown in Progress and stays on this iPhone.")
            }
        }
    }
    private var readSteps: some View {
        Section {
            Toggle("Steps and active energy", isOn: binding(health.readsActivity) { try await app.readFromHealth(.activity, $0) })
            if health.readsActivity { today }
        } footer: {
            Text("Steps stay on this iPhone. Active energy goes to the server only when “Count activity” is on in Daily targets: then it is added to the day’s target. An AI you connected will see it too.")
        }
    }
    /// iOS does not tell whether reading is allowed: without data there is only "no data".
    @ViewBuilder
    private var today: some View {
        if let activity, !activity.isEmpty {
            LabeledContent("Steps today", value: NumberText.app(activity.steps.map(Double.init)))
            LabeledContent("Active energy today", value: activity.activeKcal.map { NumberText.app($0) + "\u{A0}" + Wording.kcal } ?? NumberText.app(nil))
        } else {
            Text("No data for today").foregroundStyle(Theme.ink2)
        }
    }

    private var removal: some View {
        Section {
            Button("Remove what nutri has written to Health", role: .destructive) { isAskingRemoval = true }
                .foregroundStyle(Theme.danger)
                .confirmationDialog("Remove the food and weight of nutri from Health?", isPresented: $isAskingRemoval, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) { Task { await run(remove) } }
                } message: { Text("The diary in nutri stays. Writing to Health will be turned off.") }
        }
    }

    private func remove() async throws {
        try await app.removeFromHealth()
        app.notice = UndoNotice(String(localized: "Removed from Apple Health."))
    }

    private func binding(_ value: Bool, _ change: @escaping (Bool) async throws -> Void) -> Binding<Bool> {
        Binding(get: { value }, set: { on in Task { await run { try await change(on) } } })
    }
    private func run(_ work: () async throws -> Void) async {
        isWorking = true
        failure = nil
        defer { isWorking = false }
        do { try await work() } catch {
            if error as? HealthFailure == .notAllowed { isDenied = true } else { failure = ProfileHealthText.failure(error) }
        }
    }
    private func note(_ access: HealthWriteAccess, _ on: Bool) { isDenied = on && access == .denied }
    private func readActivity() async {
        activity = health.readsActivity ? try? await app.platform.health.activity(on: app.today, in: app.clock.timeZone) : nil
    }
}

#Preview("Apple Health") { NavigationStack { ProfileHealthScreen() }.demo() }
