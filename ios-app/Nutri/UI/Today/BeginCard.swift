import NutriKit
import SwiftUI

/// "Your daily target": a new person's way to a calorie target, on the page of today. Five fields, the number, then the plans of `PlanOffer`
/// just below it. Gone when the target is set or the card is closed; "Set a target" under the dial stays. As on the site (Begin.tsx).
/// The number always keeps the weight: another pace is the person's own wish, in the profile.
struct BeginCard: View {
    @Environment(AppModel.self) private var app
    @State private var draft = BeginDraft(nil, weight: nil)
    @State private var isLoaded = false
    /// After the first "Calculate": from then on empty fields are named too.
    @State private var isChecked = false
    @State private var answer: GoalSuggestion?
    @State private var isWorking = false
    /// Why the server did not answer: no network, mostly.
    @State private var failure: String?
    @FocusState private var focus: BeginDraft.Field?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            SectionHeader(String(localized: "Your daily target"), picture: .goal) {
                CloseButton { app.closeBegin() }
                    .accessibilityHint(Text("The target can be set later in the profile"))
            }
            if let answer { result(answer) } else { form }
            FieldProblem(text: failure)
        }
        .card()
        .accessibilityElement(children: .contain)
        .task { await load() }
        .onChange(of: draft) { failure = nil }
    }

    // MARK: The questions

    private var form: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            Text("From these nutri works out roughly how many calories you use in a day. You can close this card and just log food.")
                .font(Typo.rowSub)
                .foregroundStyle(Theme.ink2)
            VStack(spacing: Space.s1) {
                BeginRow(title: String(localized: "Sex"), problem: shown(.sex)) {
                    ChoiceMenu(title: String(localized: "Sex"), value: Self.title(draft.person.sex), isWrong: shown(.sex) != nil) {
                        Picker(String(localized: "Sex"), selection: $draft.person.sex) {
                            Text("Male").tag(Sex?.some(.male))
                            Text("Female").tag(Sex?.some(.female))
                        }
                    }
                }
                BeginRow(title: String(localized: "Year of birth"), problem: shown(.birthYear)) {
                    number(.birthYear, $draft.person.birthYear, title: String(localized: "Year of birth"), unit: "")
                }
                BeginRow(title: String(localized: "Height"), problem: shown(.height)) {
                    number(.height, $draft.person.height, title: String(localized: "Height"), unit: String(localized: "cm"))
                }
                BeginRow(title: String(localized: "Weight"), problem: shown(.weight)) {
                    number(.weight, $draft.weight, title: String(localized: "Weight"), unit: String(localized: "kg"))
                }
                BeginRow(title: String(localized: "Activity"), problem: nil) {
                    ChoiceMenu(title: String(localized: "Activity"), value: Self.title(activity: draft.person.activity), isWrong: false) {
                        Picker(String(localized: "Activity"), selection: $draft.person.activity) {
                            ForEach(ActivityLevel.choices(current: draft.person.activity)) { Text(verbatim: $0.title).tag(Double?.some($0.rawValue)) }
                        }
                    }
                }
            }
            Button { Task { await calculate() } } label: {
                HStack(spacing: Space.s2) {
                    Text("Calculate")
                    if isWorking { ProgressView().tint(Theme.onAction) }
                }
            }
            .buttonStyle(.capsule(.action))
            .disabled(isWorking)
            .accessibilityIdentifier("begin-calculate")
            Text("These are saved in your profile, and the weight in the diary of today.")
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
        }
    }

    /// A field of numbers. Its reason stays unsaid while it is being typed, and an empty one waits for the first "Calculate".
    private func number(_ field: BeginDraft.Field, _ text: Binding<String>, title: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
            TextField(text: text, prompt: Text(verbatim: NumberText.unknown).foregroundStyle(Theme.ink3)) { Text(verbatim: title) }
                .keyboardType(field == .birthYear ? .numberPad : .decimalPad)
                .numberStyle(.s)
                .foregroundStyle(shown(field) == nil ? Theme.ink : Theme.over)
                .focused($focus, equals: field)
                .accessibilityLabel(Text(verbatim: unit.isEmpty ? title : title + ", " + unit))
            if !unit.isEmpty { Text(verbatim: unit).font(Typo.rowSub).foregroundStyle(Theme.ink2).accessibilityHidden(true) }
        }
        .fieldLook(isWrong: shown(field) != nil)
    }

    private func shown(_ field: BeginDraft.Field) -> String? {
        guard let problem = draft.problem(field, thisYear: app.today.year) else { return nil }
        if !isChecked, problem == .missing || focus == field { return nil }
        return draft.message(field, thisYear: app.today.year)
    }

    // MARK: The number

    private func result(_ answer: GoalSuggestion) -> some View {
        let kcal = answer.goals.kcal ?? 0
        return VStack(alignment: .leading, spacing: Space.s3) {
            HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                Text(verbatim: NumberText.app(kcal)).numberStyle(.xl).foregroundStyle(Theme.ink)
                Text(verbatim: Wording.kcal).font(Typo.rowTitle).foregroundStyle(Theme.ink2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: Wording.spokenKcal(kcal)))
            // Raised to the lower limit: then it is not what the person uses.
            if answer.isRaisedToTheFloor {
                NoteBox(String(localized: "nutri does not suggest less than 1200 kcal a day, so the estimate was raised to it."), isWarning: true)
            } else if draft.pace == .keep {
                Text("This is roughly what you use in a day. The target is for keeping your weight.")
                    .font(Typo.rowSub)
                    .foregroundStyle(Theme.ink2)
            }
            Button("Set as target") { Task { await take(kcal) } }
                .buttonStyle(.capsule(.action))
                .disabled(isWorking)
                .accessibilityIdentifier("begin-take")
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s2) { otherButtons }
                VStack(alignment: .leading, spacing: 0) { otherButtons }
            }
            FormulaNote()
                .font(Typo.micro)
                .foregroundStyle(Theme.ink2)
        }
    }
    @ViewBuilder
    private var otherButtons: some View {
        Button("Edit") { answer = nil }.buttonStyle(.capsule(.field))
        Button("Own numbers or another pace") { app.openProfile(.targets) }
            .buttonStyle(.capsule(.field))
            .accessibilityHint(Text("Opens the targets in the profile"))
    }

    // MARK: Work

    private func load() async {
        guard !isLoaded else { return }
        isLoaded = true
        draft = BeginDraft(app.me?.user, weight: await app.store?.progress()?.value.weight.latest?.kg)
    }
    private func calculate() async {
        focus = nil
        isChecked = true
        failure = nil
        guard draft.calculation(thisYear: app.today.year) != nil else {
            AccessibilityNotification.Announcement(String(localized: "Check the marked fields.")).post()
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            answer = try await app.calculateTarget(draft)
            if let kcal = answer?.goals.kcal { AccessibilityNotification.Announcement(Wording.spokenKcal(kcal)).post() }
        } catch {
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }
    private func take(_ kcal: Double) async {
        isWorking = true
        failure = nil
        defer { isWorking = false }
        do { try await app.takeTarget(kcal: kcal) } catch {
            failure = ErrorText.optional(error)
            app.play(.failed)
        }
    }

    private static func title(_ sex: Sex?) -> String {
        switch sex {
        case .male: String(localized: "Male")
        case .female: String(localized: "Female")
        case nil: NumberText.unknown
        }
    }
    private static func title(activity: Double?) -> String { activity.flatMap(ActivityLevel.init(rawValue:))?.title ?? NumberText.unknown }
}

