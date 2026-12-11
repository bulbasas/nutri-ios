import NutriKit
import SwiftUI

/// Before the diary opens: three confirmations, each given by the person. Without them the data can still be taken out or erased.
/// The words are those of the site: they are what the person agrees to.
struct ConsentScreen: View {
    let me: Me
    @Environment(AppModel.self) private var app
    @State private var marks = ConsentMarks()
    @State private var failure: String?
    @State private var isWorking = false
    @State private var page: ServicePage?

    var body: some View {
        NavigationStack {
            Form {
                Section { intro }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                Section {
                    mark("I am 18 or older", $marks.adult, id: "adult")
                    mark("I accept the terms of use and the privacy policy", $marks.terms, id: "terms")
                    link("Terms of use", .terms)
                    link("Privacy policy", .privacy)
                }
                Section {
                    mark("I explicitly consent to the processing of my health data — food diary, weight, targets and food photos — to keep the diary and calculate totals. I can withdraw this consent in settings.", $marks.health, id: "health")
                }
                Section { button }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                Section {
                    ExportDataRow()
                    SignOutRow()
                    DeleteAccountRow()
                } header: {
                    Text("Without the consent")
                }
            }
            .labelStyle(RowLabelStyle())
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .tint(Theme.ink)
            // The bar keeps the text away from the clock. The title is in the form: the large one of the system has a single line.
            .navigationBarTitleDisplayMode(.inline)
        }
        .servicePage($page)
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text("Before you start")
                .font(Typo.screenTitle)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            switch ConsentReason(me.user) {
            case .first: EmptyView()
            case .newTerms: NoteBox(String(localized: "The terms have been updated. Please confirm again."))
            case .withdrawn:
                NoteBox(String(localized: "Consent to health data is withdrawn and processing has stopped. You can give consent again, export your data or delete the account."))
            }
            Text("nutri keeps your food diary, weight and targets — that is health data. To process it, we need three confirmations.")
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
        }
        .padding(.horizontal, Space.s1)
        // The row is cut to the round corners of its section.
        .padding(.vertical, Space.s4)
    }

    private func mark(_ text: LocalizedStringKey, _ isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) { Text(text).font(Typo.rowSub).foregroundStyle(Theme.ink) }
            .tint(Theme.action)
            .frame(minHeight: Space.tap)
            .accessibilityIdentifier(id)
    }
    private func link(_ title: LocalizedStringKey, _ target: ServicePage) -> some View {
        Button { page = target } label: { Label(title, systemImage: "doc.text") }
            .foregroundStyle(Theme.ink)
    }

    private var button: some View {
        VStack(spacing: Space.s3) {
            if let failure { NoteBox(failure, isWarning: true) }
            MainButton(title: "Continue", isWorking: isWorking, action: give)
                .disabled(!marks.isComplete || isWorking)
                .accessibilityIdentifier("continue")
        }
    }

    private func give() {
        failure = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do { try await app.giveConsent(marks) } catch {
                failure = ErrorText.optional(error)
                app.play(.failed)
            }
        }
    }
}

/// Why the consent is asked for.
enum ConsentReason: Hashable {
    case first
    /// It was given before; the terms have changed since.
    case newTerms
    case withdrawn

    init(_ user: UserProfile) {
        if user.healthConsentRevokedAt != nil { self = .withdrawn } else if user.termsAcceptedAt != nil { self = .newTerms } else { self = .first }
    }
}

#Preview("Consent") { ConsentScreen(me: Me(user: UserProfile(id: "1", email: "anna@example.com"))).demo(.consent) }
