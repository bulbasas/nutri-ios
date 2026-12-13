import NutriKit
import SwiftUI

/// "Profile": the targets, the person, Apple Health, reminders, the AI, the data and the account.
struct ProfileSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var page: ServicePage?
    /// The page another screen has asked for: "Set a target", "Connect".
    @State private var opened: ProfilePage?

    var body: some View {
        NavigationStack {
            Form {
                if let me = app.me { head(me) }
                diary
                connections
                data
                account
                about
            }
            .profileForm("Profile")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .navigationDestination(item: $opened) { page in
                switch page {
                case .targets: ProfileGoalsScreen()
                case .person: ProfilePersonScreen()
                case .connections: ProfileConnectionsScreen()
                case .health: ProfileHealthScreen()
                case .signIn: ProfileSignInScreen()
                case .deletion: ProfileDeletionScreen()
                }
            }
        }
        .onChange(of: app.router.profilePage, initial: true) { _, page in
            guard let page else { return }
            app.router.profilePage = nil
            opened = page
        }
        .servicePage($page)
        .task { await app.refreshAccount() }
    }

    private func head(_ me: Me) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: me.user.email).font(Typo.rowTitle.weight(.semibold)).foregroundStyle(Theme.ink)
                Text("Sign-in: \(SignInWays(me).names)").font(Typo.rowSub).foregroundStyle(Theme.ink2)
            }
            .frame(minHeight: Space.row, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private var diary: some View {
        Section {
            NavigationLink { ProfileGoalsScreen() } label: {
                ValueLabel("Daily targets", systemImage: "target") { Text(verbatim: goal) }
            }
            NavigationLink { ProfilePersonScreen() } label: { Label("About you", systemImage: "person") }
            Button { openURL(SystemLinks.appSettings) } label: {
                ValueLabel("Language", systemImage: "globe") { Text(verbatim: languageName) }
            }
            .accessibilityHint(Text("Opens Settings"))
            appearance
        }
        .foregroundStyle(Theme.ink)
    }
    @ViewBuilder
    private var appearance: some View {
        @Bindable var settings = app.settings
        let choices = ForEach(AppSettings.Appearance.allCases, id: \.self) { Text(verbatim: $0.title).tag($0) }
        if typeSize.isAccessibilitySize {
            // The system's own button of a picker says it is one line high when its text takes two: the row was cut at the top.
            ValueLabel("Appearance", systemImage: "circle.lefthalf.filled") {
                Menu {
                    Picker("Appearance", selection: $settings.appearance) { choices }.pickerStyle(.inline)
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                        Text(verbatim: settings.appearance.title).multilineTextAlignment(.leading)
                        Image(systemName: "chevron.up.chevron.down").imageScale(.small)
                    }
                    .foregroundStyle(Theme.ink2)
                }
                .accessibilityLabel(Text("Appearance"))
                .accessibilityValue(Text(verbatim: settings.appearance.title))
            }
        } else {
            Picker(selection: $settings.appearance) { choices } label: { Label("Appearance", systemImage: "circle.lefthalf.filled") }
                .tint(Theme.ink2)
        }
    }
    private var goal: String {
        guard let kcal = app.day?.day.savedGoals?.kcal else { return NumberText.app(nil) }
        return NumberText.app(kcal) + "\u{A0}" + Wording.kcal
    }
    private var languageName: String {
        let locale = AppLanguage.app.locale
        return locale.localizedString(forLanguageCode: AppLanguage.app.rawValue)?.capitalized(with: locale) ?? AppLanguage.app.rawValue
    }

    private var connections: some View {
        Section {
            NavigationLink { ProfileHealthScreen() } label: { Label("Apple Health", systemImage: "heart") }
            NavigationLink { ProfileRemindersScreen() } label: { Label("Reminders", systemImage: "bell") }
            NavigationLink { ProfileConnectionsScreen() } label: { Label("AI connections", systemImage: "point.3.connected.trianglepath.dotted") }
        }
        .foregroundStyle(Theme.ink)
    }

    private var data: some View {
        Section {
            ExportDataRow()
            if app.me?.user.healthConsentAt != nil {
                NavigationLink { ProfileConsentScreen() } label: { Label("Consent to health data", systemImage: "checkmark.shield") }
            }
        } header: {
            Text("Your data")
        } footer: {
            Text("The file has the diary, weights, targets, foods and recipes. Photos are not in it.")
        }
        .foregroundStyle(Theme.ink)
    }

    private var account: some View {
        Section("Account") {
            NavigationLink { ProfileSignInScreen() } label: { Label("Ways to sign in", systemImage: "key") }
            SignOutRow()
            NavigationLink { ProfileDeletionScreen() } label: { Label("Delete account", systemImage: "trash").foregroundStyle(Theme.danger) }
        }
        .foregroundStyle(Theme.ink)
    }

    private var about: some View {
        Section {
            Button { page = .privacy } label: { Label("Privacy policy", systemImage: "hand.raised") }
            Button { page = .terms } label: { Label("Terms of use", systemImage: "doc.text") }
            Button { page = .sources } label: { Label("Data sources", systemImage: "books.vertical") }
            if let mail = supportLink {
                Link(destination: mail) { Label("Write to support", systemImage: "envelope") }
            }
        } header: {
            Text("About nutri")
        } footer: {
            Text("nutri \(AppVersion.text). There are no paid features and no ads in nutri.")
                .padding(.vertical, Space.s3)
        }
        .foregroundStyle(Theme.ink)
    }
    private var supportLink: URL? {
        guard let address = app.config?.contactEmail, !address.isEmpty else { return nil }
        return URL(string: "mailto:" + address)
    }
}

