import Foundation

extension FlargRoute {
    /// The owner's route from the spawn (camera set with Collection) to Captain Flarg, shipped to every
    /// user who hasn't recorded their own. Recorded by the owner (re-recorded 2026-12-03 18:17 after Collection, 20 steps, 9.9 s);
    /// when the owner records a new one, it is copied here and published with the next update.
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .a, down: true, atMs: 1335),
        RouteStep(key: .w, down: true, atMs: 4052),
        RouteStep(key: .a, down: false, atMs: 4102),
        RouteStep(key: .space, down: true, atMs: 5686),
        RouteStep(key: .space, down: false, atMs: 5956),
        RouteStep(key: .space, down: true, atMs: 6403),
        RouteStep(key: .space, down: false, atMs: 6554),
        RouteStep(key: .a, down: true, atMs: 6842),
        RouteStep(key: .w, down: false, atMs: 6842),
        RouteStep(key: .a, down: false, atMs: 7221),
        RouteStep(key: .a, down: true, atMs: 7555),
        RouteStep(key: .a, down: false, atMs: 7656),
        RouteStep(key: .space, down: true, atMs: 8235),
        RouteStep(key: .space, down: false, atMs: 8392),
        RouteStep(key: .w, down: true, atMs: 8804),
        RouteStep(key: .space, down: true, atMs: 8835),
        RouteStep(key: .space, down: false, atMs: 9192),
        RouteStep(key: .a, down: true, atMs: 9392),
        RouteStep(key: .w, down: false, atMs: 9619),
        RouteStep(key: .a, down: false, atMs: 9668),
    ], durationMs: 9916)
}

extension FishSaleConfig {
    /// The route sale trips follow: the user's own, else the built-in one, else none (search walk).
    public func effectiveRoute(builtIn: FlargRoute? = FlargRoute.builtIn) -> FlargRoute? { route ?? builtIn }
}
