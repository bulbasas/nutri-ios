import AppIntents
import SwiftUI
import WidgetKit

/// "Scan" for Control Center, the bottom of the lock screen and the Action button. It shows no data, only opens the scanner.
struct ScanControl: ControlWidget {
    static let kind = "lt.impulsera.nutri.scan"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: OpenNutri(.scan)) {
                Label("Scan", systemImage: "barcode.viewfinder")
            }
        }
        .displayName("Scan")
        .description("Opens the barcode scanner of nutri.")
    }
}
