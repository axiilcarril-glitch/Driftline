import Foundation

public enum DiscordPayload {
    public static func make(_ e: AlertEvent, at date: Date) -> Data {
        let body: [String: Any] = [
            "username": "Driftline",
            "embeds": [[
                "title": e.title,
                "description": e.detail,
                "timestamp": ISO8601DateFormatter().string(from: date),
            ]],
        ]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data()
    }

    /// A message with image attachments (multipart/form-data, Discord's `payload_json` + `files[n]`).
    public static func multipart(content: String, files: [(name: String, data: Data)], boundary: String) -> Data {
        var d = Data()
        func add(_ s: String) { d.append(Data(s.utf8)) }
        let json = (try? JSONSerialization.data(withJSONObject: ["username": "Driftline", "content": content])) ?? Data()
        add("--\(boundary)\r\nContent-Disposition: form-data; name=\"payload_json\"\r\nContent-Type: application/json\r\n\r\n")
        d.append(json); add("\r\n")
        for (i, f) in files.enumerated() {
            add("--\(boundary)\r\nContent-Disposition: form-data; name=\"files[\(i)]\"; filename=\"\(f.name)\"\r\nContent-Type: \(f.name.hasSuffix(".jpg") ? "image/jpeg" : "image/png")\r\n\r\n")
            d.append(f.data); add("\r\n")
        }
        add("--\(boundary)--\r\n")
        return d
    }
}

public protocol HTTPTransport: Sendable {
    func post(_ url: URL, body: Data) async throws -> (status: Int, headers: [String: String], body: Data)
    func post(_ url: URL, body: Data, contentType: String) async throws -> (status: Int, headers: [String: String], body: Data)
}


public struct URLSessionTransport: HTTPTransport {
    public init() {}
    public func post(_ url: URL, body: Data) async throws -> (status: Int, headers: [String: String], body: Data) {
        try await post(url, body: body, contentType: "application/json")
    }
    public func post(_ url: URL, body: Data, contentType: String) async throws -> (status: Int, headers: [String: String], body: Data) {
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: req)
        let http = resp as? HTTPURLResponse
        let headers = (http?.allHeaderFields as? [String: String]) ?? [:]
        return (http?.statusCode ?? 0, headers, data)
    }
}

public enum WebhookResult: Equatable, Sendable {
    case sent(String)
    case skipped(String)
    case failed(String, reason: String)
}

public actor WebhookSender {
    private let transport: HTTPTransport
    private let sleep: @Sendable (Double) async -> Void
    static let allowedPrefixes = ["https://discord.com/api/webhooks/", "https://discordapp.com/api/webhooks/",
                                  "https://ptb.discord.com/api/webhooks/", "https://canary.discord.com/api/webhooks/"]

    public init(transport: HTTPTransport = URLSessionTransport(),
                sleep: @escaping @Sendable (Double) async -> Void = { try? await Task.sleep(for: .seconds($0)) }) {
        self.transport = transport
        self.sleep = sleep
    }

    public static func isValid(_ url: String) -> Bool {
        allowedPrefixes.contains { url.hasPrefix($0) } && URL(string: url) != nil
    }

    public func send(_ e: AlertEvent, to hooks: [WebhookConfig], at date: Date = Date()) async -> [WebhookResult] {
        var results: [WebhookResult] = []
        for hook in hooks {
            let wanted: Bool = switch e.category {
            case .biomes: hook.biomes
            case .merchants: hook.merchants
            case .errors: hook.errors
            case .auras: hook.auras
            case .crafting: hook.crafting
            case .test: true
            }
            guard hook.enabled, wanted else { results.append(.skipped(hook.name)); continue }
            guard Self.isValid(hook.url), let url = URL(string: hook.url) else {
                results.append(.failed(hook.name, reason: "invalid URL")); continue
            }
            results.append(await post(hook.name, url, DiscordPayload.make(e, at: date)))
        }
        return results
    }

    /// Which webhooks get a picture: Screenshots (inventory, aura storage) or Merchants (the shop).
    public enum ImageKind: Sendable { case screenshots, merchants }

    /// Images to the webhooks with that kind ticked.
    public func sendImages(content: String, files: [(name: String, data: Data)], to hooks: [WebhookConfig],
                           kind: ImageKind = .screenshots) async -> [WebhookResult] {
        var results: [WebhookResult] = []
        let boundary = "driftline-\(UUID().uuidString)"
        let body = DiscordPayload.multipart(content: content, files: files, boundary: boundary)
        for hook in hooks {
            let wanted = kind == .screenshots ? hook.screenshots : hook.merchants
            guard hook.enabled, wanted else { results.append(.skipped(hook.name)); continue }
            guard Self.isValid(hook.url), let url = URL(string: hook.url) else {
                results.append(.failed(hook.name, reason: "invalid URL")); continue
            }
            results.append(await post(hook.name, url, body, contentType: "multipart/form-data; boundary=\(boundary)"))
        }
        return results
    }

    private func post(_ name: String, _ url: URL, _ body: Data, contentType: String = "application/json") async -> WebhookResult {
        for attempt in 0..<2 {
            do {
                let r = try await transport.post(url, body: body, contentType: contentType)
                if (200..<300).contains(r.status) { return .sent(name) }
                if r.status == 429 {
                    if attempt == 1 { return .failed(name, reason: "rate limited") }
                    let obj = try? JSONSerialization.jsonObject(with: r.body) as? [String: Any]
                    let wait = (obj?["retry_after"] as? Double) ?? Double(r.headers["Retry-After"] ?? "") ?? 1
                    await sleep(min(wait, 60))
                    continue
                }
                return .failed(name, reason: "HTTP \(r.status)")
            } catch {
                return .failed(name, reason: error.localizedDescription)
            }
        }
        return .failed(name, reason: "rate limited")
    }
}
