import CoreGraphics
import DriftlineCore

/// Owner 2026-12-02 13:48: Escape opened the Roblox menu, the R that follows was missed, the menu stayed
/// open and the walk to Flarg pressed its buttons (Space on "Unmute All").
@MainActor
func robloxMenuChecks(_ t: CheckRunner) {
    t.run("the Roblox menu left open is recognised") {
        func b(_ s: String, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: 0.4, y: y, width: 0.1, height: 0.03)) }
        t.check("people tab with Unmute All", RobloxMenu.isOpen([b("People", 0.1), b("Settings", 0.1), b("Unmute All", 0.3)]))
        t.check("bottom buttons", RobloxMenu.isOpen([b("Reset Character", 0.9), b("Leave", 0.9), b("Resume", 0.9)]))
        t.check("OCR variants", RobloxMenu.isOpen([b("Reset Chorocter (R)", 0.9), b("Resume (Esc)", 0.9)]))
        t.check("fishing screen: no", !RobloxMenu.isOpen([b("Fishing", 0.6), b("Fish", 0.78), b("Auto roll : ON", 0.9)]))
        t.check("a chat line about settings: no", !RobloxMenu.isOpen([b("[Tip]: Check the Settings to change the graphics", 0.2)]))
        t.check("the respawn prompt is not the menu", !RobloxMenu.isOpen([b("Are you sure you want to respawn your character?", 0.4), b("Respawn", 0.5), b("Cancel", 0.5)]))
        t.check("Escape gets time to open the menu before R", ResetSequence.steps.first?.gapMs ?? 0 >= 500)
    }
}
