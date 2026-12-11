#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// A line of text on a photo, as the phone's text recognition gives it.
public struct OCRLine: Hashable, Sendable {
    public var text: String
    /// In parts of the picture (0...1), counted from its top left corner.
    public var box: CGRect
    /// 0...1
    public var confidence: Float

    public init(text: String, box: CGRect, confidence: Float = 1) { self.text = text; self.box = box; self.confidence = confidence }

    public static func == (a: OCRLine, b: OCRLine) -> Bool { a.text == b.text && a.box == b.box && a.confidence == b.confidence }
    public func hash(into hasher: inout Hasher) { hasher.combine(text); hasher.combine(confidence) }
}

/// Reads the text of a photo on the phone (Vision in the app). What the lines mean is decided by `LabelParser`.
public protocol TextRecognizer: Sendable {
    /// The lines of a photo, unordered. An empty list: there is no readable text.
    func recognizeText(in image: Data) async throws -> [OCRLine]
}
