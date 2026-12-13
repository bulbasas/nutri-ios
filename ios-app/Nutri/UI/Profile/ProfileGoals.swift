import NutriKit
import SwiftUI

/// "Daily targets": typed by hand or taken from the calculation.
struct ProfileGoalsScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var draft = GoalDraft(nil)
    @State private var isLoaded = false
    @State private var isSaving = false
    @State private var failure: String?
    /// The saved targets, as they are on the server now: "Count activity" belongs to them and is switched at once, without "Save".
    @State private var saved: Goals?
    @State private var mode = ActivityMode.off
    @State private var isSwitching = false
    @State private var activityNote: String?

    var body: some View {
        Form {
            Section {
                ForEach(GoalDraft.fields, id: \.self) { nutrient in
                    ProfileNumberRow(title: nutrient.title, unit: nutrient == .kcal ? Wording.kcal : Wording.gram, text: binding(nutrient), input: draft.input(nutrient),
                                     allowed: GoalDraft.allowed(nutrient))
                }
            } header: {
                LargePicture(picture: .goal).frame(maxWidth: .infinity).padding(.bottom, Space.s2)
            } footer: {
                VStack(alignment: .leading, spacing: Space.s1) {
                    if draft.isVeryLow {
                        Text("\(NumberText.app(draft.input(.kcal).value)) kcal a day is very little, under 1200. This is self-tracking, not medical advice: talk to a doctor.")
                            .foregroundStyle(Theme.over)
                    }
                    if let sum = draft.kcalFromMacros { Text("Protein, fat and carbs give \(NumberText.app(sum)) kcal together.") }
                    Text("An empty field is a nutrient without a target. The targets count from today.")
                    if let failure { Text(verbatim: failure).foregroundStyle(Theme.over) }
                }
            }
            if let kcal = draft.input(.kcal).value { plans(kcal) }
            Section {
                NavigationLink { ProfileCalculatorScreen { draft = GoalDraft($0) } } label: {
                    Label("Calculate", systemImage: "function").foregroundStyle(Theme.ink)
                }
            } footer: {
                FormulaNote()
            }
            activity
            FormulaSourceRow()
        }
        .profileForm("Daily targets")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }.disabled(draft.goals == nil || isSaving)
            }
        }
        .task {
            guard !isLoaded else { return }
            isLoaded = true
            // The saved target: today's one may have what was burned in it.
            saved = await app.store?.day().day.savedGoals ?? app.day?.day.savedGoals
            draft = GoalDraft(saved)
            mode = saved?.activity ?? .off
        }
    }
    private var activity: some View {
        Section {
            Picker("Count activity", selection: Binding(get: { mode }, set: { new in Task { await count(new) } })) {
                Text("No").tag(ActivityMode.off)
                Text("Half of what is burned").tag(ActivityMode.half)
                Text("All that is burned").tag(ActivityMode.full)
            }
            .disabled(isSwitching || saved?.kcal == nil)
            .accessibilityIdentifier("count-activity")
        } footer: {
            VStack(alignment: .leading, spacing: Space.s1) {
                if let activityNote { Text(verbatim: activityNote) }
                if saved?.kcal == nil {
                    Text("Set a calorie target first.")
                } else {
                    Text("What is burned each day comes from Apple Health and is kept in your nutri account, one number a day. An AI you connected will see it too. The target is then that of a sedentary lifestyle, and what is burned is added to it day by day.")
                }
            }
        }
    }
    private func count(_ new: ActivityMode) async {
        guard new != mode else { return }
        let old = mode
        mode = new
        isSwitching = true
        defer { isSwitching = false }
        do {
            guard let answer = try await app.countActivity(new) else { mode = old; return }
            if let g = answer.goals { saved = g; draft = GoalDraft(g) }
            activityNote = answer.targetChange.map { String(localized: "Target: \(NumberText.app($0.from)) → \(NumberText.app($0.to)) kcal") }
            failure = nil
            app.play(.saved)
        } catch {
            mode = old
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }
    /// The same four as on "Today". A tap fills the fields, "Save" keeps them.
    private func plans(_ kcal: Double) -> some View {
        Section {
            ForEach(MacroPlan.allCases) { plan in
                Button {
                    draft.take(plan)
                    failure = nil
                } label: { PlanRow(plan: plan, kcal: kcal, isChosen: plan == draft.plan) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("plan-" + plan.rawValue)
            }
        } header: {
            Text("How to share the calories")
        }
    }
    private func binding(_ nutrient: Nutrient) -> Binding<String> {
        Binding(get: { draft.texts[nutrient] ?? "" }, set: { draft.texts[nutrient] = $0; failure = nil })
    }
    private func save() async {
        guard let goals = draft.goals, let store = app.store else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await store.setGoals(goals)
            app.play(.saved)
            dismiss()
        } catch {
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }
}

/// Always next to the calculation, here and on the card of the first day: what it is and what it is not.
struct FormulaNote: View {
    var body: some View {
        Text("Calculated with the Mifflin–St Jeor equation (1990), adjusted for activity and pace. This is a guide, not a prescription: check with a doctor before you change your diet.")
    }
}

private enum FormulaSource {
    static let equation = URL(string: "https://doi.org/10.1093/ajcn/51.2.241")!
    static let activity = URL(string: "https://www.fao.org/4/y5686e/y5686e07.htm")!
    static let pace = URL(string: "https://doi.org/10.1093/ajcn/6.5.542")!
}

private struct FormulaSourceRow: View {
    var body: some View {
        Section {
            Link(destination: FormulaSource.equation) {
                Label("Source of the equation", systemImage: "arrow.up.right.square").foregroundStyle(Theme.ink).frame(minHeight: Space.tap)
            }
        }
    }
}

/// The calculation: the data of the person, the pace, the answer of the server, "Use these".
private struct ProfileCalculatorScreen: View {
    let apply: (Goals) -> Void
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var person = PersonDraft(nil)
    @State private var weight = ""
    @State private var pace = GoalPace.keep
    @State private var answer: GoalSuggestion?
    @State private var failure: String?
    @State private var isWorking = false
    @State private var isLoaded = false

    private var weightInput: ProfileInput { ProfileInput(weight, in: 30...300) }
    private var calculation: GoalCalculation? { person.isValid ? person.calculation(weight: weightInput.value, pace: pace) : nil }

    var body: some View {
        Form {
            Section {
                PersonRows(person: $person, showsGoalWeight: false)
                ProfileNumberRow(title: String(localized: "Weight"), unit: String(localized: "kg"), text: $weight, input: weightInput, allowed: 30...300, isWhole: false)
                Picker("Pace", selection: $pace) { ForEach(GoalPace.allCases) { Text(verbatim: $0.title).tag($0) } }
            } footer: {
                Text("Sex, year of birth, height and activity are saved in your profile. The weight is used only for the calculation.")
            }
            Section {
                Button { Task { await calculate() } } label: {
                    HStack {
                        Text("Calculate").font(Typo.button)
                        Spacer(minLength: 0)
                        if isWorking { ProgressView() }
                    }
                    .foregroundStyle(calculation == nil ? Theme.ink3 : Theme.ink)
                }
                .disabled(calculation == nil || isWorking)
            } footer: {
                VStack(alignment: .leading, spacing: Space.s1) {
                    if let failure { Text(verbatim: failure).foregroundStyle(Theme.over) }
                    FormulaNote()
                }
            }
            if let answer { result(answer) }
            FormulaSourceRow()
            explanation
        }
        .profileForm("Calculation")
        .onChange(of: person) { answer = nil }
        .onChange(of: weight) { answer = nil }
        .onChange(of: pace) { answer = nil }
        .task {
            guard !isLoaded else { return }
            isLoaded = true
            person = PersonDraft(app.me?.user)
            if person.activity == nil { person.activity = ActivityLevel.light.rawValue }
            weight = ProfileInput.text(await app.store?.progress()?.value.weight.latest?.kg, digits: 1)
        }
    }

    private func result(_ answer: GoalSuggestion) -> some View {
        Section {
            row(String(localized: "At rest"), answer.bmr, Wording.kcal)
            row(String(localized: "With activity"), answer.tdee, Wording.kcal)
            ForEach(GoalDraft.fields, id: \.self) { nutrient in
                if let value = answer.goals[nutrient] { row(nutrient.title, value, nutrient == .kcal ? Wording.kcal : Wording.gram) }
            }
            Button("Use these") {
                apply(answer.goals)
                dismiss()
            }
            .font(Typo.button)
            .foregroundStyle(Theme.ink)
        } header: {
            Text("Estimate")
        } footer: {
            VStack(alignment: .leading, spacing: Space.s1) {
                if answer.activityCounted { Text("Activity is counted day by day, so this is for a sedentary lifestyle (1.2).") }
                if answer.isRaisedToTheFloor { Text("nutri does not suggest less than 1200 kcal a day, so the estimate was raised to it.") }
                Text("Nothing is saved yet: you can change the numbers before you save them.")
            }
        }
    }
    private func row(_ title: String, _ value: Double, _ unit: String) -> some View {
        LabeledContent { Text(verbatim: "≈\u{A0}" + NumberText.app(value) + "\u{A0}" + unit).monospacedDigit() } label: { Text(verbatim: title) }
            .foregroundStyle(Theme.ink)
    }

    private var explanation: some View {
        Section {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: Space.s3) {
                    Text("At rest: 10 × weight + 6.25 × height − 5 × age, plus 5 for men or minus 161 for women.")
                    Text("The result is multiplied by the level of everyday activity.")
                    Text("The pace counts 7700 kcal for a kilogram of weight. It is a rough figure: in practice weight usually changes more slowly.")
                    Text("Protein 1.6 g per kilogram, fat 30% of the energy, the rest carbs: starting values of nutri, you can change them.")
                }
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
                Link("Activity levels: FAO, WHO, UNU (2004)", destination: FormulaSource.activity).frame(minHeight: Space.tap)
                Link("Energy of a kilogram: Wishnofsky (1958)", destination: FormulaSource.pace).frame(minHeight: Space.tap)
            } label: { Text("How it is counted") }
                .foregroundStyle(Theme.ink)
                .tint(Theme.ink)
        }
    }

    private func calculate() async {
        guard let calculation else { return }
        isWorking = true
        failure = nil
        defer { isWorking = false }
        do {
            if let user = app.me?.user, let change = person.change(from: user) { _ = try await app.session.updateProfile(change) }
            answer = try await app.session.api.calculateGoals(calculation)
        } catch {
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }
}

