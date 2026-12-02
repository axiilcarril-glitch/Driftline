/// The route from the spawn to the fishing spot, the same for everyone (owner 2026-12-02 22:55):
/// recorded once by the owner after the camera is turned to the "MOST ROLLED" board, then shipped here.
/// Before each release, copy the owner's `merchants.spotRoute` from config.json into `builtIn`.
public enum SpotRoute {
    public static let builtIn: FlargRoute? = nil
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
