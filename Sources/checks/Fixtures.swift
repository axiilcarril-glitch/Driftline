import CoreGraphics
import Foundation
import ImageIO
import DriftlineCore

enum Fixtures {
    static let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Fixtures/fishing")

    static func cgImage(_ name: String, folder: String = "fishing") -> CGImage {
        let url = dir.deletingLastPathComponent().appendingPathComponent(folder).appendingPathComponent(name + ".png")
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fatalError("missing fixture \(url.path)") }
        return img
    }

    static func load(_ name: String) -> RGBAImage { RGBAImage(cgImage: cgImage(name)) }
}
