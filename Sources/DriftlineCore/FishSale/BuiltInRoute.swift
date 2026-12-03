import Foundation

extension FlargRoute {
    /// The owner's route from the spawn (camera set with Collection) to Captain Flarg, shipped to every
    /// user who hasn't recorded their own. Recorded by the owner (re-recorded 2026-12-03 18:25 after Collection, 20 steps, 15.6 s);
    /// when the owner records a new one, it is copied here and published with the next update.
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .w, down: true, atMs: 5837),
        RouteStep(key: .a, down: true, atMs: 8336),
        RouteStep(key: .w, down: false, atMs: 8411),
        RouteStep(key: .w, down: true, atMs: 10627),
        RouteStep(key: .a, down: false, atMs: 10697),
        RouteStep(key: .a, down: true, atMs: 11364),
        RouteStep(key: .a, down: false, atMs: 11964),
        RouteStep(key: .space, down: true, atMs: 12220),
        RouteStep(key: .space, down: false, atMs: 12390),
        RouteStep(key: .w, down: false, atMs: 12553),
        RouteStep(key: .space, down: true, atMs: 13261),
        RouteStep(key: .w, down: true, atMs: 13458),
        RouteStep(key: .space, down: false, atMs: 13543),
        RouteStep(key: .w, down: false, atMs: 13774),
        RouteStep(key: .space, down: true, atMs: 14278),
        RouteStep(key: .w, down: true, atMs: 14353),
        RouteStep(key: .a, down: true, atMs: 14826),
        RouteStep(key: .space, down: false, atMs: 14873),
        RouteStep(key: .w, down: false, atMs: 15036),
        RouteStep(key: .a, down: false, atMs: 15354),
    ], durationMs: 15616)
}

extension FishSaleConfig {
    /// The route sale trips follow: the user's own, else the built-in one, else none (search walk).
    public func effectiveRoute(builtIn: FlargRoute? = FlargRoute.builtIn) -> FlargRoute? { route ?? builtIn }
}
