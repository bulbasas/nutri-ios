// Made by scripts/assets.mjs from apps-shared/tokens.json, which the Android app reads too. Do not edit.
import SwiftUI

/// Colors by role. The values live in Theme.xcassets (light, dark and Increase Contrast).
enum Theme {
    /// The screen.
    static let bg = Color("bg")
    /// Cards, sheets, the widget.
    static let surface = Color("surface")
    /// Input fields and gray capsules.
    static let field = Color("field")
    /// Text, numbers, outlines, strong lines. Also the tint of the app.
    static let ink = Color("ink")
    /// Secondary text, units, the signs before numbers.
    static let ink2 = Color("ink2")
    /// The quietest text and the small ticks. Not on `field`.
    static let ink3 = Color("ink3")
    /// Hairlines. Never text.
    static let line = Color("line")
    /// Calories eaten, and nothing else. Never text.
    static let yolk = Color("yolk")
    /// Text on `yolk`.
    static let onYolk = Color("onYolk")
    /// What an AI connection wrote, and nothing else.
    static let ai = Color("ai")
    /// The words "over target" and warnings.
    static let over = Color("over")
    /// The part of the ruler over the target.
    static let overFill = Color("overFill")
    /// The background of a warning note.
    static let note = Color("note")
    /// Deleting.
    static let danger = Color("danger")
    /// The main button; a switch that is on.
    static let action = Color("action")
    /// Text on `action`.
    static let onAction = Color("onAction")
    /// Reached the norm, a day on target, the line of the weight.
    static let ok = Color("ok")
    /// On the way to the norm.
    static let part = Color("part")
    /// Protein: always next to its name, never the only sign. The same for fat and carbs.
    static let protein = Color("protein")
    /// Fat.
    static let fat = Color("fat")
    /// Carbs.
    static let carbs = Color("carbs")
}

/// The 4-point grid.
enum Space {
    static let s1: CGFloat = 4
    static let s2: CGFloat = 8
    static let s3: CGFloat = 12
    static let s4: CGFloat = 16
    /// The left and right edge of every screen, the gap between the sections of the journal.
    static let s5: CGFloat = 20
    static let s6: CGFloat = 24
    static let s8: CGFloat = 32
    /// The least height of a journal row.
    static let row: CGFloat = 56
    /// The least side of anything that can be tapped.
    static let tap: CGFloat = 44
}

enum Radius {
    /// Small pictures.
    static let r1: CGFloat = 5
    /// The ruler, wide chart bars.
    static let bar: CGFloat = 8
    /// Photo thumbnails, notes, fields.
    static let r2: CGFloat = 12
    /// Action tiles.
    static let r3: CGFloat = 20
    /// Cards.
    static let card: CGFloat = 22
}

/// Line widths. There are no strong lines around things.
enum Rule {
    /// A choice, an error, a target mark.
    static let strong: CGFloat = 1.5
    /// Between rows, in `line`.
    static let hair: CGFloat = 1
}

extension NumberStyle {
    var size: CGFloat {
        switch self {
        case .hero: 58
        case .xl: 48
        case .widget: 44
        case .l: 30
        case .m: 18
        case .s: 16
        case .xs: 12
        }
    }
    var weight: Font.Weight {
        switch self {
        case .hero: .heavy
        case .xl: .bold
        case .widget: .bold
        case .l: .bold
        case .m: .bold
        case .s: .semibold
        case .xs: .medium
        }
    }
}

extension Motion {
    /// The ruler and the bars grow.
    static let fill = Animation.spring(response: 0.45, dampingFraction: 0.85)
    /// A new row appears.
    static let row = Animation.easeOut(duration: 0.25)
    /// The blue line of entries the AI added while the app was closed. Once.
    static let aiMark = Animation.easeOut(duration: 0.6)
    /// Presses and switches. With Reduce Motion everything is this.
    static let quick = Animation.easeOut(duration: 0.15)
}
