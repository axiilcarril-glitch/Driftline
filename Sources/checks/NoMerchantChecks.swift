import CoreGraphics
import Foundation
import DriftlineCore

/// Owner's screenshot (2026-12-01): Merchant Teleporter used with nobody around → a "Warning" box
/// bottom-right: "There's no merchant spawned. (Event merchant is not counted)". The inventory stays open.
@MainActor
func noMerchantChecks(_ t: CheckRunner) {
    t.run("no merchant warning") {
        func boxes(_ s: [String]) -> [TextBox] { s.map { TextBox(text: $0, rect: .zero) } }
        t.check("exact text", MerchantChat.isNoMerchantWarning(boxes(["Warning", "There's no merchant spawned. (Event merchant"])))
        t.check("game font typos", MerchantChat.isNoMerchantWarning(boxes(["Worning", "There's na merchont spowned. (Event merchont"])))
        t.check("a merchant arrival is not the warning", !MerchantChat.isNoMerchantWarning(boxes(["[Merchant]: Mari has arrived on the island."])))

        let live = try TextReader.read(Fixtures.cgImage("no-merchant", folder: "merchant"))
        t.check("owner's screenshot: warning read", MerchantChat.isNoMerchantWarning(live), "\(live.map(\.text))")
        let x = InventoryReader.closeButton(live)
        t.check("owner's screenshot: inventory X found top-right of the window", x.map { $0.x > 0.725 && $0.x < 0.745 && $0.y > 0.29 && $0.y < 0.32 } ?? false,
                "\(String(describing: x))")
        t.check("no inventory title: no X", InventoryReader.closeButton(boxes(["X"])) == nil)
        // Owner (13:44): the X was missed by ~12 px with the title-width estimate. X measured at (1471, 348) of 2000 × 1162.
        let open2 = try TextReader.read(Fixtures.cgImage("inventory-open", folder: "merchant"))
        let x2 = InventoryReader.closeButton(open2)
        t.check("owner's 13:44 screenshot: click lands on the X", x2.map { abs($0.x - 0.7355) < 0.006 && abs($0.y - 0.2995) < 0.01 } ?? false, "\(String(describing: x2))")
        let x1 = InventoryReader.closeButton(live)
        t.check("no-merchant screenshot: still on the X (1471, 347 of 2000 × 1132)", x1.map { abs($0.x - 0.7355) < 0.006 && abs($0.y - 0.3065) < 0.01 } ?? false, "\(String(describing: x1))")
        let title = CGRect(x: 0.46, y: 0.29, width: 0.08, height: 0.025)
        let misread = InventoryReader.closeButton([TextBox(text: "Inventary", rect: title)])
        t.check("title read 'Inventary' (game font): X still placed", misread.map { abs($0.x - (0.50 + 0.08 * 3.04)) < 0.001 } ?? false, "\(String(describing: misread))")
        let merged = InventoryReader.closeButton([TextBox(text: "Inventory X", rect: CGRect(x: 0.46, y: 0.29, width: 0.28, height: 0.025))])
        t.check("title merged with its X: the X is the box's right end", merged.map { abs($0.x - 0.735) < 0.01 } ?? false, "\(String(describing: merged))")
        t.check("inventory open is seen (to check it closed)", InventoryReader.isOpen(live) && !InventoryReader.isOpen(boxes(["Fishing", "Fish"])))
    }
}