// MARK: - About the person

/// The rows both "About you" and the calculation have.
private struct PersonRows: View {
    @Binding var person: PersonDraft
    let showsGoalWeight: Bool

    var body: some View {
        Picker("Sex", selection: $person.sex) {
            Text(verbatim: "—").tag(Sex?.none)
            Text("Male").tag(Sex?.some(.male))
            Text("Female").tag(Sex?.some(.female))
        }
        ProfileNumberRow(title: String(localized: "Year of birth"), unit: "", text: $person.birthYear, input: person.yearInput, allowed: PersonDraft.years, isYear: true)
        ProfileNumberRow(title: String(localized: "Height"), unit: String(localized: "cm"), text: $person.height, input: person.heightInput, allowed: PersonDraft.heights,
                         isWhole: false)
        Picker("Activity", selection: $person.activity) {
            Text(verbatim: "—").tag(Double?.none)
            ForEach(ActivityLevel.choices(current: person.activity)) { Text(verbatim: $0.title).tag(Double?.some($0.rawValue)) }
        }
        if showsGoalWeight {
            ProfileNumberRow(title: String(localized: "Target weight"), unit: String(localized: "kg"), text: $person.goalWeight, input: person.goalWeightInput,
                             allowed: PersonDraft.goalWeights, isWhole: false)
        }
    }
}

