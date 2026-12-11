import NutriKit
import PhotosUI
import SwiftUI

/// A nutrition label: the camera, reading on the phone, a question when the label does not say for how many grams, then the form to check.
struct LabelScreen: View {
    /// From the scanner, when nobody knew the product.
    let barcode: String?
    /// Read at once, without the camera.
    var photo: Data?
    let onSaved: (Food) -> Void

    private enum Stage {
        case camera, reading
        case question(LabelReading)
        case form(LabelReading)
    }
    @State private var stage = Stage.camera
    @State private var access: CameraAccess?
    @State private var chosen: PhotosPickerItem?
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.bg)
            .task {
                if let photo {
                    stage = .reading
                    await read(photo)
                }
                access = await app.platform.camera.request()
            }
            .onChange(of: chosen) { _, item in
                guard let item else { return }
                chosen = nil
                Task {
                    stage = .reading
                    await read(try? await item.preparedPhoto(maxSide: PhotoProcessor.readingSide))
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch stage {
        case .camera: camera
        case .reading:
            ProgressView("Reading the label")
        case .question(let reading):
            LabelQuestion(reading: reading, onRetake: retake) { stage = .form($0) }
        case .form(let reading):
            FoodFormSheet(draft: reading.draft(barcode: barcode, language: .app), reading: reading, onRetake: retake, onSaved: onSaved)
        }
    }

    @ViewBuilder
    private var camera: some View {
        switch access {
        case nil:
            ProgressView()
        case .allowed:
            CameraCaptureView(maxSide: PhotoProcessor.readingSide) { photo in
                guard let photo else { return dismiss() }
                stage = .reading
                Task { await read(photo) }
            }
            .ignoresSafeArea()
            .overlay(alignment: .top) {
                Text("The whole nutrition table")
                    .font(Typo.rowTitle)
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, Space.s5)
                    .frame(minHeight: Space.tap)
                    .glassCapsule()
                    .environment(\.colorScheme, .dark)
                    .padding(.top, Space.s8 + Space.s6)
                    .allowsHitTesting(false)
            }
        case .some(let access):
            NavigationStack {
                CameraUnavailableView(access: access, picture: Picture.photo.rawValue) {
                    PhotosPicker(selection: $chosen, matching: .images) { Text("Choose a photo") }
                        .buttonStyle(.capsule)
                    Button("Enter by hand") { stage = .form(LabelReading()) }.buttonStyle(.capsule(.field))
                }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
        }
    }

    private func retake() { stage = .camera }
    /// nil or an unreadable photo: the empty form, which says so.
    private func read(_ photo: Data?) async {
        var lines: [OCRLine] = []
        if let photo { lines = (try? await app.platform.labels.recognizeText(in: photo)) ?? [] }
        let reading = LabelParser.read(lines)
        stage = reading.needsAnswer ? .question(reading) : .form(reading)
    }
}

/// "Per 100 g or per portion?" and the weight of the portion: without the answer the numbers of the label are not used.
private struct LabelQuestion: View {
    private enum Basis: Hashable { case hundredGrams, hundredMilliliters, portion }

    let reading: LabelReading
    let onRetake: () -> Void
    let onDone: (LabelReading) -> Void
    @State private var basis: Basis
    @State private var weight: NumberInput = .amount(nil)
    @State private var unit = FoodBasis.g
    @Environment(\.dismiss) private var dismiss

    init(reading: LabelReading, onRetake: @escaping () -> Void, onDone: @escaping (LabelReading) -> Void) {
        self.reading = reading
        self.onRetake = onRetake
        self.onDone = onDone
        _basis = State(initialValue: reading.issues.contains(.servingWeightUnknown) ? .portion : .hundredGrams)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Nutrient.allCases.filter { reading.printed[$0] != nil }, id: \.self) { nutrient in
                        LabeledContent {
                            Text(verbatim: NumberText.app(reading.printed[nutrient], digits: 2) + "\u{A0}" + (nutrient == .kcal ? Wording.kcal : Wording.gram))
                        } label: {
                            Text(verbatim: nutrient.title)
                        }
                    }
                } header: {
                    Text("On the label")
                }
                .listRowBackground(Theme.surface)
                Section {
                    Picker("These values are", selection: $basis) {
                        Text("per 100 g").tag(Basis.hundredGrams)
                        Text("per 100 ml").tag(Basis.hundredMilliliters)
                        Text("per portion").tag(Basis.portion)
                    }
                    if basis == .portion {
                        NumberRow(title: String(localized: "Weight of one portion"), input: $weight, unit: Wording.unit(unit.rawValue))
                        Picker("Unit", selection: $unit) {
                            Text(verbatim: Wording.gram).tag(FoodBasis.g)
                            Text(verbatim: Wording.milliliter).tag(FoodBasis.ml)
                        }
                        .pickerStyle(.segmented)
                    }
                } footer: {
                    Text("The label does not say it clearly. Look at the package.")
                }
                .listRowBackground(Theme.surface)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("Values for how much?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("Take the photo again", systemImage: "camera", action: onRetake) }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                PinnedBar {
                    Button("Continue") { if let answer { onDone(answer) } }
                        .buttonStyle(.capsule(.action))
                        .disabled(answer == nil)
                }
            }
        }
    }

    private var answer: LabelReading? {
        switch basis {
        case .hundredGrams: reading.printed(for: 100)
        case .hundredMilliliters: reading.printed(for: 100, .ml)
        case .portion: weight.value.map { reading.printed(for: $0, unit) }
        }
    }
}

#Preview("Label") { LabelScreen(barcode: nil) { _ in }.demo() }
