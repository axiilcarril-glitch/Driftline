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

@MainActor
func liveTextChecks(_ t: CheckRunner) {
    t.run("live OCR quirks") {
        func boxes(_ s: [String]) -> [TextBox] { s.map { TextBox(text: $0, rect: .zero) } }
        let reody = FishingScreenClassifier.classify(texts: boxes(["Reody!", "They're taking their time today.", "Еxi"]), reel: nil)
        t.check("'Reody!' (game font) is the bite", reody == .bite, "\(reody)")
        let reel = FishingScreenClassifier.classify(texts: boxes(["3.7", "Click / Touch Screen to Reel", "Auto roll : ON"]), reel: nil)
        t.check("reel text alone means the minigame is on", reel == .reeling, "\(reel)")
        let notReel = FishingScreenClassifier.classify(texts: boxes(["Fishing", "Locotion • Sol's World - Moin Island", "Fish"]), reel: nil)
        if case .castPrompt = notReel { t.check("cast prompt still recognised with OCR typos", true) } else { t.check("cast prompt still recognised with OCR typos", false, "\(notReel)") }
    }
}

@MainActor
func hudReadyChecks(_ t: CheckRunner) {
    t.run("HUD text is not a bite") {
        let s = FishingScreenClassifier.classify(texts: ["Fishing", "No rush... fishing's oll obout woiting.", "Exit", "x6 Luck Ready", "Roll"].map { TextBox(text: $0, rect: .zero) }, reel: nil)
        t.check("'x6 Luck Ready' under Roll doesn't count as a bite", s == .waiting, "\(s)")
    }
}