/// One question of the card: the name, the field or the choice, and under them why it cannot be used. From the larger text sizes on the field
/// goes under the name and takes the whole width: next to it a long name would be broken in the middle of a word on a small iPhone.
private struct BeginRow<Control: View>: View {
    let title: String
    let problem: String?
    @ViewBuilder let control: Control
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            if typeSize >= .xxLarge {
                name
                control
            } else {
                HStack(alignment: .center, spacing: Space.s3) {
                    name
                    Spacer(minLength: Space.s2)
                    control.frame(width: width)
                }
            }
            FieldProblem(text: problem)
        }
        .padding(.vertical, Space.s1)
    }
    // The field says it.
    private var name: some View { Text(verbatim: title).font(Typo.rowTitle).foregroundStyle(Theme.ink).accessibilityHidden(true) }
}

/// A choice of a few that looks like a field. Its words wrap with large text, where those of a picker would be cut.
private struct ChoiceMenu<Choices: View>: View {
    let title: String
    let value: String
    let isWrong: Bool
    @ViewBuilder let choices: Choices

    var body: some View {
        Menu { choices } label: {
            HStack(spacing: Space.s1) {
                Text(verbatim: value)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(Typo.micro.weight(.semibold))
                    .foregroundStyle(Theme.ink2)
            }
            .fieldLook(isWrong: isWrong)
        }
        .tint(Theme.ink)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: value))
    }
}

private extension View {
    /// The gray field of the card; its outline turns red when it cannot be used.
    func fieldLook(isWrong: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.r2, style: .continuous)
        return padding(.horizontal, Space.s3)
            .padding(.vertical, Space.s1)
            .frame(maxWidth: .infinity, minHeight: Space.tap, alignment: .leading)
            .background(Theme.field, in: shape)
            .overlay { if isWrong { shape.strokeBorder(Theme.over, lineWidth: Rule.strong) } }
    }
}

#Preview("Your daily target") {
    ScrollView { BeginCard().padding(Space.s5) }
        .background(Theme.bg)
        .demo(.newAccount)
}
#Preview("Your daily target: accessibility size") {
    ScrollView { BeginCard().padding(Space.s5) }
        .background(Theme.bg)
        .demo(.newAccount)
        .dynamicTypeSize(.accessibility3)
}
