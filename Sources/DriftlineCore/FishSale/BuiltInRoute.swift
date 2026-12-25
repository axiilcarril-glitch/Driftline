import Foundation

extension FlargRoute {
    /// The owner's route from the spawn (camera set with Collection) to Captain Flarg, shipped to every
    /// user who hasn't recorded their own. Recorded by the owner (copied 2026-12-25, 24 steps, 14.6 s);
    /// when the owner records a new one, it is copied here and published with the next update.
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .a, down: true, atMs: 594),
        RouteStep(key: .w, down: true, atMs: 3380),
        RouteStep(key: .a, down: false, atMs: 3444),
        RouteStep(key: .space, down: true, atMs: 7276),
        RouteStep(key: .space, down: false, atMs: 7494),
        RouteStep(key: .w, down: false, atMs: 7697),
        RouteStep(key: .s, down: true, atMs: 8646),
        RouteStep(key: .s, down: false, atMs: 9167),
        RouteStep(key: .w, down: true, atMs: 9395),
        RouteStep(key: .space, down: true, atMs: 9555),
        RouteStep(key: .space, down: false, atMs: 9794),
        RouteStep(key: .w, down: false, atMs: 10015),
        RouteStep(key: .space, down: true, atMs: 10666),
        RouteStep(key: .w, down: true, atMs: 10809),
        RouteStep(key: .space, down: false, atMs: 11171),
        RouteStep(key: .w, down: false, atMs: 11214),
        RouteStep(key: .a, down: true, atMs: 11884),
        RouteStep(key: .a, down: false, atMs: 12317),
        RouteStep(key: .w, down: true, atMs: 12778),
        RouteStep(key: .space, down: true, atMs: 12778),
        RouteStep(key: .space, down: false, atMs: 13233),
        RouteStep(key: .space, down: true, atMs: 13262),
        RouteStep(key: .space, down: false, atMs: 13298),
        RouteStep(key: .w, down: false, atMs: 13318),
    ], durationMs: 14629)
}

extension FishSaleConfig {
    /// The route sale trips follow: the user's own, else the built-in one, else none (search walk).
    public func effectiveRoute(builtIn: FlargRoute? = FlargRoute.builtIn) -> FlargRoute? { route ?? builtIn }
}
