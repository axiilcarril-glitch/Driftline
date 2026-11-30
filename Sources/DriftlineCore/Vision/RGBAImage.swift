import CoreGraphics

/// Tightly packed 8-bit RGBA pixels, row 0 at the top.
public struct RGBAImage: Sendable {
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width; self.height = height; self.pixels = pixels
    }

    /// From a video frame (BGRA, rows possibly padded).
    public init(bgra: [UInt8], width: Int, height: Int, bytesPerRow: Int) {
        var out = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let src = y * bytesPerRow, dst = y * width * 4
            for x in 0..<width {
                let i = src + x * 4, o = dst + x * 4
                out[o] = bgra[i + 2]; out[o + 1] = bgra[i + 1]; out[o + 2] = bgra[i]
            }
        }
        self.init(width: width, height: height, pixels: out)
    }

    public init(cgImage: CGImage) {
        self.init(drawing: cgImage, width: cgImage.width, height: cgImage.height)
    }

    private init(drawing img: CGImage, width: Int, height: Int) {
        var buf = [UInt8](repeating: 0, count: width * height * 4)
        buf.withUnsafeMutableBytes { raw in
            let ctx = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .medium
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        self.width = width; self.height = height; self.pixels = buf
    }

    /// A resampled copy (used to check detectors are resolution independent).
    public func scaled(by factor: Double) -> RGBAImage {
        let w = max(1, Int(Double(width) * factor)), h = max(1, Int(Double(height) * factor))
        return RGBAImage(drawing: cgImage(), width: w, height: h)
    }

    public func cgImage() -> CGImage {
        let data = CGDataProvider(data: Data(pixels) as CFData)!
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }

    @inline(__always)
    public subscript(x: Int, y: Int) -> (r: Int, g: Int, b: Int) {
        let i = (y * width + x) * 4
        return (Int(pixels[i]), Int(pixels[i + 1]), Int(pixels[i + 2]))
    }
}

import Foundation
