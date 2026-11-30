import CoreGraphics
import Foundation
import DriftlineCore

@MainActor
func screenChecks(_ t: CheckRunner) {
    t.run("screens") {
        func screen(_ name: String) throws -> FishingScreen {
            let cg = Fixtures.cgImage(name)
            return FishingScreenClassifier.classify(texts: try TextReader.read(cg), reel: ReelBarDetector.read(RGBAImage(cgImage: cg)))
        }
        let fb = try screen("fish-button")
        if case .castPrompt(let p) = fb {
            t.check("fish-button: cast prompt with Fish button point", p.x > 0.3 && p.x < 0.6 && p.y > 0.6 && p.y < 0.8, "\(p)")
        } else { t.check("fish-button: cast prompt", false, "\(fb)") }
        let expected: [(String, FishingScreen)] = [("waiting-1", .waiting), ("waiting-2", .waiting), ("ready", .bite),
            ("reel-mid", .reeling), ("result", .result(item: "Old Boot")), ("walking", .unknown)]
        for (name, want) in expected {
            let got = try screen(name)
            t.check("\(name): \(want)", got == want, "\(got)")
        }
        let pure = FishingScreenClassifier.classify(texts: [TextBox(text: "Exit", rect: .zero), TextBox(text: "Fishing", rect: .zero)], reel: nil)
        t.check("pure: Fishing + Exit is waiting", pure == .waiting)
    }
}
