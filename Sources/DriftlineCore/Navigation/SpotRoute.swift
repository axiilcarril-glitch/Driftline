/// The route from the spawn to the fishing spot, the same for everyone (owner 2026-12-02 22:55):
/// recorded once by the owner after the camera is turned to the "MOST ROLLED" board, then shipped here.
/// Before each release, copy the owner's `merchants.spotRoute` from config.json into `builtIn`.
public enum SpotRoute {
    /// Recorded by the owner 2026-12-02 23:02 (30 steps, 13.1 s).
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .w, down: true, atMs: 1932),
        RouteStep(key: .a, down: true, atMs: 5616),
        RouteStep(key: .w, down: false, atMs: 5712),
        RouteStep(key: .w, down: true, atMs: 6649),
        RouteStep(key: .a, down: false, atMs: 6687),
        RouteStep(key: .space, down: true, atMs: 7765),
        RouteStep(key: .space, down: false, atMs: 8044),
        RouteStep(key: .space, down: true, atMs: 8299),
        RouteStep(key: .space, down: false, atMs: 8576),
        RouteStep(key: .space, down: true, atMs: 8877),
        RouteStep(key: .space, down: false, atMs: 9149),
        RouteStep(key: .space, down: true, atMs: 9440),
        RouteStep(key: .space, down: false, atMs: 9602),
        RouteStep(key: .d, down: true, atMs: 9765),
        RouteStep(key: .space, down: true, atMs: 9988),
        RouteStep(key: .space, down: false, atMs: 10186),
        RouteStep(key: .space, down: true, atMs: 10529),
        RouteStep(key: .space, down: false, atMs: 10780),
        RouteStep(key: .space, down: true, atMs: 11145),
        RouteStep(key: .space, down: false, atMs: 11382),
        RouteStep(key: .d, down: false, atMs: 11504),
        RouteStep(key: .space, down: true, atMs: 11765),
        RouteStep(key: .d, down: true, atMs: 11955),
        RouteStep(key: .space, down: false, atMs: 11965),
        RouteStep(key: .space, down: true, atMs: 12354),
        RouteStep(key: .space, down: false, atMs: 12488),
        RouteStep(key: .d, down: false, atMs: 12545),
        RouteStep(key: .w, down: false, atMs: 12704),
        RouteStep(key: .w, down: true, atMs: 13056),
        RouteStep(key: .w, down: false, atMs: 13088)
    ], durationMs: 13088)
}

/// After the route, if the Fishing panel isn't there: a few short steps around its end, looking
/// after each (forward first: a slower walker stops a little short).
public enum SpotSearch {
    public static let sideSteps: [(key: GameKey, ms: Int)] = [(.w, 500), (.w, 500), (.a, 300), (.d, 600), (.a, 300), (.s, 600), (.a, 300), (.d, 600)]
}

extension MerchantConfig {
    /// The owner's own route first, else the built-in one; nil means the old search walk.
    public func effectiveSpotRoute(builtIn: FlargRoute? = SpotRoute.builtIn) -> FlargRoute? { spotRoute ?? builtIn }
}
