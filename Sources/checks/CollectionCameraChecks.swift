import Foundation
import DriftlineCore

/// Owner's screenshot 2026-12-03: Collection opens "Aura Collections [Exit]" over the whole screen (the left
/// menu is gone), so it is closed with [Exit].
@MainActor
func collectionScreenChecks(_ t: CheckRunner) {
    t.run("Aura Collections screen and its [Exit]") {
        let boxes = try TextReader.read(Fixtures.cgImage("collection", folder: "extras"))
        let s = CollectionScreen.read(boxes)
        t.check("open", s.isOpen, "\(boxes.prefix(4).map(\.text))")
        if let e = s.exit { t.check("[Exit] on the title's right end", abs(e.x - 0.2) < 0.03 && abs(e.y - 0.165) < 0.03, "\(e)") }
        else { t.check("[Exit] found", false) }
        let spawn = try TextReader.read(Fixtures.cgImage("spawn-most-rolled"))
        t.check("not open at the spawn", !CollectionScreen.read(spawn).isOpen)
        let tooltip = [TextBox(text: "Collection", rect: CGRect(x: 0.03, y: 0.44, width: 0.06, height: 0.02))]
        t.check("the icon's tooltip alone isn't the screen", !CollectionScreen.read(tooltip).isOpen)
    }
}