/// "About you": everything may stay empty.
struct ProfilePersonScreen: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var person = PersonDraft(nil)
    @State private var isLoaded = false
    @State private var isSaving = false
    @State private var failure: String?

    private var change: ProfileChange? { app.me.flatMap { person.change(from: $0.user) } }

    var body: some View {
        Form {
            Section {
                PersonRows(person: $person, showsGoalWeight: true)
            } footer: {
                VStack(alignment: .leading, spacing: Space.s1) {
                    Text("These are used to calculate the targets. Any field may stay empty.")
                    if let failure { Text(verbatim: failure).foregroundStyle(Theme.over) }
                }
            }
            zone
        }
        .profileForm("About you")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await save() } }.disabled(change == nil || !person.isValid || isSaving)
            }
        }
        .task {
            guard !isLoaded else { return }
            isLoaded = true
            person = PersonDraft(app.me?.user)
        }
    }

    private var zone: some View {
        Section {
            LabeledContent("Time zone", value: app.clock.timeZone.identifier)
            if app.phoneZone.identifier != app.clock.timeZone.identifier {
                Button("Use the time of this iPhone") { Task { await app.useTimeZoneOfPhone() } }
                .foregroundStyle(Theme.ink)
            }
        } footer: {
            Text("A day of the diary begins and ends in this time zone.")
        }
    }

    private func save() async {
        guard let change else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await app.session.updateProfile(change)
            app.play(.saved)
            dismiss()
        } catch {
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }
}

#Preview("Targets") { NavigationStack { ProfileGoalsScreen() }.demo() }
#Preview("Calculation") { NavigationStack { ProfileCalculatorScreen { _ in } }.demo() }
#Preview("About you") { NavigationStack { ProfilePersonScreen() }.demo() }
