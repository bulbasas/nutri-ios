// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import UIKit
import Vision
public enum RecognizedItem: Identifiable, Sendable { case text(Text), barcode(Barcode); public struct Text: Sendable {}
    public struct Barcode: @unchecked Sendable { public var payloadStringValue: String? { nil }; public var observation: VNBarcodeObservation { VNBarcodeObservation() } }
    public var id: UUID { UUID() } }
@MainActor public protocol DataScannerViewControllerDelegate: AnyObject {
    func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem)
    func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem])
    func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem])
    func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable)
}
@MainActor public class DataScannerViewController: UIViewController {
    public struct RecognizedDataType: Hashable, Sendable { public static func barcode(symbologies: [VNBarcodeSymbology] = []) -> Self { Self() } }
    public enum QualityLevel: Sendable { case balanced, fast, accurate }
    public enum ScanningUnavailable: Error, Sendable { case unsupported, cameraRestricted }
    public static var isSupported: Bool { false }
    public static var isAvailable: Bool { false }
    public init(recognizedDataTypes: Set<RecognizedDataType>, qualityLevel: QualityLevel = .balanced, recognizesMultipleItems: Bool = false, isHighFrameRateTrackingEnabled: Bool = true, isPinchToZoomEnabled: Bool = true, isGuidanceEnabled: Bool = true, isHighlightingEnabled: Bool = false) { super.init() }
    public weak var delegate: (any DataScannerViewControllerDelegate)?
    public var isScanning: Bool { false }
    public func startScanning() throws {}
    public func stopScanning() {}
}
