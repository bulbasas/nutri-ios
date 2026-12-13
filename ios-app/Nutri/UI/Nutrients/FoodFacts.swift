import NutriKit
import SwiftUI

// The card of a food and of a recipe: the score, the whole composition for the amount, whose vitamins they are, and the source. The site has
// the same (Nutrients.tsx: FoodFacts, RecipeFacts). The rows of the vitamins are those of the day's list: `NutrientRowView`, `NutrientGroupFold`.

/// The score, the composition and the source of a food for the amount chosen. Without a network: what the food of the list knows.
///
///     FoodFacts(food: food, grams: 150)
struct FoodFacts: View {
    let food: Food
    /// nil: no amount yet; the composition is not shown then.
    let grams: Double?
    @Environment(AppModel.self) private var app
    @State private var model = FoodFactsModel()

    var body: some View {
        let details = model.details, full = details?.food ?? food
        VStack(alignment: .leading, spacing: 0) {
            if let score = details?.score { ScoreFacts(score: score, catalogue: model.catalogue) }
            FactsFold(title: String(localized: "Composition"), trailing: FoodFactsText.source(details, of: food), identifier: "composition") {
                if details?.score == nil { FoodWords(lines: FoodLevel.lines(full, micros: details?.micros, norms: model.norms, catalogue: model.catalogue)) }
                if let grams {
                    LabelLines(title: FoodFactsText.amount(grams, of: full), values: NutritionMath.scale(full.per100, quantity: grams),
                               isEstimate: full.isEstimated, carbsWithFiber: details?.carbsWithFiber ?? false)
                    if let micros = details?.micros, let catalogue = model.catalogue, let norms = model.norms {
                        CompositionRows(composition: FoodComposition(catalogue, per100: micros, grams: grams, norms: norms))
                    }
                }
                SimilarFacts(similar: full.similar, isRefusing: model.isRefusing, refuse: full.isMine && details != nil ? { refuse() } : nil)
                if let details { SourceFacts(details: details) } else if let words = food.attribution {
                    Text(verbatim: words).font(Typo.micro).foregroundStyle(Theme.ink2)
                }
            }
        }
        .task(id: FoodFactsModel.Key(food: food.id, isOnline: app.isOnline)) { await model.load(app, food: food) }
    }

    private func refuse() { Task { await model.refuseSimilar(app, food: food) } }
}

/// The same for one portion of a recipe. A recipe that came without vitamins (from the list, or from an older server) has only its label.
///
///     RecipeFacts(recipe: recipe)
struct RecipeFacts: View {
    let recipe: Recipe
    @Environment(AppModel.self) private var app
    @State private var model = FoodFactsModel()

    var body: some View {
        // On a card of its own: no line over the first part.
        VStack(alignment: .leading, spacing: 0) {
            if let score = recipe.score { ScoreFacts(score: score, catalogue: model.catalogue, hasLine: false) }
            FactsFold(title: String(localized: "Composition"), trailing: String(localized: "One portion"), identifier: "composition",
                      hasLine: recipe.score != nil) {
                LabelLines(title: nil, values: recipe.perServing, isEstimate: recipe.items?.contains { $0.foodID == nil } ?? false, carbsWithFiber: false)
                if let catalogue = model.catalogue, let norms = model.norms, let composition = FoodComposition(catalogue, recipe: recipe, norms: norms) {
                    CompositionRows(composition: composition)
                    if composition.hasLowerBounds { FactsNote(String(localized: "The sign ≥: not all ingredients know the value.")) }
                }
                SimilarFacts(similar: recipe.similar, isRefusing: false, refuse: nil)
            }
        }
        .task(id: app.isOnline) { await model.loadNames(app) }
    }
}

/// What the card has loaded. Each part comes by itself: without the norms the label still shows.
@MainActor @Observable
final class FoodFactsModel {
    struct Key: Hashable { let food: String; let isOnline: Bool }

    private(set) var details: FoodDetails?
    private(set) var catalogue: NutrientCatalogue?
    private(set) var norms: [String: NutrientNorm]?
    private(set) var isRefusing = false

