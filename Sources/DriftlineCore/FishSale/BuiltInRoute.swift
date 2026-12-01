import Foundation

extension FlargRoute {
    /// The owner's route from the spawn (camera on the red portal) to Captain Flarg, shipped to every
    /// user who hasn't recorded their own. nil until the owner records it.
    public static let builtIn: FlargRoute? = nil
}

extension FishSaleConfig {
    /// The route sale trips follow: the user's own, else the built-in one, else none (search walk).
    public func effectiveRoute(builtIn: FlargRoute? = FlargRoute.builtIn) -> FlargRoute? { route ?? builtIn }
}
