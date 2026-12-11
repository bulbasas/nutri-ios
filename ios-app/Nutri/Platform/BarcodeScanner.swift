import SwiftUI
import Vision
import VisionKit

/// Can the live scanner be shown? When it cannot, the screen offers to type the digits.
enum BarcodeScannerState: Sendable, Hashable {
    case ready
    /// The question about the camera was not answered yet: call `CameraAccessing.request()`.
    case needsCamera
    /// No Neural Engine (older than A12) or a simulator.
    case unsupported
    case noCamera(CameraAccess)

    @MainActor static func current(_ camera: CameraAccess) -> BarcodeScannerState {
        guard DataScannerViewController.isSupported else { return .unsupported }
        switch camera {
        case .notAsked: return .needsCamera
        case .allowed: return DataScannerViewController.isAvailable ? .ready : .noCamera(.restricted)
        case .denied, .restricted, .noCamera: return .noCamera(camera)
        }
    }
}

/// The camera picture that reads barcodes; everything on top of it (the frame, the buttons) is SwiftUI of the screen.
/// Reads EAN-13, EAN-8 and UPC-E; UPC-A comes as EAN-13 with a zero in front.
struct BarcodeScannerView: UIViewControllerRepresentable {
    /// false while a product sheet covers the camera: nothing is read behind it.
    var isScanning = true
    /// 8 or 13 digits with a valid check digit. A code that stays in the picture is reported once; after `isScanning` was false, again.
    var onCode: (String) -> Void
    /// The camera was taken away (a call, Screen Time, another app).
    var onFailure: (any Error) -> Void = { _ in }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce])], qualityLevel: .balanced,
                                                recognizesMultipleItems: false, isHighFrameRateTrackingEnabled: false,
                                                isPinchToZoomEnabled: true, isGuidanceEnabled: false, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }
    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.parent = self
        if isScanning, !scanner.isScanning {
            context.coordinator.reported = nil
            do { try scanner.startScanning() } catch {
                // Not from inside the update of the view.
                let onFailure = onFailure
                Task { @MainActor in onFailure(error) }
            }
        } else if !isScanning, scanner.isScanning {
            scanner.stopScanning()
        }
    }
    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) { scanner.stopScanning() }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: BarcodeScannerView
        var reported: String?
        init(_ parent: BarcodeScannerView) { self.parent = parent }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) { report(addedItems) }
        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) { report(updatedItems) }
        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            reported = nil
            report([item])
        }
        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            parent.onFailure(error)
        }

        private func report(_ items: [RecognizedItem]) {
            guard parent.isScanning else { return }
            for case .barcode(let item) in items {
                guard let raw = item.payloadStringValue,
                      let code = item.observation.symbology == .upce ? RetailCode.expandUPCE(raw) : RetailCode.checked(raw), code != reported else { continue }
                reported = code
                parent.onCode(code)
                return
            }
        }
    }
}
