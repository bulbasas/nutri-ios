import NutriKit
import SwiftUI

/// "Reminders": meals and the weighing, each with its time. iOS is asked when the first one is turned on.
struct ProfileRemindersScreen: View {
    private typealias Time = ReminderSettings.Time
    @Environment(AppModel.self) private var app
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isDenied = false

    var body: some View {
        @Bindable var settings = app.settings
        Form {
            if isDenied {
                Section {
                    Text("Notifications are turned off for nutri in Settings.")
                    Button("Open Settings") { openURL(SystemLinks.notificationSettings) }
                }
            }
            Section {
                row(Meal.breakfast.title, \.breakfast)
                row(Meal.lunch.title, \.lunch)
                row(Meal.dinner.title, \.dinner)
                Toggle("Do not remind when the meal is already logged", isOn: $settings.reminders.skipsLogged)
            } header: { Text("Meals") }
            Section {
                row(String(localized: "Weigh in"), \.weighIn)
                if app.settings.reminders.weighIn.isOn {
                    Picker("Day of the week", selection: $settings.reminders.weighInDay) {
                        ForEach(Array(1...7), id: \.self) { Text(verbatim: Self.weekday($0)).tag($0) }
                    }
                }
            } header: { Text("Weight") } footer: { Text("Reminders are made on this iPhone and work without a network.") }
        }
        .foregroundStyle(Theme.ink)
        .profileForm("Reminders")
        .onChange(of: app.settings.reminders) { Task { await app.planReminders() } }
        // The person may come back from Settings.
        .task(id: scenePhase) {
            let permission = await app.platform.reminders.permission()
            isDenied = app.settings.reminders.isAnyOn && permission == .denied
        }
    }

    @ViewBuilder
    private func row(_ title: String, _ path: WritableKeyPath<ReminderSettings, Time>) -> some View {
        let time = app.settings.reminders[keyPath: path]
        Toggle(isOn: Binding(get: { time.isOn }, set: { on in Task { await turn(path, on) } })) { Text(verbatim: title) }
        if time.isOn {
            DatePicker("Time", selection: moment(path), displayedComponents: .hourAndMinute)
                .accessibilityLabel(Text(verbatim: title))
        }
    }
    private func turn(_ path: WritableKeyPath<ReminderSettings, Time>, _ on: Bool) async {
        if on, await app.platform.reminders.requestPermission() != .allowed {
            isDenied = true
            return
        }
        isDenied = false
        app.settings.reminders[keyPath: path].isOn = on
    }
    /// A clock time, on any day: the reminders ring by the clock of the phone.
    private func moment(_ path: WritableKeyPath<ReminderSettings, Time>) -> Binding<Date> {
        let calendar = Calendar.current
        return Binding(get: {
            let time = app.settings.reminders[keyPath: path]
            return calendar.date(bySettingHour: time.hour, minute: time.minute, second: 0, of: app.clock.now()) ?? app.clock.now()
        }, set: { date in
            // In one step: the reminders are planned again after every change.
            var time = app.settings.reminders[keyPath: path]
            time.hour = calendar.component(.hour, from: date)
            time.minute = calendar.component(.minute, from: date)
            app.settings.reminders[keyPath: path] = time
        })
    }
    /// 1 = Monday, as in `DiaryDate.isoWeekday`.
    private static func weekday(_ number: Int) -> String {
        ProgressDate.weekday(DiaryDate(dayNumber: 0).startOfWeek.adding(days: number - 1)).capitalized(with: AppLanguage.app.locale)
    }
}

#Preview("Reminders") { NavigationStack { ProfileRemindersScreen() }.demo() }