    /// The names of the nutrients and the norms: from the phone when there is no network.
    func loadNames(_ app: AppModel) async {
        guard let store = app.store else { return }
        if catalogue == nil { catalogue = try? await store.nutrientCatalogue() }
        if norms == nil { norms = try? await store.norms() }
    }
    func load(_ app: AppModel, food: Food) async {
        if details?.food.id != food.id { details = nil }
        await loadNames(app)
        // The card is not kept on the phone: without a network, what the list has.
        guard app.isOnline, details == nil, let found = try? await app.session.api.foodDetails(id: food.id), found.food.id == food.id else { return }
        details = found
    }
    /// "Not similar, remove": an own food loses the vitamins of the similar food, here and in the diary.
    func refuseSimilar(_ app: AppModel, food: Food) async {
        guard !isRefusing else { return }
        isRefusing = true
        defer { isRefusing = false }
        guard await app.attempt({ try await app.session.api.refuseSimilar(foodID: food.id) }) else { return }
        details = (try? await app.session.api.foodDetails(id: food.id)) ?? details.map { old in
            var d = old
            d.food.similar = []
            d.micros = nil
            return d
        }
        app.notice = UndoNotice(String(localized: "Saved"))
    }
}

/// A part of the card that opens: "Composition  USDA Foundation, № 1".
struct FactsFold<Content: View>: View {
    private let title: String
    private let trailing: String?
    private let identifier: String
    private let hasLine: Bool
    private let content: Content
    @State private var isOpen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Ready texts. `hasLine`: the thin line over it, between two parts.
    init(title: String, trailing: String?, identifier: String, hasLine: Bool = true, @ViewBuilder content: () -> Content) {
        self.title = title
        self.trailing = trailing
        self.identifier = identifier
        self.hasLine = hasLine
        self.content = content()
        _isOpen = State(initialValue: Self.isOpenAtStart)
    }

    /// The pictures of the card in the demo show it open.
    private static var isOpenAtStart: Bool {
        #if DEBUG
        DemoLaunch.isOn && (DemoLaunch.screen == .foodCard || DemoLaunch.screen == .recipeFacts)
        #else
        false
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Motion.of(Motion.row, reduce: reduceMotion)) { isOpen.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                    Text(verbatim: title).font(Typo.rowTitle.weight(.semibold)).foregroundStyle(Theme.ink)
                    Spacer(minLength: Space.s2)
                    if let trailing {
                        Text(verbatim: trailing)
                            .font(Typo.caption)
                            .foregroundStyle(Theme.ink2)
                            .multilineTextAlignment(.trailing)
                            .lineLimit(2)
                    }
                    FoldMark(isOpen: isOpen)
                }
                .padding(.vertical, Space.s3)
                .frame(minHeight: Space.row)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? Text("expanded") : Text("collapsed"))
            .accessibilityIdentifier(identifier)
            if isOpen {
                VStack(alignment: .leading, spacing: Space.s3) { content }
                    .padding(.bottom, Space.s3)
                    .transition(.opacity)
            }
        }
        .hairline(hasLine)
    }
}

/// The score: closed with its number; open with the four parts, their points and why.
struct ScoreFacts: View {
    let score: FoodScore
    let catalogue: NutrientCatalogue?
    var hasLine = true

