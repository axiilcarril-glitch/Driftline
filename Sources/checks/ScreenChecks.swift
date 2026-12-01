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

@MainActor
func reviewFix2Checks(_ t: CheckRunner) {
    t.run("final review fixes") {
        // I3: a bar-like shape alone (no reel text, no progress bar) is not the minigame.
        let fake = ReelReading(barY: 0.5, barLeft: 0.3, barRight: 0.7, zoneStart: 0.4, zoneEnd: 0.45, marker: 0.35, progress: nil)
        let s1 = FishingScreenClassifier.classify(texts: [TextBox(text: "Auto roll : ON", rect: .zero)], reel: fake)
        t.check("bar-like scenery without reel text or progress bar is unknown", s1 == .unknown, "\(s1)")
        var real = fake; real.progress = 0.2
        // Changed 2026-12-01 13:31: a bar with a progress bar was found in a tiled sandy wall, so the
        // minigame now also needs its "Click / Touch Screen to Reel" text.
        let s2 = FishingScreenClassifier.classify(texts: [], reel: real)
        t.check("bar with its progress bar but no reel text is not the minigame", s2 == .unknown, "\(s2)")
        let s2b = FishingScreenClassifier.classify(texts: [TextBox(text: "Click / Touch Screen to Reel", rect: .zero)], reel: real)
        t.check("bar with its reel text is the minigame", s2b == .reeling, "\(s2b)")
        // I3: a lone "Ready" from the HUD at the bottom of the window is not a bite.
        let hud = TextBox(text: "Ready", rect: CGRect(x: 0.47, y: 0.93, width: 0.05, height: 0.015))
        let s3 = FishingScreenClassifier.classify(texts: [hud, TextBox(text: "Fishing", rect: .zero), TextBox(text: "Exit", rect: .zero)], reel: nil)
        t.check("HUD 'Ready' at the bottom is not a bite", s3 == .waiting, "\(s3)")

        // I4: an update whose app is a symbolic link is refused.
        let dir = tempDir()
        let realApp = dir.appendingPathComponent("Real.app"); try FileManager.default.createDirectory(at: realApp, withIntermediateDirectories: true)
        let link = dir.appendingPathComponent("Driftline.app"); try FileManager.default.createSymbolicLink(at: link, withDestinationURL: URL(fileURLWithPath: "/System/Applications/Calculator.app"))
        t.check("real folder inside the download is accepted", SignatureCheck.isRealBundle(realApp, within: dir))
        t.check("symbolic link is refused", !SignatureCheck.isRealBundle(link, within: dir))
    }
}

@MainActor
func misreadTitleChecks(_ t: CheckRunner) {
    t.run("misread Fishing title") {
        let texts = ["Ado'a", "TAKEOVER", "Fismng", "ation • Sol's World - Moin Island", "Fish", "Auto roll : ON"]
            .map { TextBox(text: $0, rect: CGRect(x: 0.4, y: 0.75, width: 0.05, height: 0.02)) }
        let s = FishingScreenClassifier.classify(texts: texts, reel: nil)
        t.check("'Fismng' + Island + Fish button is the cast prompt", { if case .castPrompt = s { true } else { false } }(), "\(s)")
    }
}
