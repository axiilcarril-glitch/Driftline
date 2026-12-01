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
        let title = CGRect(x: 0.46, y: 0.29, width: 0.08, height: 0.025)
        let misread = InventoryReader.closeButton([TextBox(text: "Inventary", rect: title)])
        t.check("title read 'Inventary' (game font): X still placed", misread.map { abs($0.x - (0.50 + 0.08 * 3.04)) < 0.001 } ?? false, "\(String(describing: misread))")
        let merged = InventoryReader.closeButton([TextBox(text: "Inventory X", rect: CGRect(x: 0.46, y: 0.29, width: 0.28, height: 0.025))])
        t.check("title merged with its X: the X is the box's right end", merged.map { abs($0.x - 0.735) < 0.01 } ?? false, "\(String(describing: merged))")
        t.check("inventory open is seen (to check it closed)", InventoryReader.isOpen(live) && !InventoryReader.isOpen(boxes(["Fishing", "Fish"])))
    }
}
