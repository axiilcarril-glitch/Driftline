import CoreGraphics
import Foundation
import DriftlineCore

/// Owner 2026-12-02 22:55: the walk back to the fishing spot (turns and jumps) is replaced by one
/// recorded route, the same for everyone.
@MainActor
func spotRouteChecks(_ t: CheckRunner) {
    t.run("route to the fishing spot") {
        // The route: saved with the settings, the owner's own first, else the built-in one.
        let r = FlargRoute(steps: [RouteStep(key: .w, down: true, atMs: 0), RouteStep(key: .w, down: false, atMs: 3000)], durationMs: 3000)
        var m = MerchantConfig()
        t.check("no route by default", m.spotRoute == nil)
        m.spotRoute = r
        let back = try JSONDecoder().decode(MerchantConfig.self, from: try JSONEncoder().encode(m))
        t.check("route saved with the settings", back.spotRoute == r)
        let old = try JSONDecoder().decode(MerchantConfig.self, from: Data(#"{"returnResets": 7}"#.utf8))
        t.check("older settings still load", old.spotRoute == nil && old.returnResets == 7)
        let shipped = FlargRoute(steps: [RouteStep(key: .d, down: true, atMs: 0), RouteStep(key: .d, down: false, atMs: 500)], durationMs: 500)
        t.check("own route first", back.effectiveSpotRoute(builtIn: shipped) == r)
        t.check("else the built-in one", MerchantConfig().effectiveSpotRoute(builtIn: shipped) == shipped)
        t.check("none at all: the old search walk", MerchantConfig().effectiveSpotRoute(builtIn: nil) == nil)

        // Missed at the end: short steps around, movement only (the Fishing panel doesn't depend on the camera).
        t.check("side steps after a miss", !SpotSearch.sideSteps.isEmpty && SpotSearch.sideSteps.allSatisfy { [.w, .a, .s, .d].contains($0.key) && $0.ms <= 600 })
    }
}

/// Owner 2026-12-02 23:05: the owner's route to the fishing spot ships with the app; everyone follows it.
@MainActor
func shippedSpotRouteChecks(_ t: CheckRunner) {
    t.run("the owner's fishing-spot route ships with the app") {
        guard let r = SpotRoute.builtIn else { t.check("a built-in route exists", false); return }
        t.check("movement keys only", r.steps.allSatisfy { RouteRecorder.allowed.contains($0.key) })
        let held = r.steps.reduce(into: [GameKey: Int]()) { $0[$1.key, default: 0] += $1.down ? 1 : -1 }
        t.check("every key pressed is released", held.values.allSatisfy { $0 == 0 })
        t.check("in time order, within its length", zip(r.steps, r.steps.dropFirst()).allSatisfy { $0.atMs <= $1.atMs }
                && (r.steps.last?.atMs ?? 0) <= r.durationMs)
        t.check("a new user (no own route) follows it", MerchantConfig().effectiveSpotRoute() == r)
    }
}
