// A stub for checking types without a Mac: only what Nutri/Platform uses, written by hand from the declarations in Apple's documentation
// (scripts/typecheck/apple.mjs prints them). It proves names, labels and types, nothing about behavior. Not part of any target.
@_exported import ImageIO
public struct VNBarcodeSymbology: Hashable, Sendable { let r: String; public static let ean13 = Self(r: "a"), ean8 = Self(r: "b"), upce = Self(r: "c") }
open class VNRequest: NSObject {}
open class VNObservation: NSObject {}
open class VNDetectedObjectObservation: VNObservation { public var boundingBox: CGRect { .zero } }
open class VNRectangleObservation: VNDetectedObjectObservation {}
open class VNBarcodeObservation: VNRectangleObservation { public var symbology: VNBarcodeSymbology { .ean13 } }
open class VNRecognizedText: NSObject { public var string: String { "" }; public var confidence: Float { 0 } }
open class VNRecognizedTextObservation: VNRectangleObservation { public func topCandidates(_ n: Int) -> [VNRecognizedText] { [] } }
public enum VNRequestTextRecognitionLevel: Int { case accurate, fast }
open class VNRecognizeTextRequest: VNRequest {
    public var recognitionLevel = VNRequestTextRecognitionLevel.accurate
    public var usesLanguageCorrection = false, automaticallyDetectsLanguage = false
    public var customWords: [String] = [], recognitionLanguages: [String] = []
    public func supportedRecognitionLanguages() throws -> [String] { [] }
    public var results: [VNRecognizedTextObservation]? { nil }
}
public struct VNImageOption: Hashable, Sendable {}
open class VNImageRequestHandler: NSObject { public init(cgImage: CGImage, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any] = [:]) {}; public func perform(_ r: [VNRequest]) throws {} }