    var body: some View {
        if score.parts.isEmpty {
            VStack(alignment: .leading, spacing: Space.s2) {
                VStack(alignment: .leading, spacing: Space.s1) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                        Text("Composition score").font(Typo.rowTitle.weight(.semibold)).foregroundStyle(Theme.ink)
                        Spacer(minLength: Space.s2)
                        total
                    }
                    if let why = FoodFactsText.noNumber(score) { Text(verbatim: why).font(Typo.rowSub).foregroundStyle(Theme.ink2) }
                }
                .accessibilityElement(children: .combine)
                ScoreMethodLink()
            }
            .padding(.vertical, Space.s3)
            .hairline(hasLine)
        } else {
            FactsFold(title: String(localized: "Composition score"), trailing: FoodFactsText.value(score) + " " + String(localized: "of 100"),
                      identifier: "score", hasLine: hasLine) {
                ScoreBar(parts: score.parts)
                if let missing = FoodFactsText.missing(score) { Text(verbatim: missing).font(Typo.rowSub).foregroundStyle(Theme.ink2) }
                VStack(spacing: 0) {
                    ForEach(score.parts, id: \.key) { part in
                        HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: FoodFactsText.question(part.key)).font(Typo.rowTitle).foregroundStyle(Theme.ink)
                                Text(verbatim: FoodFactsText.why(part, catalogue: catalogue)).font(Typo.micro).foregroundStyle(Theme.ink2)
                            }
                            Spacer(minLength: Space.s2)
                            Text(verbatim: FoodFactsText.points(part)).numberStyle(.s).foregroundStyle(Theme.ink)
                        }
                        .padding(.vertical, Space.s2)
                        .hairline(part.key != score.parts.first?.key)
                        .accessibilityElement(children: .combine)
                    }
                }
                FactsNote(String(localized: "Counted per 100 kcal, the same way for all foods.") + " "
                          + String(localized: "The number describes the composition of the food. It does not say whether the food suits you."))
                ScoreMethodLink()
            }
        }
    }
    private var total: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            Text(verbatim: FoodFactsText.value(score)).numberStyle(.l).foregroundStyle(Theme.ink)
            Text("of 100").font(Typo.caption).foregroundStyle(Theme.ink2)
        }
    }
}

/// Four bars, one for each part: full at its most points; a dashed one has no points.
private struct ScoreBar: View {
    let parts: [FoodScore.Part]

    var body: some View {
        let shares = parts.map { part in part.points.map { min(1, max(0, $0 / part.max)) } }
        Canvas { context, box in
            let gap: CGFloat = 4, count = CGFloat(max(1, shares.count)), width = (box.width - gap * (count - 1)) / count
            for (i, share) in shares.enumerated() {
                let bar = CGRect(x: CGFloat(i) * (width + gap), y: 0, width: width, height: box.height)
                guard let share else {
                    let path = Path(roundedRect: bar.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 2.5)
                    context.stroke(path, with: .color(Theme.ink3.opacity(0.7)), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    continue
                }
                let whole = Path(roundedRect: bar, cornerRadius: 3)
                context.fill(whole, with: .color(Theme.ink.opacity(0.09)))
                guard share > 0 else { continue }
                var inside = context
                inside.clip(to: whole)
                inside.fill(Path(CGRect(x: bar.minX, y: 0, width: bar.width * share, height: box.height)), with: .color(Theme.ok))
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

/// The composition in words, for a server without the score.
private struct FoodWords: View {
    let lines: [FoodLevel.Line]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(lines, id: \.kind) { line in
                HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                    Text(verbatim: FoodFactsText.title(line.kind)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                    Spacer(minLength: Space.s2)
                    Text(verbatim: FoodFactsText.level(line)).font(Typo.rowSub.weight(.medium)).foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.trailing)
                }
                .padding(.vertical, Space.s2)
                .hairline(line.kind != lines.first?.kind)
                .accessibilityElement(children: .combine)
            }
            FactsNote(String(localized: "This is the composition, not advice. The limits are those of food labels in the EU and the UK."))
                .padding(.top, Space.s2)
            ScoreMethodLink().padding(.top, Space.s2)
        }
    }
}

/// "How the score is calculated": the part of the data sources that says it, with the limits of the words above (Apple 1.4.1: the source
/// stands next to what is said about health).
private struct ScoreMethodLink: View {
    @State private var page: ServicePage?

    var body: some View {
        Button("How the score is calculated") { page = .score }
            .buttonStyle(.capsule(.field))
            .accessibilityIdentifier("score-method")
            .servicePage($page)
    }
}

/// The lines of a food label for the amount: "Protein  12.6 g", "of which sugars  —".
private struct LabelLines: View {
    /// "In 150 g"; nil: the fold says it.
    let title: String?
    let values: Nutrients
    let isEstimate: Bool
    let carbsWithFiber: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { Text(verbatim: title).font(Typo.caption.weight(.semibold)).foregroundStyle(Theme.ink2).padding(.bottom, Space.s1) }
            ForEach(FoodFactsText.label, id: \.self) { n in
                let number = FoodFactsText.labelValue(n, values[n], isEstimate: isEstimate), isPart = n == .saturatedFat || n == .sugars
                HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: FoodFactsText.labelTitle(n)).font(isPart ? Typo.rowSub : Typo.rowTitle).foregroundStyle(isPart ? Theme.ink2 : Theme.ink)
                        if n == .carbs, carbsWithFiber { Text("together with fibre").font(Typo.micro).foregroundStyle(Theme.ink2) }
                    }
                    .padding(.leading, isPart ? Space.s3 : 0)
                    Spacer(minLength: Space.s2)
                    MarkedText(number, .s)
                    if !number.isUnknown { Text(verbatim: FoodFactsText.unit(n)).font(Typo.caption).foregroundStyle(Theme.ink2) }
                }
                .padding(.vertical, Space.s1 + 2)
                .hairline(n != FoodFactsText.label.first)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: FoodFactsText.labelTitle(n)))
                .accessibilityValue(Text(verbatim: Wording.spoken(number, n == .kcal ? Wording.spokenKcal : Wording.spokenGrams)))
            }
        }
    }
}

