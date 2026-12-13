import NutriKit
import Observation
import SwiftUI

/// "What fills the gaps" as a sheet over the diary.
///
///     app.router.sheet = .gaps
struct GapsSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            GapsScreen()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }
}

/// A meal eaten before or an own recipe that fits into what is left of today and brings the most of what is missing; as on the site (Gaps.tsx).
/// The server is asked every time: it is about this moment, nothing is kept. Logging it closes the sheets and goes back to the diary.
struct GapsScreen: View {
    @Environment(AppModel.self) private var app
    @State private var model = GapsModel()

    var body: some View {
        content
            .background(Theme.bg)
            .navigationTitle("What fills the gaps")
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.load(app) }
    }

    @ViewBuilder
    private var content: some View {
        if let plan = model.plan, let state = model.state {
            switch state {
            case .options(let options):
                let main = options.first { $0.id == model.picked } ?? options[0]
                GapsOptionView(plan: plan, option: main, others: options.filter { $0.id != main.id }) { model.picked = $0 }
                    .id(main.id)
            default:
                GapsMessage(plan: plan, state: state)
            }
        } else if let failure = model.failure {
            LoadFailure(reason: failure) { Task { await model.load(app) } }
        } else {
            VStack(spacing: Space.s3) {
                ProgressView()
                Text("Looking through your past meals…").font(Typo.rowSub).foregroundStyle(Theme.ink2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        }
    }
}

@MainActor @Observable
final class GapsModel {
    private(set) var plan: GapsPlan?
    /// Counted once, when the answer has come.
    private(set) var state: GapsPlan.State?
    private(set) var failure: String?
    /// The option shown at the top; nil: the first.
    var picked: String?

    func load(_ app: AppModel) async {
        guard let store = app.store else { return }
        let api = app.session.api
        failure = nil
        do {
            async let found = api.gaps()
            async let names = store.nutrientCatalogue()
            let sources = try await found, catalogue = try await names
            let made = GapsPlan(sources, catalogue: catalogue)
            plan = made
            state = made.state
        } catch {
            failure = ErrorText.optional(error) ?? failure
        }
    }
}

/// The page without options: why there are none.
private struct GapsMessage: View {
    let plan: GapsPlan
    let state: GapsPlan.State

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) {
                if state != .noGoal && state != .noNutrients {
                    Text(verbatim: GapsText.head(plan.day, meal: GapsPlan.meal(plan.day))).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                }
                Text(verbatim: text).font(Typo.rowTitle).foregroundStyle(Theme.ink)
                if state == .noRoom || state == .nothing { GapsNote() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.s5)
            .padding(.vertical, Space.s4)
        }
    }
    private var text: String {
        switch state {
        case .noGoal: String(localized: "A calorie target is needed to know what is left.")
        case .noNutrients: String(localized: "The server does not send vitamins and minerals yet.")
        case .noRoom: String(localized: "The calorie target of the day is almost reached, there is no room for another meal.")
        case .nothing, .options:
            String(localized: "There are no fitting options yet. They come from your lunches and dinners of the last 4 weeks and from recipes that fit into what is left.")
        }
    }
}

/// What the page is, and where its norms come from: "Data sources", as under the norms of the day.
private struct GapsNote: View {
    @State private var page: ServicePage?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("This is a calculation from your past food and reference values, not medical advice.")
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
            Button("Data sources") { page = .sources }.buttonStyle(.capsule(.field))
        }
        .servicePage($page)
    }
}

/// One option, its portion to change, and the others.
private struct GapsOptionView: View {
    let plan: GapsPlan
    let option: GapsOption
    let others: [GapsOption]
    let pick: (String) -> Void
    @Environment(AppModel.self) private var app
    /// One for each item, as typed; that of one taken whole is not shown.
    @State private var grams: [NumberInput]
    @State private var isSaving = false

    init(plan: GapsPlan, option: GapsOption, others: [GapsOption], pick: @escaping (String) -> Void) {
        self.plan = plan; self.option = option; self.others = others; self.pick = pick
        _grams = State(initialValue: option.items.map { NumberInput($0.grams.map { $0.rounded() }, limit: 10000, digits: 0) })
    }

    private var meal: Meal { GapsPlan.meal(plan.day) }
    private var outcome: GapsOutcome { GapsOutcome(plan, option, grams: grams.map(\.value)) }

