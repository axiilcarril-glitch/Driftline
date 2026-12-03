import Foundation
import DriftlineCore

/// Owner 2026-12-03: auto-lock gets its own switch; Start fishes in place when the Fish button already
/// shows (switchable); with fishing off, Start resets to the spawn and does everything else there.
@MainActor
func startChoiceChecks(_ t: CheckRunner) {
    t.run("auto-lock switch") {
        var x = ExtrasConfig(); x.auraLockFrom = 2_500_000
        t.check("new: switch off, nothing locked", !x.auraLockEnabled && x.effectiveAuraLockFrom == 0)
        x.auraLockEnabled = true
        t.check("on: locks from the number", x.effectiveAuraLockFrom == 2_500_000)
        let old = try JSONDecoder().decode(ExtrasConfig.self, from: Data(#"{"auraLockFrom": 1000000}"#.utf8))
        t.check("older settings with a number: stays on", old.auraLockEnabled && old.effectiveAuraLockFrom == 1_000_000)
        let none = try JSONDecoder().decode(ExtrasConfig.self, from: Data(#"{"auraLockFrom": 0}"#.utf8))
        t.check("older settings without a number: off", !none.auraLockEnabled)
        let back = try JSONDecoder().decode(ExtrasConfig.self, from: JSONEncoder().encode(x))
        t.check("saved and read back", back.auraLockEnabled)
    }
    t.run("what Start does") {
        t.check("Fish button showing: fish here", StartChoice.decide(fishing: true, atSpot: true, fishHereIfThere: true, hasRoute: true) == .fishHere)
        t.check("switch off: walk with the route anyway", StartChoice.decide(fishing: true, atSpot: true, fishHereIfThere: false, hasRoute: true) == .walkToSpot)
        t.check("switch off, no route: fish here", StartChoice.decide(fishing: true, atSpot: true, fishHereIfThere: false, hasRoute: false) == .fishHere)
        t.check("not at the spot: walk", StartChoice.decide(fishing: true, atSpot: false, fishHereIfThere: true, hasRoute: true) == .walkToSpot)
        t.check("not at the spot, no route: ask to walk there", StartChoice.decide(fishing: true, atSpot: false, fishHereIfThere: true, hasRoute: false) == .needSpot)
        t.check("fishing off: reset, stay at the spawn", StartChoice.decide(fishing: false, atSpot: true, fishHereIfThere: true, hasRoute: true) == .resetAndStay)
        t.check("new settings: fish here is on", AppConfig().fishHereIfThere)
    }
}
