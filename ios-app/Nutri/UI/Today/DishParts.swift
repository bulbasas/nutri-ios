import NutriKit
import SwiftUI

// The ingredients of a dish: under its row in the journal, opened by a line of their own, and under the weight in the sheet of the entry.
// The same as the site (Today.tsx: EntryRow, DishParts). The words are in DishText.

/// "3 ingredients ⌄" under the row of a dish, and the ingredients when it is open. A button of its own, at least 44 points high: the row
/// above opens the entry.
///
///     DishFold(entry: entry)
struct DishFold: View {
    let entry: DiaryEntry
    @State private var isOpen = DishFold.isOpenAtStart
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.of(Motion.row, reduce: reduceMotion)) { isOpen.toggle() }
            } label: {
                HStack(spacing: Space.s2) {
                    Text(verbatim: DishText.count(entry.components.count))
                        .font(Typo.rowSub.weight(.medium))
                        .foregroundStyle(Theme.ink2)
                    FoldMark(isOpen: isOpen)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.row)
            .accessibilityLabel(Text(verbatim: DishText.toggle(entry)))
            .accessibilityValue(isOpen ? Text("expanded") : Text("collapsed"))
            .accessibilityIdentifier("dish-parts")
            if isOpen {
                DishPartList(parts: entry.components)
                    .padding(.bottom, Space.s2)
                    .transition(.opacity)
            }
        }
    }

    /// The picture of a dish in the demo shows it open.
    private static var isOpenAtStart: Bool {
        #if DEBUG
        DemoLaunch.isOn && DemoLaunch.screen == .diaryDish
        #else
        false
        #endif
    }
}

/// The ingredients one under the other: grams, calories, protein, fat and carbs of each, an AI's estimate said so. A tap on one shows its
/// vitamins and minerals in place.
///
///     DishPartList(parts: entry.parts(weighing: typedGrams))
struct DishPartList: View {
    let parts: [DishPart]
    /// Under a row of the journal they stand a little to the right.
    var indent: CGFloat = Space.s3
    @Environment(AppModel.self) private var app
    @State private var shown: Int?
    @State private var names = FoodFactsModel()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                DishPartRow(part: part, isOpen: shown == i) {
                    withAnimation(Motion.of(Motion.row, reduce: reduceMotion)) { shown = shown == i ? nil : i }
                }
                .hairline(i > 0)
                if shown == i {
                    DishPartFacts(part: part, catalogue: names.catalogue, norms: names.norms)
                        .padding(.leading, Space.s3)
                        .padding(.bottom, Space.s3)
                        .transition(.opacity)
                }
            }
        }
        .padding(.leading, indent)
        // The names of the vitamins and the norms only when an ingredient is opened: from the phone when there is no network.
        .task(id: shown != nil) { if shown != nil { await names.loadNames(app) } }
    }
}

/// "Teriyaki sauce  30 g · P 1.8 · F 0 · C 4.7  ≈ 27" and "◆ AI estimate". With accessibility text sizes the calories go under the name.
private struct DishPartRow: View {
    let part: DishPart
    let isOpen: Bool
    let toggle: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: toggle) {
            HStack(alignment: .center, spacing: Space.s3) {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Space.s1) {
                        words
                        MarkedText(DishText.kcal(part), .s)
                    }
                    Spacer(minLength: 0)
                } else {
                    words
                    Spacer(minLength: Space.s2)
                    MarkedText(DishText.kcal(part), .s)
                }
                FoldMark(isOpen: isOpen)
            }
            .padding(.vertical, Space.s2)
            .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Text(verbatim: DishText.spoken(part)))
        .accessibilityValue(isOpen ? Text("expanded") : Text("collapsed"))
        .accessibilityIdentifier("dish-part")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: part.name)
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink)
                .lineLimit(typeSize.isAccessibilitySize ? nil : 2)
            Text(verbatim: DishText.subtitle(part))
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
            if part.isEstimated {
                Text(verbatim: Mark.ai.rawValue + "\u{A0}" + String(localized: "AI estimate"))
                    .font(Typo.micro)
                    .foregroundStyle(Theme.ai)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

/// The vitamins and minerals of one ingredient in its amount; "≈" when they are an estimate or those of similar foods.
private struct DishPartFacts: View {
    let part: DishPart
    let catalogue: NutrientCatalogue?
    let norms: [String: NutrientNorm]?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            if !part.hasMicros {
                Text("There is no data on the vitamins and minerals of this ingredient.")
                    .font(Typo.micro)
                    .foregroundStyle(Theme.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let catalogue, let norms {
                let groups = DishText.vitamins(part, catalogue: catalogue, norms: norms)
                if groups.isEmpty {
                    Text("There is no data on the vitamins and minerals of this ingredient.")
                        .font(Typo.micro)
                        .foregroundStyle(Theme.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(groups) { group in
                        Text(verbatim: group.name(.app))
                            .font(Typo.caption.weight(.semibold))
                            .foregroundStyle(Theme.ink2)
                            .padding(.top, Space.s2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(group.rows) { NutrientRowView(row: $0, isApproximate: DishText.isApproximate(part)) }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: Space.tap)
            }
            SimilarNote(similar: part.similar)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dish-part-facts")
    }
}

#if DEBUG
#Preview("A dish in the journal") {
    ScrollView {
        VStack(alignment: .leading, spacing: 0) {
            EntryRow(RowContent(DiaryEntry.dishSample))
            DishFold(entry: DiaryEntry.dishSample)
        }
        .padding(Space.s5)
    }
    .background(Theme.bg)
    .demo()
}
#Preview("A dish, accessibility size") {
    ScrollView {
        DishPartList(parts: DiaryEntry.dishSample.components).padding(Space.s5)
    }
    .background(Theme.bg)
    .dynamicTypeSize(.accessibility2)
    .demo()
}
#endif
