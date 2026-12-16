import NutriKit
import SwiftUI

/// One nutrient: the share of the norm, its bar, the amount and what is not certain. A row of a day opens to show which entries gave it.
struct NutrientRowView: View {
    let row: NutrientRow
    /// Of the day. An average has none.
    var entries: [DiaryEntry] = []
    /// The values of an estimate or of similar foods: "≈".
    var isApproximate = false
    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let sources = row.sources(in: entries)
        VStack(alignment: .leading, spacing: 0) {
            if sources.isEmpty {
                content(hasMore: false)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: NutrientText.spoken(row, isApproximate: isApproximate)))
            } else {
                Button {
                    withAnimation(Motion.of(Motion.row, reduce: reduceMotion)) { isOpen.toggle() }
                } label: {
                    content(hasMore: true).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: NutrientText.spoken(row, isApproximate: isApproximate)))
                .accessibilityValue(isOpen ? Text("expanded") : Text("collapsed"))
                .accessibilityIdentifier("nutrient")
                if isOpen {
                    VStack(spacing: 0) {
                        ForEach(sources) { SourceRow(source: $0, unit: row.item.unit) }
                    }
                    .padding(.leading, Space.s3)
                    .padding(.top, Space.s1)
                    .transition(.opacity)
                }
            }
        }
        .padding(.vertical, Space.s3)
        .hairline()
    }

    private func content(hasMore: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            // Beside a number of that size the name would get a letter or two in a line.
            if typeSize.isAccessibilitySize {
                name(hasMore: hasMore)
                number
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                    name(hasMore: hasMore)
                    Spacer(minLength: Space.s2)
                    number.layoutPriority(1)
                }
            }
            if let bar = NormBarLayout(row) { NormBar(layout: bar) }
            let details = NutrientText.details(row)
            if !details.isEmpty { Text(verbatim: details).font(Typo.micro).foregroundStyle(Theme.ink2) }
            if let excess = NutrientText.excess(row) { Text(verbatim: excess).font(Typo.micro.weight(.semibold)).foregroundStyle(Theme.over) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private func name(hasMore: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            Text(verbatim: NutrientText.name(row)).font(Typo.rowTitle).foregroundStyle(Theme.ink)
            if hasMore { FoldMark(isOpen: isOpen) }
        }
    }
    private var number: some View { Text(verbatim: NutrientText.number(row, isApproximate: isApproximate)).numberStyle(.s).foregroundStyle(Theme.ink) }
}

/// Points down when the part under it is closed, up when it is open.
struct FoldMark: View {
    let isOpen: Bool

    var body: some View {
        Image(systemName: "chevron.down")
            .font(Typo.micro.weight(.semibold))
            .foregroundStyle(Theme.ink3)
            .rotationEffect(.degrees(isOpen ? 180 : 0))
            .accessibilityHidden(true)
    }
}

/// "Salmon ≈ 8.2 µg · 64%"
private struct SourceRow: View {
    let source: NutrientRow.Source
    let unit: NutrientCatalogue.Unit
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    name
                    amount
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                    name
                    Spacer(minLength: 0)
                    amount.layoutPriority(1)
                }
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: source.name + ", " + NutrientText.spokenSource(source, unit)))
    }
    private var name: some View { Text(verbatim: source.name).font(Typo.rowSub).foregroundStyle(Theme.ink) }
    private var amount: some View {
        Text(verbatim: NutrientText.source(source, unit)).font(Typo.rowSub).foregroundStyle(Theme.ink2).monospacedDigit()
    }
}

/// Carbohydrates, fats and so on: closed, with what is asked about most under the name.
struct NutrientGroupFold: View {
    let group: NutrientTable.OtherGroup
    var entries: [DiaryEntry] = []
    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.of(Motion.row, reduce: reduceMotion)) { isOpen.toggle() }
            } label: {
                HStack(spacing: Space.s3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: group.name(.app)).font(Typo.rowTitle.weight(.semibold)).foregroundStyle(Theme.ink)
                        Text(verbatim: NutrientText.summary(group)).font(Typo.micro).foregroundStyle(Theme.ink2)
                    }
                    Spacer(minLength: 0)
                    FoldMark(isOpen: isOpen)
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, Space.s2)
                .frame(minHeight: Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? Text("expanded") : Text("collapsed"))
            .accessibilityIdentifier("nutrient-group")
            if isOpen {
                ForEach(group.rows) { NutrientRowView(row: $0, entries: entries) }
                    .transition(.opacity)
            }
        }
        .hairline()
    }
}

/// "Where the numbers come from": which share of the calories of the day has a full composition, vitamins of similar foods, an estimate, or none.
struct NutrientOriginsView: View {
    let parts: [NutrientOrigin]

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            SectionHeader(String(localized: "Where the numbers come from"))
            OriginBar(parts: parts)
            VStack(spacing: 0) {
                ForEach(parts) { part in
                    HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                        OriginKey(kind: part.kind)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: NutrientText.origin(part.kind)).font(Typo.rowSub).foregroundStyle(Theme.ink)
                            if let foods = NutrientText.foods(part) { Text(verbatim: foods).font(Typo.micro).foregroundStyle(Theme.ink2) }
                        }
                        Spacer(minLength: Space.s2)
                        Text(verbatim: NumberText.app.percent(part.share * 100)).numberStyle(.s).foregroundStyle(Theme.ink)
                    }
                    .padding(.vertical, Space.s2)
                    .hairline(part.id != parts.first?.id)
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Share of the calories of the day.").font(Typo.micro).foregroundStyle(Theme.ink2)
        }
    }
}

/// For a food that does not say its vitamins: whose they are. Nothing for all others.
///
///     SimilarNote(similar: entry.similar)
struct SimilarNote: View {
    let similar: [SimilarFood]

    var body: some View {
        if let text = NutrientText.similar(similar) {
            Text(verbatim: text)
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
                .accessibilityIdentifier("similar")
        }
    }
}

#Preview("Whose vitamins") {
    SimilarNote(similar: [SimilarFood(name: "Salmon, Atlantic, raw"), SimilarFood(name: "Rice, white, cooked")])
        .padding(Space.s5)
        .background(Theme.surface)
}
