import NutriKit
import SwiftUI

/// The camera that reads barcodes, one product after another. Without a camera: a field for the digits.
struct ScannerScreen: View {
    let day: DiaryDay?
    let actions: AddActions

    /// What is known about the last code.
    private enum Answer: Hashable, Identifiable {
        /// The id of the entry it becomes: "Log" pressed twice logs it once, the same product scanned again is another entry.
        case found(Food, entryID: String)
        case unknown(String)
        case failed(String, reason: String)
        var id: Self { self }
    }
    @State private var state: BarcodeScannerState?
    @State private var answer: Answer?
    @State private var isSearching = false
    @State private var isTyping = false
    @State private var isLit = false
    @State private var logged = 0
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationStack {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
                .navigationTitle(logged == 0 ? Text("Scanner") : Text("Logged: \(logged)"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { close() } label: { if logged == 0 { Text("Close") } else { Text("Done") } }
                    }
                }
        }
        .task { await prepare() }
        .onDisappear { Torch.set(false) }
        .sheet(item: $answer) { answer in sheet(answer).sheetNotices() }
        .sheet(isPresented: $isTyping) {
            DigitsForm { code in
                isTyping = false
                Task { await look(code) }
            }
            .padding(Space.s5)
            .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case nil, .needsCamera:
            ProgressView()
        case .ready:
            BarcodeScannerView(isScanning: answer == nil && !isTyping && !isSearching) { code in
                Task { await look(code) }
            } onFailure: { _ in
                state = .noCamera(.noCamera)
            }
            .ignoresSafeArea(edges: .bottom)
            .accessibilityLabel(Text("Point the camera at the barcode"))
            .overlay { if isSearching { ProgressView().controlSize(.large) } else { ScanFrame() } }
            // Over the picture of the camera everything is light on dark.
            .overlay(alignment: .bottom) { controls.environment(\.colorScheme, .dark) }
        case .unsupported:
            digits(Text("This iPhone cannot read barcodes with the camera. Enter the digits under the barcode."))
        case .noCamera(let access):
            CameraUnavailableView(access: access, picture: Picture.barcode.rawValue) {
                DigitsForm { code in Task { await look(code) } }
            }
            .padding(.horizontal, Space.s5)
        }
    }
    private func digits(_ text: Text) -> some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            LargePicture(picture: .barcode).frame(maxWidth: .infinity)
            text.font(Typo.rowSub).foregroundStyle(Theme.ink2)
            DigitsForm { code in Task { await look(code) } }
            Spacer(minLength: 0)
        }
        .padding(Space.s5)
        .overlay { if isSearching { ProgressView() } }
    }

    private var controls: some View {
        VStack(spacing: Space.s4) {
            Text("Point the camera at the barcode")
                .font(Typo.rowTitle)
                .padding(.horizontal, Space.s5)
                .frame(minHeight: Space.tap)
                .glassCapsule()
                .accessibilityHidden(true)
            HStack(spacing: Space.s3) {
                control("Enter the digits", "keyboard") { isTyping = true }
                if Torch.isAvailable {
                    control(isLit ? "Turn the light off" : "Turn the light on", isLit ? "flashlight.on.fill" : "flashlight.off.fill") { isLit = Torch.set(!isLit) }
                }
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(Space.s5)
    }
    private func control(_ title: LocalizedStringKey, _ image: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: image)
                .font(Typo.rowSub.weight(.semibold))
                .padding(.horizontal, Space.s4)
                .frame(minHeight: Space.tap)
                .contentShape(Capsule())
                .glassCapsule()
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func sheet(_ answer: Answer) -> some View {
        let target = app.addTarget
        switch answer {
        case .found(let food, let entryID):
            AmountSheet(food: food, actionTitle: target.meal.logTitle, meal: target.meal, day: currentDay) { grams in
                Task {
                    let entry = NewEntry.food(food, grams: grams, date: target.date, meal: target.meal, source: .barcode, id: entryID)
                    guard await app.log([entry]), self.answer == answer else { return }
                    logged += 1
                    self.answer = nil
                }
            }
        case .unknown(let code):
            UnknownBarcode(code: code, open: actions.open)
                .presentationDetents([.medium, .large])
        case .failed(let code, let reason):
            ContentUnavailableView {
                Label("The product was not looked up", systemImage: "wifi.exclamationmark")
            } description: {
                Text("\(reason) Try again later, or log only the calories now.")
            } actions: {
                Button("Retry") {
                    self.answer = nil
                    Task { await look(code) }
                }
                .buttonStyle(.capsule)
                Button("Quick entry") { actions.open(.quick(name: "")) }.buttonStyle(.capsule(.field))
            }
            .presentationDetents([.medium, .large])
        }
    }
    /// After the first product the day on the screen is newer than the one the scanner was opened with.
    private var currentDay: DiaryDay? { app.day?.day.date == app.addTarget.date ? app.day?.day : day }

    private func prepare() async {
        let camera = app.platform.camera
        state = .current(camera.access)
        if state == .needsCamera { state = .current(await camera.request()) }
    }
    private func look(_ code: String) async {
        guard let store = app.store, !isSearching else { return }
        isSearching = true
        defer { isSearching = false }
        app.play(.barcodeFound)
        do {
            guard var food = try await store.food(barcode: code) else { return answer = .unknown(code) }
            food.lastGrams = await store.recentFoods()?.value.first { $0.id == food.id }?.lastGrams ?? food.lastGrams
            answer = .found(food, entryID: LocalID.make())
        } catch {
            if let reason = ErrorText.optional(error) { answer = .failed(code, reason: reason + (reason.hasSuffix(".") ? "" : ".")) }
        }
    }
    private func close() {
        actions.close()
        if logged > 0 { app.openDiary(app.addTarget.date) }
    }
}

/// Four corners around the place for the barcode.
private struct ScanFrame: View {
    var body: some View {
        Corners()
            .stroke(Theme.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            .environment(\.colorScheme, .dark)
            .frame(maxWidth: 300)
            .frame(height: 170)
            .padding(.horizontal, Space.s8)
            .accessibilityHidden(true)
    }
    private struct Corners: Shape {
        func path(in rect: CGRect) -> Path {
            let arm: CGFloat = 28
            var p = Path()
            for (x, dx) in [(rect.minX, arm), (rect.maxX, -arm)] {
                for (y, dy) in [(rect.minY, arm), (rect.maxY, -arm)] {
                    p.move(to: CGPoint(x: x + dx, y: y))
                    p.addLine(to: CGPoint(x: x, y: y))
                    p.addLine(to: CGPoint(x: x, y: y + dy))
                }
            }
            return p
        }
    }
}

/// The digits under the barcode, typed by hand. A mistyped code is noticed by its last digit.
private struct DigitsForm: View {
    let find: (String) -> Void
    @State private var text = ""
    @State private var isWrong = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            TextField("Digits under the barcode", text: $text)
                .keyboardType(.numberPad)
                .font(Typo.rowTitle)
                .padding(.horizontal, Space.s4)
                .frame(minHeight: Space.row)
                .background(Theme.field, in: RoundedRectangle(cornerRadius: Radius.r2, style: .continuous))
                .onChange(of: text) { isWrong = false }
            if isWrong { FieldProblem(text: String(localized: "Check the digits: there is no such barcode.")) }
            Button("Find") {
                if let code = RetailCode.checked(text) { find(code) } else { isWrong = true }
            }
            .buttonStyle(.capsule(.action))
            .disabled(text.isEmpty)
        }
        .foregroundStyle(Theme.ink)
    }
}

#Preview("Scanner") { ScannerScreen(day: .sample, actions: AddActions(open: { _ in }, close: {}, log: { _ in true })).demo() }
