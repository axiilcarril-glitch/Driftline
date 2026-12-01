import Foundation

extension FlargRoute {
    /// The owner's route from the spawn (camera on the red portal) to Captain Flarg, shipped to every
    /// user who hasn't recorded their own. Recorded by the owner (2026-12-01, 20 steps, 13.2 s);
    /// when the owner records a new one, it is copied here and published with the next update.
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .w, down: true, atMs: 1607),
        RouteStep(key: .w, down: false, atMs: 5343),
        RouteStep(key: .d, down: true, atMs: 6044),
        RouteStep(key: .d, down: false, atMs: 7537),
        RouteStep(key: .w, down: true, atMs: 8376),
        RouteStep(key: .space, down: true, atMs: 8758),
        RouteStep(key: .d, down: true, atMs: 10043),
        RouteStep(key: .d, down: false, atMs: 10378),
        RouteStep(key: .w, down: false, atMs: 10894),
        RouteStep(key: .d, down: true, atMs: 11226),
        RouteStep(key: .d, down: false, atMs: 11378),
        RouteStep(key: .a, down: true, atMs: 11821),
        RouteStep(key: .s, down: true, atMs: 12143),
        RouteStep(key: .a, down: false, atMs: 12235),
        RouteStep(key: .d, down: true, atMs: 12292),
        RouteStep(key: .s, down: false, atMs: 12335),
        RouteStep(key: .w, down: true, atMs: 12475),
        RouteStep(key: .d, down: false, atMs: 12576),
        RouteStep(key: .w, down: false, atMs: 12804),
        RouteStep(key: .space, down: false, atMs: 13074),
    ], durationMs: 13227)
}

extension FishSaleConfig {
    /// The route sale trips follow: the user's own, else the built-in one, else none (search walk).
    public func effectiveRoute(builtIn: FlargRoute? = FlargRoute.builtIn) -> FlargRoute? { route ?? builtIn }
}
