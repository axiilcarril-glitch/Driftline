import Foundation

extension FlargRoute {
    /// The owner's route from the spawn (camera on the red portal) to Captain Flarg, shipped to every
    /// user who hasn't recorded their own. Recorded by the owner (re-recorded 2026-12-02, 24 steps, 13.5 s);
    /// when the owner records a new one, it is copied here and published with the next update.
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .w, down: true, atMs: 2053),
        RouteStep(key: .d, down: true, atMs: 6057),
        RouteStep(key: .w, down: false, atMs: 6100),
        RouteStep(key: .d, down: false, atMs: 7221),
        RouteStep(key: .w, down: true, atMs: 7425),
        RouteStep(key: .w, down: false, atMs: 8346),
        RouteStep(key: .a, down: true, atMs: 8600),
        RouteStep(key: .a, down: false, atMs: 8811),
        RouteStep(key: .w, down: true, atMs: 9484),
        RouteStep(key: .space, down: true, atMs: 9517),
        RouteStep(key: .space, down: false, atMs: 9768),
        RouteStep(key: .w, down: false, atMs: 10068),
        RouteStep(key: .space, down: true, atMs: 10854),
        RouteStep(key: .d, down: true, atMs: 10993),
        RouteStep(key: .w, down: true, atMs: 11052),
        RouteStep(key: .space, down: false, atMs: 11384),
        RouteStep(key: .w, down: false, atMs: 11435),
        RouteStep(key: .d, down: false, atMs: 11474),
        RouteStep(key: .space, down: true, atMs: 12434),
        RouteStep(key: .w, down: true, atMs: 12590),
        RouteStep(key: .d, down: true, atMs: 12596),
        RouteStep(key: .space, down: false, atMs: 12885),
        RouteStep(key: .d, down: false, atMs: 13019),
        RouteStep(key: .w, down: false, atMs: 13234),
    ], durationMs: 13478)
}

extension FishSaleConfig {
    /// The route sale trips follow: the user's own, else the built-in one, else none (search walk).
    public func effectiveRoute(builtIn: FlargRoute? = FlargRoute.builtIn) -> FlargRoute? { route ?? builtIn }
}
