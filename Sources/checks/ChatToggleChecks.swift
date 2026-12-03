import CoreGraphics
import DriftlineCore

/// Owner 2026-12-03: the open chat covers Collection's [Exit]. The chat stays closed; Driftline opens it
/// with the chat icon only to check merchants and auras (both in the same opening), then closes it.
@MainActor
func chatToggleChecks(_ t: CheckRunner) {
    t.run("chat open or closed") {
        let open = try TextReader.read(Fixtures.cgImage("server-messages", folder: "auras"))
        t.check("tabs showing: open", ChatWindow.isOpen(open))
        let spawn = try TextReader.read(Fixtures.cgImage("spawn-most-rolled"))
        t.check("no tabs: closed", !ChatWindow.isOpen(spawn))
        t.check("a 'here' far right isn't the chat", !ChatWindow.isOpen([TextBox(text: "Here", rect: CGRect(x: 0.7, y: 0.1, width: 0.04, height: 0.02))]))
    }
    t.run("one chat opening for both checks") {
        t.check("nothing due: chat stays closed", ChatCheck(merchants: false, auras: false).opensChat == false)
        t.check("merchants due: open", ChatCheck(merchants: true, auras: false).opensChat)
        t.check("auras due: open", ChatCheck(merchants: false, auras: true).opensChat)
        let both = ChatCheck(merchants: true, auras: true)
        t.check("both due: one opening, merchants (Here tab) first", both.opensChat && both.steps == [.merchants, .auras])
    }
}
