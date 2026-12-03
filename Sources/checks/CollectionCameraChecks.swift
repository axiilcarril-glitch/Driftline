import Foundation
import DriftlineCore

/// Owner 2026-12-03: opening and closing Collection always puts the camera back the same way, so new
/// routes start from that instead of turning toward the board or the portal. Older routes keep theirs.
@MainActor
func collectionCameraChecks(_ t: CheckRunner) {
    t.run("route camera: Collection or landmark") {
        let old = try JSONDecoder().decode(FlargRoute.self, from: Data(#"{"steps":[{"key":"w","down":true,"atMs":0}],"durationMs":500}"#.utf8))
        t.check("a route saved before: landmark", old.camera == .landmark && old.durationMs == 500 && old.steps.count == 1)
        var r = FlargRoute(steps: [], durationMs: 0)
        t.check("new route value: landmark unless set", r.camera == .landmark)
        r.camera = .collection
        let back = try JSONDecoder().decode(FlargRoute.self, from: JSONEncoder().encode(r))
        t.check("Collection saved and read back", back.camera == .collection)
        let odd = try JSONDecoder().decode(FlargRoute.self, from: Data(#"{"steps":[],"durationMs":0,"camera":"spin"}"#.utf8))
        t.check("unknown camera value: landmark", odd.camera == .landmark)
        t.check("built-in routes keep the landmark until re-recorded",
                FlargRoute.builtIn?.camera == .landmark && SpotRoute.builtIn?.camera == .landmark)
    }
}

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
