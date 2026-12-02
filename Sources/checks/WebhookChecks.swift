import Foundation
import DriftlineCore

final class FakeTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    var responses: [Result<(status: Int, headers: [String: String], body: Data), Error>]
    private(set) var calls: [(URL, Data)] = []
    init(_ r: [Result<(status: Int, headers: [String: String], body: Data), Error>]) { responses = r }
    func post(_ url: URL, body: Data, contentType: String) async throws -> (status: Int, headers: [String: String], body: Data) {
        try await post(url, body: body)
    }
    func post(_ url: URL, body: Data) async throws -> (status: Int, headers: [String: String], body: Data) {
        let r = lock.withLock { () -> Result<(status: Int, headers: [String: String], body: Data), Error> in
            calls.append((url, body))
            return responses.isEmpty ? .success((204, [:], Data())) : responses.removeFirst()
        }
        return try r.get()
    }
}

final class SleepLog: @unchecked Sendable {
    private let lock = NSLock()
    private(set) var durations: [Double] = []
    func add(_ d: Double) { lock.lock(); durations.append(d); lock.unlock() }
}

struct Boom: Error {}

@MainActor
func webhookChecks(_ t: CheckRunner) async {
    await t.runAsync("webhooks") {
        let good = "https://discord.com/api/webhooks/123/abc"
        let event = AlertEvent.biome(BiomeChange(from: nil, to: "WINDY"))

        let payload = DiscordPayload.make(event, at: Date(timeIntervalSince1970: 0))
        let obj = try JSONSerialization.jsonObject(with: payload) as? [String: Any]
        let title = ((obj?["embeds"] as? [[String: Any]])?.first?["title"]) as? String
        t.check("payload title", title == "Biome: WINDY" && obj?["username"] as? String == "Driftline", "\(String(describing: title))")

        let ft1 = FakeTransport([])
        let s1 = WebhookSender(transport: ft1, sleep: { _ in })
        let r1 = await s1.send(event, to: [WebhookConfig(name: "off", url: good, enabled: false),
                                           WebhookConfig(name: "nobiome", url: good, biomes: false)])
        t.check("disabled or opted-out hooks skipped", r1 == [.skipped("off"), .skipped("nobiome")] && ft1.calls.isEmpty, "\(r1)")

        let ft2 = FakeTransport([])
        let r2 = await WebhookSender(transport: ft2, sleep: { _ in }).send(event, to: [WebhookConfig(name: "bad", url: "http://example.com")])
        t.check("invalid URL fails without a request", r2 == [.failed("bad", reason: "invalid URL")] && ft2.calls.isEmpty, "\(r2)")

        let sleeps = SleepLog()
        let ft3 = FakeTransport([.success((429, [:], Data(#"{"retry_after": 1.5}"#.utf8))), .success((204, [:], Data()))])
        let r3 = await WebhookSender(transport: ft3, sleep: { sleeps.add($0) }).send(event, to: [WebhookConfig(name: "rl", url: good)])
        t.check("429 waits retry_after then retries once", r3 == [.sent("rl")] && ft3.calls.count == 2 && sleeps.durations == [1.5], "\(r3) \(sleeps.durations)")

        let ft4 = FakeTransport([.success((500, [:], Data()))])
        let r4 = await WebhookSender(transport: ft4, sleep: { _ in }).send(event, to: [WebhookConfig(name: "e", url: good)])
        t.check("HTTP error reported", r4 == [.failed("e", reason: "HTTP 500")], "\(r4)")

        let ft5 = FakeTransport([.failure(Boom())])
        let r5 = await WebhookSender(transport: ft5, sleep: { _ in }).send(event, to: [WebhookConfig(name: "x", url: "https://discordapp.com/api/webhooks/1/y")])
        t.check("transport error reported, no crash", { if case .failed("x", _) = r5.first { return true }; return false }(), "\(r5)")

        let ft6 = FakeTransport([.success((429, [:], Data(#"{"retry_after": 0.1}"#.utf8))), .success((429, [:], Data(#"{"retry_after": 0.1}"#.utf8)))])
        let r6 = await WebhookSender(transport: ft6, sleep: { _ in }).send(event, to: [WebhookConfig(name: "rl2", url: good)])
        t.check("second 429 gives up", r6 == [.failed("rl2", reason: "rate limited")] && ft6.calls.count == 2, "\(r6)")
    }
}

/// Owner 2026-12-02: "Send test" always said "Biome"; it must name what the webhook is set to receive.
@MainActor
func webhookTestMessageChecks(_ t: CheckRunner) {
    t.run("Send test names the webhook's own message types") {
        var h = WebhookConfig(name: "m", url: "https://discord.com/api/webhooks/1/x", biomes: false, merchants: true, errors: false)
        t.check("merchants only", AlertEvent.test(h).title == "Test: Merchants" && !AlertEvent.test(h).title.lowercased().contains("biome"))
        h.screenshots = true
        t.check("merchants + screenshots", AlertEvent.test(h).title == "Test: Merchants, Screenshots")
        let all = WebhookConfig(name: "a", url: "u", screenshots: true)
        t.check("everything", AlertEvent.test(all).title == "Test: Biomes, Merchants, Errors, Screenshots")
        let none = WebhookConfig(name: "n", url: "u", biomes: false, merchants: false, errors: false)
        t.check("nothing ticked: says so", AlertEvent.test(none).detail.contains("nothing"))

        let fake = FakeTransport([])
        let sender = WebhookSender(transport: fake, sleep: { _ in })
        let hook = WebhookConfig(name: "e", url: "https://discord.com/api/webhooks/2/y", biomes: false, merchants: false, errors: true)
        let r = sem { await sender.send(.test(hook), to: [hook]) }
        let body = fake.calls.first.map { String(decoding: $0.1, as: UTF8.self) } ?? ""
        t.check("sent, saying Errors, not Biome", r == [.sent("e")] && body.contains("Test: Errors") && !body.contains("Biome"), "\(r) \(body)")
    }
}
