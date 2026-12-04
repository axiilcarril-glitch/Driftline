import DriftlineCore

/// Owner 2026-12-03: when Captain Flarg can't be found, don't stop the whole macro: keep doing
/// everything else (merchants, potions, biome items, captures, aura lock) without fishing.
@MainActor
func fullInventoryChecks(_ t: CheckRunner) {
    t.run("full inventory never stops the macro") {
        t.check("sold some fish: fish again",
                FullInventory.next(autoSell: true, sale: (summary: "sold 12", sold: 12)) == .fishAgain)
        if case .keepGoingWithoutFishing(let why) = FullInventory.next(autoSell: true, sale: nil) {
            t.check("Flarg not found: keep going without fishing", why.contains("Captain Flarg"), why)
        } else { t.check("Flarg not found: keep going without fishing", false) }
        if case .keepGoingWithoutFishing = FullInventory.next(autoSell: true, sale: (summary: "nothing", sold: 0)) {
            t.check("nothing set to sell: keep going without fishing", true)
        } else { t.check("nothing set to sell: keep going without fishing", false) }
        if case .keepGoingWithoutFishing = FullInventory.next(autoSell: false, sale: nil) {
            t.check("auto-sell off: keep going without fishing", true)
        } else { t.check("auto-sell off: keep going without fishing", false) }
    }
    // Owner 2026-12-04: the spot or Captain Flarg not found ended the run, or left a wrong message.
    // Whatever can't be found, fishing stops and everything else keeps going.
    t.run("something not found: fishing stops, the rest keeps going") {
        if case .keepGoingWithoutFishing(let why) = FullInventory.next(autoSell: true, sale: (summary: "nothing", sold: 0)) {
            t.check("nothing sold: doesn't blame the Fish Sale tab", !why.contains("set to sell"), why)
        }
        let lost = LostFishing("Couldn't find the fishing spot again after selling")
        t.check("says what wasn't found", lost.why.contains("fishing spot"))
        t.check("says the rest keeps going", lost.notice.contains("keep going"), lost.notice)
    }
}
