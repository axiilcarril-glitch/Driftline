/// What Start does first (owner 2026-12-03).
public enum StartChoice: Equatable, Sendable {
    /// The Fish button already shows: fish where the player stands.
    case fishHere
    /// Take the fishing-spot route.
    case walkToSpot
    /// Not at the spot and no route: the player has to walk there.
    case needSpot
    /// Fishing off: reset to the spawn and do everything else from there.
    case resetAndStay

    public static func decide(fishing: Bool, atSpot: Bool, fishHereIfThere: Bool, hasRoute: Bool) -> StartChoice {
        guard fishing else { return .resetAndStay }
        if atSpot, fishHereIfThere || !hasRoute { return .fishHere }
        return hasRoute ? .walkToSpot : .needSpot
    }
}
