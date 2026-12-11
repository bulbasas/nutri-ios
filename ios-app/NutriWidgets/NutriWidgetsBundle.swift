import SwiftUI
import WidgetKit

@main
struct NutriWidgetsBundle: WidgetBundle {
    var body: some Widget {
        DiaryWidget()
        ScanWidget()
        ScanControl()
    }
}