private extension AppSettings.Appearance {
    var title: String {
        switch self {
        case .system: String(localized: "appearance.system", defaultValue: "As on the iPhone")
        case .light: String(localized: "appearance.light", defaultValue: "Light")
        case .dark: String(localized: "appearance.dark", defaultValue: "Dark")
        }
    }
}

private enum AppVersion {
    static let text = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
}

extension View {
    /// The look all forms of "Profile" share.
    func profileForm(_ title: LocalizedStringKey) -> some View {
        labelStyle(RowLabelStyle())
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// A row with a number: the name, the field, the unit. The limits stand under it when the number does not fit.
struct ProfileNumberRow: View {
    let title: String
    let unit: String
    @Binding var text: String
    let input: ProfileInput
    let allowed: ClosedRange<Double>
    var isWhole = true
    /// A year is written without a space between the thousands.
    var isYear = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { name; field(.leading) }
            } else {
                HStack(spacing: Space.s3) { name; field(.trailing) }
            }
            if input == .wrong {
                Text("From \(limit(allowed.lowerBound)) to \(limit(allowed.upperBound))").font(Typo.micro).foregroundStyle(Theme.over)
            }
        }
        .frame(minHeight: Space.tap)
    }
    private var name: some View { Text(verbatim: title).foregroundStyle(Theme.ink).accessibilityHidden(true) }
    private func field(_ side: TextAlignment) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            TextField(text: $text, prompt: Text(verbatim: "—")) { Text(verbatim: title) }
                .keyboardType(isWhole ? .numberPad : .decimalPad)
                .multilineTextAlignment(side)
                .monospacedDigit()
                .foregroundStyle(input == .wrong ? Theme.over : Theme.ink)
                .frame(minHeight: Space.tap)
                .accessibilityLabel(Text(verbatim: unit.isEmpty ? title : title + ", " + unit))
            if !unit.isEmpty { Text(verbatim: unit).font(Typo.rowSub).foregroundStyle(Theme.ink2).accessibilityHidden(true) }
        }
    }
    private func limit(_ value: Double) -> String { isYear ? String(Int(value)) : NumberText.app(value) }
}

#Preview("Profile") { ProfileSheet().demo() }
#Preview("Profile: accessibility size") { ProfileSheet().demo().dynamicTypeSize(.accessibility2) }
