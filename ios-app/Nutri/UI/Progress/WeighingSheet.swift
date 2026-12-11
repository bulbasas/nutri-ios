import NutriKit
import SwiftUI

/// What the form of the weight opens with. `date` is the day, today by default.
struct WeighingTarget: Identifiable, Hashable, Sendable {
    var date: DiaryDate
    var id: DiaryDate { date }
}

/// The weight of a day: one number and a date. Works without a network.
struct WeighingSheet: View {
    let target: WeighingTarget
    let model: ProgressModel

    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var moment = Date()
    @State private var isSaving = false
    /// Why the phone could not keep it.
    @State private var failure: String?
    @FocusState private var isTyping: Bool

    private var zone: TimeZone { app.clock.timeZone }
    private var date: DiaryDate { min(DiaryDate(moment, in: zone), app.today) }
    private var answer: WeightInput.Answer { WeightInput.read(text) }
    /// What is logged for the chosen day already.
    private var existing: WeightTrend.Point? { known?.points.first { $0.date == date } }
    private var known: WeightTrend? { model.trend(.all, today: app.today) ?? model.trend(.year, today: app.today) ?? model.trend(.quarter, today: app.today) ?? model.trend(.month, today: app.today) }
    private var last: Double? { known?.latest?.kg ?? model.lastWeight(today: app.today) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    field
                    DatePicker("Day", selection: $moment, in: ...app.clock.now(), displayedComponents: .date)
                        .environment(\.timeZone, zone)
                } footer: { note }
                if existing != nil {
                    Section {
                        Button("Delete this weighing", role: .destructive) { Task { await delete() } }
                            .foregroundStyle(Theme.danger)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(!isGood || isSaving)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            moment = min(target.date.moment(hour: 12, in: zone), app.clock.now())
            isTyping = true
        }
    }

    private var isGood: Bool { if case .good = answer { true } else { false } }

    private var field: some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.s2) {
            TextField("Weight", text: $text, prompt: Text(verbatim: NumberText.app(existing?.kg ?? last, digits: 1)))
                .keyboardType(.decimalPad)
                .focused($isTyping)
                .numberStyle(.l)
                .foregroundStyle(Theme.ink)
                .accessibilityLabel(Text("Weight in kilograms"))
            Text("kg")
                .font(Typo.rowTitle)
                .foregroundStyle(Theme.ink2)
                .accessibilityHidden(true)
        }
        .frame(minHeight: Space.row)
    }
    @ViewBuilder
    private var note: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            switch answer {
            case .empty: EmptyView()
            case .wrong: Text("From 25 to 350 kg.").foregroundStyle(Theme.over)
            case .good(let kg):
                if WeightInput.isFar(kg, from: last), let last {
                    Text("The last weighing was \(NumberText.app(last, digits: 1)) kg. Check the number.").foregroundStyle(Theme.over)
                }
            }
            if let failure { Text(verbatim: failure).foregroundStyle(Theme.over) }
            if let existing {
                Text("This day already has \(NumberText.app(existing.kg, digits: 2)) kg. A new number takes its place.")
            }
        }
        .font(Typo.rowSub)
    }

    private func save() async {
        guard case .good(let kg) = answer else { return }
        isSaving = true
        finish(await app.logWeight(kg, on: date))
        isSaving = false
    }
    private func delete() async { finish(await app.deleteWeight(on: date)) }
    private func finish(_ isDone: Bool) {
        if isDone { return dismiss() }
        // The capsule of the tabs is under this sheet.
        failure = app.notice?.text
        app.notice = nil
    }
}

#Preview("Log weight") { WeighingSheet(target: WeighingTarget(date: .sample), model: ProgressModel()).demo() }
