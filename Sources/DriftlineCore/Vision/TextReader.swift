import CoreGraphics
import Vision

public struct TextBox: Equatable, Sendable {
    public var text: String
    /// Normalized to the image, origin at the top-left.
    public var rect: CGRect
    public init(text: String, rect: CGRect) { self.text = text; self.rect = rect }
    public var center: CGPoint { CGPoint(x: rect.midX, y: rect.midY) }
}

/// On-device text recognition (Apple Vision). Runs synchronously; call it off the main actor.
public enum TextReader {
    public static func read(_ image: CGImage) throws -> [TextBox] {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([req])
        return (req.results ?? []).compactMap { obs in
            guard let top = obs.topCandidates(1).first else { return nil }
            let b = obs.boundingBox // normalized, origin bottom-left
            return TextBox(text: top.string, rect: CGRect(x: b.minX, y: 1 - b.maxY, width: b.width, height: b.height))
        }
    }
}
