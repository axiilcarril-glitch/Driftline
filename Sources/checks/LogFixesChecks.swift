import CoreGraphics
import DriftlineCore

private func box(_ s: String, _ x: Double, _ y: Double, w: Double = 0.06) -> TextBox {
    TextBox(text: s, rect: CGRect(x: x - w / 2, y: y - 0.01, width: w, height: 0.02))
}

/// Three bugs found in the owner's logs of 2026-12-11 to 2026-12-14.
@MainActor
func logFixesChecks(_ t: CheckRunner) {
    // 2026-12-13 22:28: the window's Sell wasn't read, so the shop's own Sell behind it was clicked 361
    // times. "Sold 369 fish" was false, and fishing stopped.
    t.run("sell confirm: never the shop's Sell behind it") {
        let question = box("Do you really want to sell", 0.5, 0.459, w: 0.2), name = box("\"Shrimprite weighing 9.2?\"", 0.5, 0.501, w: 0.2)
        let behind = box("Sell", 0.268, 0.755), all = box("Sell All", 0.347, 0.755), cancel = box("Cancel", 0.5836, 0.596)
        if case .confirm(_, let s, _) = SaleScreenReader.read([question, name, cancel, behind, all]) {
            t.check("Sell not read: its place from Cancel", abs(s.x - 0.4164) < 0.01 && abs(s.y - 0.596) < 0.01, "\(s)")
        } else { t.check("Sell not read: still the confirm", false) }
        if case .confirm(_, let s, _) = SaleScreenReader.read([question, name, box("Sell", 0.418, 0.597), cancel, behind, all]) {
            t.check("Sell read: that one", abs(s.x - 0.418) < 0.001, "\(s)")
        } else { t.check("Sell read: the confirm", false) }
        t.check("neither button read: look again", SaleScreenReader.read([question, name, behind, all]) == .shopOpen)
    }

    // 2026-12-11 and 13: fishing had stopped beside Captain Flarg. His "Talk" was taken for the
    // merchant's, so the visit pressed E for 2 minutes and never teleported.
    t.run("merchant visit: a Talk before the teleport is someone else's") {
        var v = MerchantVisit(wishlist: [], bought: [:], minCoins: 0)
        let use = CGPoint(x: 0.5, y: 0.4)
        t.check("Talk at the start: open the inventory", v.next(.talkPrompt, nowMs: 0) == .openInventory)
        t.check("Talk while it opens: no E", v.next(.talkPrompt, nowMs: 400) == .wait(400))
        t.check("not teleported yet", !v.teleported)
        t.check("Use", v.next(.inventory(itemsTab: nil, searchField: nil, teleporter: nil, useButton: use, itemsActive: true), nowMs: 900) == .click(use))
        t.check("teleported", v.teleported)
        t.check("Talk now: press E", v.next(.talkPrompt, nowMs: 4_000) == .press(.e))
    }

    // Lucky Penny (77,777 coins) was clicked, but its name never read, in 8 shops out of 8.
    t.run("merchant shop: the selected name with a misread or unknown rarity") {
        func selected(_ line: String, slots: [String] = ["Speed Potion", "Lucky Penny", "Lucky Potion"]) -> String? {
            let row = slots.enumerated().map { box($1, 0.4 + Double($0) * 0.15, 0.80) }
            return ShopReader.read([box("Mori's Shop", 0.3, 0.30), box(line, 0.4, 0.36, w: 0.2), box("Gives you luck", 0.4, 0.40),
                                    box("Purchose for (77,777 Coins)", 0.4, 0.75, w: 0.2)] + row)?.selected
        }
        t.check("Rore", selected("Lucky Penny | Rore") == "Lucky Penny", "\(selected("Lucky Penny | Rore") ?? "nil")")
        t.check("Legendory", selected("Lucky Penny | Legendory") == "Lucky Penny")
        t.check("a rarity Driftline doesn't know", selected("Lucky Penny | Speciol") == "Lucky Penny", "\(selected("Lucky Penny | Speciol") ?? "nil")")
        t.check("another item isn't taken for the shorter name", selected("Speed Potion XL | Speciol") == "")
        t.check("a description isn't a name", selected("Lucky Penny gives you more luck") == "")
    }
}