/// Vitamins and minerals one by one, as in the list of the day; the other groups closed, with what is asked about most under the name.
private struct CompositionRows: View {
    let composition: FoodComposition

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(composition.groups) { group in
                if group.group == .vitamins || group.group == .minerals {
                    Text(verbatim: group.name(.app))
                        .font(Typo.caption.weight(.semibold))
                        .foregroundStyle(Theme.ink2)
                        .padding(.top, Space.s3)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(group.rows) { NutrientRowView(row: $0) }
                } else {
                    NutrientGroupFold(group: group)
                }
            }
        }
    }
}

/// Whose vitamins they are; an own food can say that the similar food is another one.
private struct SimilarFacts: View {
    let similar: [SimilarFood]
    let isRefusing: Bool
    let refuse: (() -> Void)?

    var body: some View {
        if !similar.isEmpty {
            VStack(alignment: .leading, spacing: Space.s2) {
                SimilarNote(similar: similar)
                if let refuse {
                    Button("Not similar, remove", action: refuse)
                        .buttonStyle(.capsule(.field))
                        .disabled(isRefusing)
                        .accessibilityIdentifier("not-similar")
                }
            }
        }
    }
}

/// Where the numbers come from, as the licence asks: the name with its link, the version, the licence, the credit and what was changed.
private struct SourceFacts: View {
    let details: FoodDetails

    var body: some View {
        if let info = details.source {
            VStack(alignment: .leading, spacing: Space.s1) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    link(info.name + (info.version.map { ", " + $0 } ?? ""), info.url)
                    if let licence = info.licence {
                        Text(verbatim: " · ")
                        link(licence, info.licenceURL)
                    }
                }
                if let attribution = info.attribution { Text(verbatim: attribution) }
                if let changes = FoodFactsText.changes(details) { Text("Changed: \(changes)") }
            }
            .font(Typo.micro)
            .foregroundStyle(Theme.ink2)
            .accessibilityIdentifier("food-source")
        } else if let words = details.food.attribution {
            Text(verbatim: words).font(Typo.micro).foregroundStyle(Theme.ink2)
        }
    }
    @ViewBuilder
    private func link(_ text: String, _ url: URL?) -> some View {
        if let url {
            Link(destination: url) { Text(verbatim: text).underline() }
        } else {
            Text(verbatim: text)
        }
    }
}

/// A quiet line under a part of the card.
private struct FactsNote: View {
    private let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(verbatim: text).font(Typo.micro).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true) }
}

// The data of the demo is not in the release build, where Xcode compiles the previews too.
#if DEBUG
#Preview("The card of a food") {
    ScrollView {
        FoodFacts(food: DemoData(language: .app, today: DiaryDate(Date(), in: .current)).foods[7], grams: 150).padding(Space.s5)
    }
    .background(Theme.bg)
    .demo()
}
#endif
