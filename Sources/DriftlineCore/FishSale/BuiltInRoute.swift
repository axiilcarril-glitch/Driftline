import Foundation

extension FlargRoute {
    /// The owner's route from the spawn (camera on the red portal) to Captain Flarg, shipped to every
    /// user who hasn't recorded their own. Recorded by the owner (re-recorded 2026-12-02 evening, 54 steps, 16.9 s);
    /// when the owner records a new one, it is copied here and published with the next update.
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .w, down: true, atMs: 1814),
        RouteStep(key: .d, down: true, atMs: 6075),
        RouteStep(key: .w, down: false, atMs: 6094),
        RouteStep(key: .d, down: false, atMs: 7019),
        RouteStep(key: .w, down: true, atMs: 7593),
        RouteStep(key: .space, down: true, atMs: 7892),
        RouteStep(key: .space, down: false, atMs: 8093),
        RouteStep(key: .w, down: false, atMs: 8260),
        RouteStep(key: .space, down: true, atMs: 8831),
        RouteStep(key: .space, down: false, atMs: 9018),
        RouteStep(key: .space, down: true, atMs: 9462),
        RouteStep(key: .space, down: false, atMs: 9753),
        RouteStep(key: .space, down: true, atMs: 10152),
        RouteStep(key: .space, down: false, atMs: 10270),
        RouteStep(key: .w, down: true, atMs: 10354),
        RouteStep(key: .w, down: false, atMs: 10445),
        RouteStep(key: .space, down: true, atMs: 10864),
        RouteStep(key: .space, down: false, atMs: 10985),
        RouteStep(key: .w, down: true, atMs: 11000),
        RouteStep(key: .w, down: false, atMs: 11077),
        RouteStep(key: .space, down: true, atMs: 11539),
        RouteStep(key: .space, down: false, atMs: 11655),
        RouteStep(key: .w, down: true, atMs: 11677),
        RouteStep(key: .w, down: false, atMs: 11773),
        RouteStep(key: .space, down: true, atMs: 12470),
        RouteStep(key: .space, down: false, atMs: 12600),
        RouteStep(key: .w, down: true, atMs: 12638),
        RouteStep(key: .w, down: false, atMs: 12919),
        RouteStep(key: .space, down: true, atMs: 13071),
        RouteStep(key: .space, down: false, atMs: 13176),
        RouteStep(key: .w, down: true, atMs: 13203),
        RouteStep(key: .w, down: false, atMs: 13336),
        RouteStep(key: .space, down: true, atMs: 13719),
        RouteStep(key: .w, down: true, atMs: 13839),
        RouteStep(key: .space, down: false, atMs: 13848),
        RouteStep(key: .w, down: false, atMs: 13938),
        RouteStep(key: .space, down: true, atMs: 14353),
        RouteStep(key: .w, down: true, atMs: 14471),
        RouteStep(key: .space, down: false, atMs: 14551),
        RouteStep(key: .space, down: true, atMs: 14564),
        RouteStep(key: .space, down: false, atMs: 14620),
        RouteStep(key: .w, down: false, atMs: 14853),
        RouteStep(key: .space, down: true, atMs: 14864),
        RouteStep(key: .space, down: false, atMs: 15000),
        RouteStep(key: .w, down: true, atMs: 15023),
        RouteStep(key: .w, down: false, atMs: 15136),
        RouteStep(key: .space, down: true, atMs: 15520),
        RouteStep(key: .space, down: false, atMs: 15636),
        RouteStep(key: .w, down: true, atMs: 15648),
        RouteStep(key: .w, down: false, atMs: 15777),
        RouteStep(key: .space, down: true, atMs: 16107),
        RouteStep(key: .w, down: true, atMs: 16231),
        RouteStep(key: .space, down: false, atMs: 16248),
        RouteStep(key: .w, down: false, atMs: 16390)
    ], durationMs: 16858)
}

extension FishSaleConfig {
    /// The route sale trips follow: the user's own, else the built-in one, else none (search walk).
    public func effectiveRoute(builtIn: FlargRoute? = FlargRoute.builtIn) -> FlargRoute? { route ?? builtIn }
}
