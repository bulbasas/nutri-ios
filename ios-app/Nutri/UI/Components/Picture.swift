import NutriKit
import SwiftUI

/// The pictures, the same as on the site. scripts/assets.mjs puts them into Assets.xcassets.
enum Picture: String, CaseIterable, Identifiable {
    case breakfast = "meal-breakfast"
    case lunch = "meal-lunch"
    case dinner = "meal-dinner"
    case snack = "meal-snack"
    case activity = "exercise"
    case emptyPlate = "empty-plate"
    case weight
    case planBalanced = "plan-balanced"
    case planProtein = "plan-protein"
    case planLowcarb = "plan-lowcarb"
    case planKeto = "plan-keto"
    case medal
    case vitamins
    // Large enough for an empty screen and over a form.
    case goal
    case aiNote = "ai-note"
    case recipes
    case barcode
    case photo

    var id: String { rawValue }
}

extension Meal {
    var picture: Picture {
        switch self {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .dinner: .dinner
        case .snack: .snack
        }
    }
}

/// Decoration next to the name of a section: VoiceOver passes it by, and with accessibility text sizes the room goes to the words.
struct SectionPicture: View {
    let picture: Picture
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !typeSize.isAccessibilitySize {
            Image(decorative: picture.rawValue)
                .resizable()
                .scaledToFit()
                .frame(width: 48, height: 48)
                .accessibilityIgnoresInvertColors()
        }
    }
}

/// Decoration over a form or on an empty screen.
struct LargePicture: View {
    let picture: Picture
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if !typeSize.isAccessibilitySize {
            Image(decorative: picture.rawValue)
                .resizable()
                .scaledToFit()
                .frame(width: 96, height: 96)
                .accessibilityIgnoresInvertColors()
        }
    }
}

#Preview("Pictures") {
    ScrollView {
        VStack(alignment: .leading, spacing: Space.s2) {
            ForEach(Picture.allCases) { SectionPicture(picture: $0) }
            LargePicture(picture: .recipes)
        }
        .card()
        .padding(Space.s5)
    }
    .background(Theme.bg)
}
