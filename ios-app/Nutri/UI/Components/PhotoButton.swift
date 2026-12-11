import PhotosUI
import SwiftUI

/// One photo from the camera or from the library, ready to send. The label is free: a capsule, the photo itself.
///
///     PhotoButton(hasPhoto: entry.photoID != nil) { jpeg in await app.setPhoto(jpeg, of: entry) } onRemove: { ... } label: {
///         Label("Photo", systemImage: "camera")
///     }
struct PhotoButton<Label: View>: View {
    private let hasPhoto: Bool
    private let onPhoto: (Data) async -> Void
    private let onRemove: () -> Void
    private let label: Label
    @Environment(AppModel.self) private var app
    @State private var isTaking = false
    @State private var isChoosing = false
    @State private var isWorking = false
    @State private var access: CameraAccess = .allowed
    @State private var item: PhotosPickerItem?

    init(hasPhoto: Bool, onPhoto: @escaping (Data) async -> Void, onRemove: @escaping () -> Void, @ViewBuilder label: () -> Label) {
        self.hasPhoto = hasPhoto
        self.onPhoto = onPhoto
        self.onRemove = onRemove
        self.label = label()
    }

    var body: some View {
        Menu {
            Button("Take a photo", systemImage: "camera") { Task { await openCamera() } }
            Button("Choose a photo", systemImage: "photo.on.rectangle") { isChoosing = true }
            if hasPhoto { Button("Remove the photo", systemImage: "trash", role: .destructive, action: onRemove) }
        } label: {
            label
                .opacity(isWorking ? 0.4 : 1)
                .overlay { if isWorking { ProgressView() } }
        }
        .disabled(isWorking)
        .photosPicker(isPresented: $isChoosing, selection: $item, matching: .images)
        .onChange(of: item) { _, chosen in if let chosen { Task { await take(chosen) } } }
        .fullScreenCover(isPresented: $isTaking) { camera }
    }

    @ViewBuilder
    private var camera: some View {
        if access == .allowed {
            CameraCaptureView { photo in
                isTaking = false
                if let photo { Task { await use(photo) } }
            }
            .ignoresSafeArea()
        } else {
            NavigationStack {
                CameraUnavailableView(access: access, picture: Picture.photo.rawValue) { EmptyView() }
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { isTaking = false } } }
            }
        }
    }

    private func openCamera() async {
        access = await app.platform.camera.request()
        isTaking = true
    }
    private func take(_ chosen: PhotosPickerItem) async {
        isWorking = true
        defer { isWorking = false }
        item = nil
        guard let photo = try? await chosen.preparedPhoto() else {
            app.notice = UndoNotice(String(localized: "This photo cannot be used. Choose another one."))
            app.play(.failed)
            return
        }
        await onPhoto(photo)
    }
    private func use(_ photo: Data) async {
        isWorking = true
        defer { isWorking = false }
        await onPhoto(photo)
    }
}
