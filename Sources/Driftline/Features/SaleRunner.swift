import CoreGraphics
import Foundation
import DriftlineCore

/// Inventory full: go to Captain Flarg and sell what the Fish Sale tab allows (owner's recording
/// 2026-12-01 12:10). Walking back to fishing is the merchants' search walk.
@MainActor
final class SaleRunner {
    private let merchants: MerchantRunner
    init(merchants: MerchantRunner) { self.merchants = merchants }
    /// Right side, below the leaderboard: nothing there reacts to the pointer.
    static let restPoint = CGPoint(x: 0.88, y: 0.62)

    /// Returns a summary, or nil if Flarg couldn't be reached.
    func sell(model: AppModel) async throws -> (summary: String, sold: Int)? {
        var trip = FishSaleTrip(config: model.config.fishSale)
        let t0 = Date()
        var lastSeen = ""
        while model.running, Date().timeIntervalSince(t0) < 600 {     // room for 10 tries (owner 2026-12-02)
            try Task.checkCancellation()
            try await UserActivity.yield(to: model)
            let boxes = try await merchants.readText(in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let obs = SaleScreenReader.read(boxes)
            // What was seen, each time it changes (owner 18:10: 27 s of silence, cause unknown).
            let seen = "\(obs)".components(separatedBy: "(").first ?? ""
            if seen != lastSeen {
                lastSeen = seen
                RunLog.log("sale sees: \(obs)  text: \(boxes.map(\.text).filter { $0.count > 2 }.prefix(14).joined(separator: " | "))")
            }
            let cmd = trip.next(obs, nowMs: Int(Date().timeIntervalSince(t0) * 1000))
            if case .wait = cmd {} else { RunLog.log("sale: \(cmd)") }
            switch cmd {
            case .reset:
                model.phase = "Going to Captain Flarg"
                try await merchants.respawn()
            case .click(let p):
                try await InputPoster.shared.click(atNormalized: p)
                // Leave the pointer away from the top-left chat: hovered, it unfolds over the shop's left
                // panel (selected fish, Sell button) and nothing can be checked (owner 18:54).
                try? InputPoster.shared.hover(atNormalized: Self.restPoint)
                try await Task.sleep(for: .milliseconds(700))
            case .walk(let ms, let turn, let turnMs):
                if let turn { try await InputPoster.shared.press(turn, holdMs: turnMs) }
                try await InputPoster.shared.press(.w, holdMs: ms)
            case .alignCamera:
                model.phase = "Turning the camera to the red portal"
                _ = try await RouteRecording.alignToPortal()
            case .followRoute:
                if let route = model.config.fishSale.effectiveRoute() {
                    model.phase = "Following the route to Captain Flarg"
                    _ = try await RouteRecording.play(route, reader: merchants)
                }
            case .press(let k):
                try await InputPoster.shared.press(k, holdMs: 80)
                try await Task.sleep(for: .milliseconds(1000))
            case .scroll(let at, let lines):
                try await InputPoster.shared.scroll(atNormalized: at, lines: lines)
                try? InputPoster.shared.hover(atNormalized: Self.restPoint)
                try await Task.sleep(for: .milliseconds(600))
            case .wait(let ms):
                try await Task.sleep(for: .milliseconds(ms))
            case .finished(let s):
                return (s, trip.sold.values.reduce(0, +))
            case .giveUp(let r):
                RunLog.log("sale: gave up — \(r)")
                return nil
            }
            model.phase = trip.sold.isEmpty ? model.phase : "Selling fish (\(trip.sold.values.reduce(0, +)) sold)"
        }
        return nil
    }
}
