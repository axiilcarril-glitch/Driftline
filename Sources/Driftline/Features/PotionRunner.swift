import CoreGraphics
import Foundation
import DriftlineCore

/// Pops the chosen potions from the inventory (owner, 2026-12-01): search each name, click its tile,
/// quantity 1, Use, until the chosen number or until it no longer shows. Then closes the inventory.
@MainActor
final class PotionRunner {
    private let merchants: MerchantRunner
    init(merchants: MerchantRunner) { self.merchants = merchants }

    /// `plan`: what to use; the chosen potions when nil.
    func pop(model: AppModel, plan: [(String, Int)]? = nil) async throws -> String {
        var popper = PotionPopper(plan: plan ?? model.config.potions.plan, known: model.config.potions.descriptions)
        defer { if popper.learned != model.config.potions.descriptions { model.config.potions.descriptions = popper.learned } }
        let t0 = Date()
        while model.running || model.potionTest, Date().timeIntervalSince(t0) < 180 {
            try Task.checkCancellation()
            try await UserActivity.yield(to: model)
            let (image, _) = try await ScreenGrabber.grabRobloxWindowWithFrame()
            let screen = try await Task.detached(priority: .userInitiated) { try PotionInventoryReader.read(image) }.value
            let cmd = popper.next(screen.isOpen ? .inventory(screen) : .closed)
            if case .wait = cmd {} else {
                RunLog.log("potions: \(cmd)  tiles: \(screen.tiles.map { "\($0.name) x\($0.count)" })  selected: \(screen.description.prefix(50))")
            }
            switch cmd {
            case .openInventory:
                try await InputPoster.shared.click(atNormalized: MerchantRunner.inventoryIcon)
                try await Task.sleep(for: .milliseconds(800))
            case .click(let p):
                try await InputPoster.shared.click(atNormalized: p)
                try await Task.sleep(for: .milliseconds(600))
            case .search(let p, let word):
                try await InputPoster.shared.click(atNormalized: p)
                try await Task.sleep(for: .milliseconds(250))
                for _ in 0..<25 { try await InputPoster.shared.press(.delete, holdMs: 25) }
                try await InputPoster.shared.typeText(word)
                try await Task.sleep(for: .milliseconds(900))
            case .setQuantity(let field):
                try await InputPoster.shared.click(atNormalized: field)
                for _ in 0..<6 { try await InputPoster.shared.press(.delete, holdMs: 30) }
                try await InputPoster.shared.typeText("1")
                try await Task.sleep(for: .milliseconds(400))
            case .use(let use):
                try await InputPoster.shared.click(atNormalized: use)
                try await Task.sleep(for: .milliseconds(1200))
            case .wait(let ms):
                try await Task.sleep(for: .milliseconds(ms))
            case .close:
                try await merchants.closeInventory()
            case .finished(let summary):
                return summary
            }
        }
        try? await merchants.closeInventory()
        return "Potions took too long"
    }
}
