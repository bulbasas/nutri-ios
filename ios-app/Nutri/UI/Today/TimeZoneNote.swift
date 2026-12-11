import NutriKit
import SwiftUI

/// The iPhone shows another time than the diary lives by: on a journey, or in an account made elsewhere. The days of the diary end at another
/// hour then, so this is said once for every zone, with one tap to change it.
struct TimeZoneNote: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if let zone = app.offeredTimeZone {
            NoteBox(TimeZoneText.offer(diary: app.clock.timeZone, phone: zone), actionTitle: "Use the time of this iPhone") {
                Task { await app.useTimeZoneOfPhone() }
            } onHide: {
                app.settings.hiddenTimeZone = zone.identifier
            }
        }
    }
}

enum TimeZoneText {
    static func offer(diary: TimeZone, phone: TimeZone) -> String {
        String(localized: "The diary follows the time in \(city(diary)), this iPhone the time in \(city(phone)).")
    }
    /// "Vilnius", in the language of the app.
    static func city(_ zone: TimeZone, language: AppLanguage = .app) -> String {
        Date(timeIntervalSince1970: 0).formatted(Date.FormatStyle(locale: language.locale, timeZone: zone).timeZone(.exemplarLocation))
    }
}
