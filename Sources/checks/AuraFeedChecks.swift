import CoreGraphics
import Foundation
import DriftlineCore

/// Owner 2026-12-02: every 5 min, open the chat's Server tab, send the auras found below the bookmark.
@MainActor
func auraFeedChecks(_ t: CheckRunner) {
    t.run("server messages: auras read from the owner's screenshot") {
        let boxes = try TextReader.read(Fixtures.cgImage("server-messages", folder: "auras"))
        let found = ServerFeed.auras(boxes)
        t.check("5 auras, top to bottom", found.map(\.aura) == ["Comet", "Wraith", "Spectre", "Spectre", "Jade"], "\(found)")
        t.check("rarities", found.map(\.rarity) == [120_000, 4_100_000, 140_000, 140_000, 125_000], "\(found.map(\.rarity))")
        t.check("the Server tab is found", ServerFeed.tab("server", in: boxes) != nil)
        t.check("the Here tab is found", ServerFeed.tab("here", in: boxes) != nil)
    }
    t.run("server messages: one line read from text") {
        func box(_ s: String, _ y: Double) -> TextBox { TextBox(text: s, rect: CGRect(x: 0.01, y: y, width: 0.3, height: 0.02)) }
        let a = ServerFeed.auras([box("Bob(@bobby) HAS FOUND Comet, CHANCE", 0.2), box("OF 1 IN 120,000!", 0.23)])
        t.check("player, aura, rarity", a == [AuraFound(player: "Bob", aura: "Comet", rarity: 120_000)], "\(a)")
        t.check("a cut-off top line is ignored", ServerFeed.auras([box("OF 1 IN 120,000!", 0.2)]).isEmpty)
    }
    t.run("server messages: bookmark") {
        func a(_ n: String, _ r: Int = 100_000) -> AuraFound { AuraFound(player: "", aura: n, rarity: r) }
        var b = AuraBookmark()
        t.check("first look: bookmark only, nothing sent", b.newer([a("Comet"), a("Jade")]).isEmpty)
        t.check("then only what is below the bookmark", b.newer([a("Comet"), a("Jade"), a("Wraith")]) == [a("Wraith")])
        t.check("nothing new: nothing sent", b.newer([a("Comet"), a("Jade"), a("Wraith")]).isEmpty)
        t.check("the same aura again is new", b.newer([a("Jade"), a("Wraith"), a("Wraith")]) == [a("Wraith")])
        t.check("OCR o/a slip still matches the bookmark",
                b.newer([a("Jade"), a("Wroith"), a("Wraith"), a("Spectre")]) == [a("Spectre")])
        t.check("bookmark scrolled away: everything visible is new", b.newer([a("Gilded"), a("Glock")]) == [a("Gilded"), a("Glock")])
        t.check("unreadable chat keeps the bookmark", b.newer([]).isEmpty && b.newer([a("Gilded"), a("Glock"), a("Nova")]) == [a("Nova")])
    }
    t.run("server messages: settings and Discord") {
        t.check("off by default", ExtrasConfig().auraFeedMinutes == 0)
        let old = try JSONDecoder().decode(ExtrasConfig.self, from: Data(#"{"captureMinutes":30}"#.utf8))
        t.check("older settings load with the feed off", old.auraFeedMinutes == 0 && old.captureMinutes == 30)
        let hook = try JSONDecoder().decode(WebhookConfig.self, from: Data(#"{"name":"a","url":"u"}"#.utf8))
        t.check("older webhooks: Auras off", !hook.auras)
        var h = WebhookConfig(name: "auras", url: "https://discord.com/api/webhooks/1/x"); h.auras = true
        t.check("Auras listed in the test message", h.kinds.contains("Auras"))
        let e = AlertEvent.aura(AuraFound(player: "Bob", aura: "Wraith", rarity: 4_100_000))
        t.check("an aura goes to the Auras webhooks", e.category == .auras)
        t.check("title and detail", e.title == "Aura: Wraith" && e.detail.contains("1 in 4,100,000"), "\(e.title) / \(e.detail)")
        let fake = FakeTransport([])
        let sender = WebhookSender(transport: fake, sleep: { _ in })
        let other = WebhookConfig(name: "biomes", url: "https://discord.com/api/webhooks/2/y")
        let hooks = [h, other]
        let r = sem { await sender.send(e, to: hooks) }
        t.check("sent to the Auras webhook only", r == [.sent("auras"), .skipped("biomes")], "\(r)")
    }
}
