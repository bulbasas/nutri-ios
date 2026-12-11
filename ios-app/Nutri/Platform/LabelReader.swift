import CoreGraphics
import Foundation
import NutriKit
import Vision

/// Reads a nutrition label on the phone: the photo is not sent anywhere. What the lines mean is decided by `LabelParser` of NutriKit.
///
/// Vision reads Russian and English but, as far as Apple's feature lists say, not Lithuanian: such a label is read as Latin text and may
/// lose its marks ("angliavandeniai", "riebalu"), so whoever parses the lines must compare words without diacritics.
struct LabelReader: TextRecognizer {
    /// Wanted languages, best first. Those this iOS cannot read are left out, so a future Lithuanian joins by itself.
    static let languages = ["lt-LT", "ru-RU", "en-US", "pl-PL", "lv-LV", "et-EE", "de-DE"]
    /// Off: the correction "repairs" numbers and words of languages it does not know. If labels are read badly on a real phone, try `true`:
    /// `words` work only with it.
    var correctsLanguage = false
    static let words = ["Maistingumas", "Energinė vertė", "Riebalai", "Riebalų", "sočiųjų riebalų rūgščių", "Angliavandeniai", "Angliavandenių", "cukrų",
                        "Baltymai", "Baltymų", "Druska", "Druskos", "Skaidulinės medžiagos", "kcal", "kJ",
                        "Энергетическая ценность", "Жиры", "насыщенные", "Углеводы", "сахара", "Белки", "Соль", "Клетчатка", "ккал", "кДж"]

    func recognizeText(in image: Data) async throws -> [OCRLine] {
        // Vision works for a second or two and blocks its thread: not on the threads of Swift concurrency.
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async { continuation.resume(with: Result { try read(image) }) }
        }
    }

    private func read(_ photo: Data) throws -> [OCRLine] {
        let image = try PhotoProcessor.image(from: photo, maxSide: PhotoProcessor.readingSide)
        var lines = try recognize(image)
        // On iOS 27 the accurate mode loses whole lines of some pictures (developer forums 845452 and 851862), and finds them when the same
        // picture is a little narrower. The second look only adds lines in places where the first one saw nothing.
        if #available(iOS 27.0, *), let narrow = Self.narrowed(image) { lines = Self.merged(lines, with: try recognize(narrow)) }
        return lines
    }

    private func recognize(_ image: CGImage) throws -> [OCRLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = correctsLanguage
        request.customWords = Self.words
        let supported = try request.supportedRecognitionLanguages()
        request.recognitionLanguages = Self.languages.filter(supported.contains)
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: image, orientation: .up, options: [:]).perform([request])
        return (request.results ?? []).compactMap { found in
            guard let best = found.topCandidates(1).first, !best.string.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            // Vision counts from the bottom.
            let b = found.boundingBox
            return OCRLine(text: best.string, box: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height), confidence: best.confidence)
        }
    }

    /// Four fifths of the width, the same height. The boxes are in parts of the picture, so they stay comparable.
    private static func narrowed(_ image: CGImage) -> CGImage? {
        let width = image.width * 4 / 5
        guard width > 0, let canvas = CGContext(data: nil, width: width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        canvas.interpolationQuality = .high
        canvas.draw(image, in: CGRect(x: 0, y: 0, width: width, height: image.height))
        return canvas.makeImage()
    }

    /// `first` whole, plus the lines of `second` that cover nothing in it.
    static func merged(_ first: [OCRLine], with second: [OCRLine]) -> [OCRLine] {
        first + second.filter { new in
            !first.contains { old in
                let common = old.box.intersection(new.box)
                guard !common.isNull else { return false }
                return common.width * common.height > 0.3 * min(old.box.width * old.box.height, new.box.width * new.box.height)
            }
        }
    }
}

/// For previews and tests.
struct TextReaderStandIn: TextRecognizer {
    var answer: [OCRLine] = []
    func recognizeText(in image: Data) async throws -> [OCRLine] { answer }
}
