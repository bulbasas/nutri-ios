import AppIntents

/// What Siri, Spotlight, the Shortcuts app and the Action button offer without any setup.
/// The phrases in Russian are in i18n/AppShortcuts.json. Siri does not speak Lithuanian: there the titles work in Shortcuts and Spotlight.
struct NutriShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .yellow

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LeftToday(),
            phrases: [
                "What is left in \(.applicationName)",
                "What is left today in \(.applicationName)",
                "How many calories are left in \(.applicationName)",
                "How much can I still eat in \(.applicationName)",
            ],
            shortTitle: "What is left today",
            systemImageName: "ruler")
        AppShortcut(
            intent: OpenNutri(.add),
            phrases: [
                "Log food in \(.applicationName)",
                "Log a meal in \(.applicationName)",
                "Add food to \(.applicationName)",
            ],
            shortTitle: "Log food",
            systemImageName: "plus")
        AppShortcut(
            intent: OpenNutri(.scan),
            phrases: [
                "Scan with \(.applicationName)",
                "Scan a barcode with \(.applicationName)",
                "Scan food with \(.applicationName)",
            ],
            shortTitle: "Scan",
            systemImageName: "barcode.viewfinder")
    }
}