    var body: some View {
        let o = outcome
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s4) {
                VStack(alignment: .leading, spacing: Space.s1) {
                    Text(verbatim: GapsText.head(plan.day, meal: meal)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                    Text(verbatim: option.title).font(Typo.section).foregroundStyle(Theme.ink).accessibilityAddTraits(.isHeader)
                    Text(verbatim: GapsText.origin(option, today: plan.day.today)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                }
                calories(o).card()
                vitamins(o).card()
                portion(o).card()
                if !others.isEmpty { otherOptions.card() }
                GapsNote()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.s5)
            .padding(.vertical, Space.s4)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom) {
            PinnedBar {
                Button { Task { await save(o) } } label: {
                    Text(verbatim: meal.logTitle + " · " + GapsText.kcal(o.kcal, isEstimate: o.isEstimate)).frame(maxWidth: .infinity)
                }
                .buttonStyle(.capsule(.action))
                .disabled(isSaving || o.items.isEmpty)
                .accessibilityIdentifier("gaps-log")
            }
        }
    }

    // MARK: The calories of the day

    private func calories(_ o: GapsOutcome) -> some View {
        let eaten = NumberText.app.marked(o.eaten, .sum(isIncomplete: o.isEatenIncomplete))
        let after = NumberText.app.marked(o.after, .sum(isIncomplete: o.isEatenIncomplete, hasEstimates: o.isEstimate))
        let of = String(localized: "of \(NumberText.app(o.goal))")
        return VStack(alignment: .leading, spacing: Space.s2) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                    Text("Calories of the day").font(Typo.caption).foregroundStyle(Theme.ink)
                    Spacer(minLength: Space.s2)
                    change(eaten.text, after.text, of + "\u{A0}" + Wording.kcal)
                }
                VStack(alignment: .leading, spacing: Space.s1) {
                    Text("Calories of the day").font(Typo.caption).foregroundStyle(Theme.ink)
                    change(eaten.text, after.text, of + "\u{A0}" + Wording.kcal)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Calories of the day"))
            .accessibilityValue(Text(verbatim: String(localized: "now \(Wording.spoken(eaten, Wording.spokenKcal)), then \(Wording.spoken(after, Wording.spokenKcal))")
                + ", " + of))
            PlanBar(eaten: o.eaten, adds: o.kcal, goal: o.goal)
            if o.after > o.goal {
                Text(verbatim: String(localized: "After this you will be \(NumberText.app(o.after - o.goal)) kcal over target"))
                    .font(Typo.micro)
                    .foregroundStyle(Theme.over)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "1 650 → 2 200 of 2 300 kcal", the new one bold.
    private func change(_ from: String, _ to: String, _ tail: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            Text(verbatim: from + " →").numberStyle(.s).foregroundStyle(Theme.ink2)
            Text(verbatim: to).numberStyle(.s).fontWeight(.bold).foregroundStyle(Theme.ink)
            if let tail { Text(verbatim: tail).font(Typo.micro).foregroundStyle(Theme.ink2) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    // MARK: The vitamins

    private func vitamins(_ o: GapsOutcome) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
                Text(verbatim: "\(o.before) → \(o.reached)").numberStyle(.l).foregroundStyle(Theme.ink)
                Text(verbatim: String(localized: "of \(o.counted) will reach the norm")).font(Typo.rowSub).foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: String(localized: "now \(String(o.before)), then \(String(o.reached))") + ", "
                + String(localized: "of \(o.counted) will reach the norm")))
            CombView(table: plan.table, height: 72, after: o.then)
            legend
            VStack(spacing: 0) {
                ForEach(o.lines) { line in
                    HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: line.name).font(Typo.rowTitle).foregroundStyle(Theme.ink)
                            if let warning = line.warning { Text(verbatim: warning).font(Typo.rowSub).foregroundStyle(Theme.over) }
                        }
                        Spacer(minLength: Space.s2)
                        change(line.from, line.to, line.tail)
                    }
                    .padding(.vertical, Space.s2)
                    .frame(minHeight: Space.tap)
                    .hairline(line.id != o.lines.first?.id)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: line.name + (line.warning.map { ", " + $0 } ?? "")))
                    .accessibilityValue(Text(verbatim: line.spoken))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// What the colours of the comb say.
    private var legend: some View {
        let items = Group {
            swatch(Theme.part, String(localized: "now"))
            swatch(Theme.ok, String(localized: "will be added"))
            Text("the line is the norm")
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.s4) { items }
            VStack(alignment: .leading, spacing: Space.s1) { items }
        }
        .font(Typo.micro)
        .foregroundStyle(Theme.ink2)
        .accessibilityHidden(true)
    }
    private func swatch(_ color: Color, _ text: String) -> some View {
        HStack(spacing: Space.s1) {
            RoundedRectangle(cornerRadius: 3).fill(color).frame(width: 10, height: 10)
            Text(verbatim: text)
        }
    }

    // MARK: The portion

    private func portion(_ o: GapsOutcome) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            SectionHeader(String(localized: "What is in the portion")) {
                Text(verbatim: GapsText.kcal(o.kcal, isEstimate: o.isEstimate)).numberStyle(.m).foregroundStyle(Theme.ink)
            }
            ForEach(option.items.indices, id: \.self) { n in
                let item = option.items[n]
                if item.grams != nil {
                    NumberRow(title: item.name, input: $grams[n], unit: item.unit == "ml" ? Wording.milliliter : Wording.gram,
                              detail: kcal(item.weighing(grams[n].value ?? 0)), prompt: "0")
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: Space.s3) {
                        Text(verbatim: item.name).font(Typo.rowTitle).foregroundStyle(Theme.ink)
                        Spacer(minLength: Space.s2)
                        Text(verbatim: kcal(item)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                    }
                    .frame(minHeight: Space.tap)
                    .accessibilityElement(children: .combine)
                }
            }
            if !o.unknown.isEmpty {
                Text(verbatim: String(localized: "Vitamins unknown: \(o.unknown.joined(separator: ", "))")).font(Typo.micro).foregroundStyle(Theme.ink2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// "≈ 230 kcal": the calories of one part in its amount.
    private func kcal(_ item: GapsItem) -> String {
        NumberText.app.marked(item.nutrients.kcal, .entry(isEstimated: item.isEstimated)).text + "\u{A0}" + Wording.kcal
    }

    // MARK: The others

    private var otherOptions: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(String(localized: "Other options"))
            ForEach(others) { other in
                Button { pick(other.id) } label: {
                    HStack(spacing: Space.s3) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: other.title).font(Typo.rowTitle).foregroundStyle(Theme.ink)
                            Text(verbatim: GapsText.short(other, plan: plan)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(Typo.caption).foregroundStyle(Theme.ink3).accessibilityHidden(true)
                    }
                    .padding(.vertical, Space.s2)
                    .frame(minHeight: Space.tap)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hairline(other.id != others.first?.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Logging

    private func save(_ o: GapsOutcome) async {
        guard !isSaving, !o.items.isEmpty else { return }
        isSaving = true
        let entries = o.items.map { $0.entry(date: plan.day.date, meal: meal) }
        if await app.log(entries) { app.router.sheet = nil } else { isSaving = false }
    }
}

/// The calories of the day: what is eaten, light what the meal adds, the mark of the target when it goes over.
private struct PlanBar: View {
    let eaten: Double
    let adds: Double
    let goal: Double

    var body: some View {
        Canvas { context, box in
            let scale = max(goal, eaten + adds)
            func x(_ v: Double) -> CGFloat { scale > 0 ? box.width * max(0, v) / scale : 0 }
            let whole = Path(roundedRect: CGRect(origin: .zero, size: box), cornerRadius: 4)
            context.fill(whole, with: .color(Theme.ink.opacity(0.09)))
            var inside = context
            inside.clip(to: whole)
            inside.fill(Path(CGRect(x: 0, y: 0, width: x(eaten), height: box.height)), with: .color(Theme.yolk))
            inside.fill(Path(CGRect(x: x(eaten), y: 0, width: x(adds), height: box.height)), with: .color(Theme.yolk.opacity(0.45)))
            if eaten + adds > goal { inside.fill(Path(CGRect(x: x(goal) - 1, y: 0, width: 2, height: box.height)), with: .color(Theme.overFill)) }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// "What fills the gaps · 650 kcal left. Options from your own food", under the vitamins of today. Only where it is worth offering
/// (`GapsPlan.canOffer`), and never without a network: the page asks the server.
struct GapsLink: View {
    let day: DiaryDay
    /// Inside a sheet with its own navigation the page is pushed; elsewhere it opens as a sheet.
    var isPushed = false
    @Environment(AppModel.self) private var app

    var body: some View {
        if GapsPlan.canOffer(day, isOnline: app.isOnline) {
            Group {
                if isPushed {
                    NavigationLink { GapsScreen() } label: { label }
                } else {
                    Button { app.router.sheet = .gaps } label: { label }
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("gaps")
        }
    }
    private var label: some View {
        HStack(spacing: Space.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text("What fills the gaps").font(Typo.rowTitle).foregroundStyle(Theme.ink)
                Text(verbatim: GapsText.link(day)).font(Typo.rowSub).foregroundStyle(Theme.ink2)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(Typo.caption).foregroundStyle(Theme.ink3).accessibilityHidden(true)
        }
        .frame(minHeight: Space.tap)
        .contentShape(Rectangle())
    }
}

#Preview("What fills the gaps") { GapsSheet().demo() }
