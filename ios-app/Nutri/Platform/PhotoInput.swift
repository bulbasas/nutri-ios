import ImageIO
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Makes a photo ready: upright, not larger than needed, JPEG, and without the place, the time and the phone it was taken with.
enum PhotoProcessor {
    enum Failure: Error { case notAnImage }

    /// For the server, as the web app does it.
    static let uploadSide = 1600
    /// For reading a label: small print needs more pixels. This picture stays on the phone.
    static let readingSide = 3000

    /// Any picture ImageIO can read (HEIC, JPEG, PNG). Heavy: call it off the main actor, as `prepare` does.
    static func jpeg(from data: Data, maxSide: Int = uploadSide, quality: Double = 0.85) throws -> Data {
        try encode(try image(from: data, maxSide: maxSide), quality: quality)
    }
    static func prepare(_ data: Data, maxSide: Int = uploadSide) async throws -> Data {
        try await Task.detached(priority: .userInitiated) { try jpeg(from: data, maxSide: maxSide) }.value
    }

    /// Upright pixels, the longer side at most `maxSide`. A smaller picture is not enlarged.
    static func image(from data: Data, maxSide: Int) throws -> CGImage {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: maxSide, kCGImageSourceShouldCacheImmediately: true]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Failure.notAnImage }
        return image
    }
    /// Only the pixels go in: the metadata of the original is never copied.
    private static func encode(_ image: CGImage, quality: Double) throws -> Data {
        let out = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw Failure.notAnImage }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw Failure.notAnImage }
        return out as Data
    }
}

extension PhotosPickerItem {
    /// The chosen photo, ready to send. PhotosPicker works outside the app, so no permission is asked. nil: it could not be loaded.
    func preparedPhoto(maxSide: Int = PhotoProcessor.uploadSide) async throws -> Data? {
        guard let data = try await loadTransferable(type: Data.self) else { return nil }
        return try await PhotoProcessor.prepare(data, maxSide: maxSide)
    }
}

/// The system camera for one photo. Check `CameraAccessing` first: without a camera it shows an empty screen.
struct CameraCaptureView: UIViewControllerRepresentable {
    var maxSide = PhotoProcessor.uploadSide
    /// A ready JPEG; nil: the person pressed Cancel or the photo could not be read.
    var onPhoto: (Data?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIViewController {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else { return UIViewController() }
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIViewController, context: Context) { context.coordinator.parent = self }

    @MainActor final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var parent: CameraCaptureView
        init(_ parent: CameraCaptureView) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let image = info[.originalImage] as? UIImage
            let (maxSide, onPhoto) = (parent.maxSide, parent.onPhoto)
            Task { @MainActor in
                // jpegData keeps the orientation; PhotoProcessor then turns the pixels themselves.
                let data = await Task.detached(priority: .userInitiated) { image?.jpegData(compressionQuality: 0.95) }.value
                var ready: Data?
                if let data { ready = try? await PhotoProcessor.prepare(data, maxSide: maxSide) }
                onPhoto(ready)
            }
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.onPhoto(nil) }
    }
}
