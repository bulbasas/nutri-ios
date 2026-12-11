import NutriKit
import SwiftUI

extension MacroPlan {
    var title: String {
        switch self {
        case .balanced: String(localized: "Balanced")
        case .protein: String(localized: "More protein")
        case .lowcarb: String(localized: "Fewer carbs")
        case .keto: String(localized: "Keto")
        }
    }
    var picture: Picture {
        switch self {
        case .balanced: .planBalanced
        case .protein: .planProtein
        case .lowcarb: .planLowcarb
        case .keto: .planKeto
        }
    }
    /// "P 173 · F 77 · C 230 g"
    func gramsText(kcal: Double) -> String {
        let goals = goals(kcal: kcal)
        return String(localized: "P \(NumberText.app(goals.protein)) · F \(NumberText.app(goals.fat)) · C \(NumberText.app(goals.carbs)) g")
    }
    /// The same with the names of the nutrients.
    func spoken(kcal: Double) -> String {
        let goals = goals(kcal: kcal)
        let grams = Nutrient.macros.map { nutrient in String(localized: "\(nutrient.title): \(Wording.spokenGrams(goals[nutrient] ?? 0))") }
        return ([title] + grams).joined(separator: ", ")
    }
}

/// The parts of protein, fat and carbs in their colors. The grams stand next to it in words.
struct PlanShare: View {
    let plan: MacroPlan

    var body: some View {
        GeometryReader { box in
            let free = max(0, box.size.width - 2 * CGFloat(Nutrient.macros.count - 1))
            HStack(spacing: 2) {
                ForEach(Nutrient.macros, id: \.self) { nutrient in
                    nutrient.color.frame(width: free * CGFloat(plan.percent(of: nutrient) ?? 0) / 100)
                }
            }
        }
        .frame(height: 8)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// One plan to pick: its picture, the name, the grams for these calories, the parts. The chosen one has a tick.
struct PlanRow: View {
    let plan: MacroPlan
    let kcal: Double
    var isChosen = false

    var body: some View {
        HStack(alignment: .center, spacing: Space.s3) {
            SectionPicture(picture: plan.picture)
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: plan.title).font(Typo.rowTitle).foregroundStyle(Theme.ink)
                Text(verbatim: plan.gramsText(kcal: kcal)).font(Typo.rowSub).foregroundStyle(Theme.ink2).monospacedDigit()
                PlanShare(plan: plan).frame(maxWidth: 180)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if isChosen { Image(systemName: "checkmark.circle.fill").font(Typo.rowTitle).foregroundStyle(Theme.ok) }
        }
        .padding(.vertical, Space.s2)
        .frame(maxWidth: .infinity, minHeight: Space.row, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: plan.spoken(kcal: kcal)))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// On "Today", while calories have a target and protein, fat and carbs have none: one tap shares the calories. Nothing is set by itself.
struct PlanOffer: View {
    let kcal: Double
    let pick: (MacroPlan) async -> Void
    let setOwn: () -> Void
    @State private var isWorking = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text("How to share the calories")
                .font(Typo.section)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            Text("The target is \(NumberText.app(kcal)) kcal. Pick a plan, and the targets for protein, fat and carbs appear here. You can change them in the profile.")
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
            VStack(spacing: 0) {
                ForEach(MacroPlan.allCases) { plan in
                    Button { take(plan) } label: { PlanRow(plan: plan, kcal: kcal).hairline(plan != MacroPlan.allCases.first) }
                        .buttonStyle(.row)
                        .accessibilityIdentifier("plan-" + plan.rawValue)
                }
            }
            .disabled(isWorking)
            Button("Set my own grams", action: setOwn).buttonStyle(.capsule(.field))
            Text("This is self-tracking, not medical advice.").font(Typo.micro).foregroundStyle(Theme.ink2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func take(_ plan: MacroPlan) {
        isWorking = true
        Task {
            await pick(plan)
            isWorking = false
        }
    }
}

#Preview("Plans") {
    ScrollView {
        VStack(spacing: Space.s4) {
            PlanOffer(kcal: 2300, pick: { _ in }, setOwn: {})
            PlanRow(plan: .protein, kcal: 2300, isChosen: true).card()
        }
        .padding(Space.s5)
    }
    .background(Theme.bg)
}
