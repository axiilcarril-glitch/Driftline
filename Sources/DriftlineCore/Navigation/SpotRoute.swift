/// The route from the spawn to the fishing spot, the same for everyone (owner 2026-12-02 22:55):
/// recorded once by the owner after Collection sets the camera (owner 2026-12-03), then shipped here.
/// Before each release, copy the owner's `merchants.spotRoute` from config.json into `builtIn`.
public enum SpotRoute {
    /// Recorded by the owner 2026-12-03 18:16 after Collection (24 steps, 12.5 s).
    public static let builtIn: FlargRoute? = FlargRoute(steps: [
        RouteStep(key: .w, down: true, atMs: 88),
        RouteStep(key: .d, down: true, atMs: 1589),
        RouteStep(key: .w, down: false, atMs: 1721),
        RouteStep(key: .space, down: true, atMs: 7351),
        RouteStep(key: .space, down: false, atMs: 7502),
        RouteStep(key: .space, down: true, atMs: 7919),
        RouteStep(key: .space, down: false, atMs: 8053),
        RouteStep(key: .space, down: true, atMs: 8496),
        RouteStep(key: .space, down: false, atMs: 8646),
        RouteStep(key: .space, down: true, atMs: 9057),
        RouteStep(key: .space, down: false, atMs: 9253),
        RouteStep(key: .space, down: true, atMs: 9589),
        RouteStep(key: .space, down: false, atMs: 9769),
        RouteStep(key: .s, down: true, atMs: 10094),
        RouteStep(key: .space, down: true, atMs: 10158),
        RouteStep(key: .d, down: false, atMs: 10237),
        RouteStep(key: .space, down: false, atMs: 10473),
        RouteStep(key: .space, down: true, atMs: 10709),
        RouteStep(key: .space, down: false, atMs: 11121),
        RouteStep(key: .d, down: true, atMs: 11290),
        RouteStep(key: .s, down: false, atMs: 11341),
        RouteStep(key: .space, down: true, atMs: 11422),
        RouteStep(key: .space, down: false, atMs: 11634),
        RouteStep(key: .d, down: false, atMs: 12253),
    ], durationMs: 12506)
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
