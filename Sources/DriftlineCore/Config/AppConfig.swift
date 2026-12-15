import Foundation

extension KeyedDecodingContainer {
    /// Missing or wrongly typed values fall back to the default instead of failing the whole file.
    func lenient<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

/// Decodes to nil instead of throwing, so one bad array element doesn't sink the rest.
struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws { value = try? T(from: decoder) }
}

public struct HotkeySpec: Codable, Equatable, Sendable {
    public var keyCode: UInt16
    public var name: String
    public init(keyCode: UInt16, name: String) { self.keyCode = keyCode; self.name = name }
    enum CodingKeys: String, CodingKey { case keyCode, name }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        keyCode = try c.decode(UInt16.self, forKey: .keyCode)
        name = c.lenient(.name, "Key \(keyCode)")
    }
    public static let f1 = HotkeySpec(keyCode: 122, name: "F1")
    public static let f2 = HotkeySpec(keyCode: 120, name: "F2")
    public static let f3 = HotkeySpec(keyCode: 99, name: "F3")
}

public struct WebhookConfig: Codable, Equatable, Sendable, Identifiable {
    public var name: String
    public var url: String
    public var enabled: Bool
    public var biomes: Bool
    public var merchants: Bool
    public var errors: Bool
    /// Inventory and aura captures (owner, 2026-12-02). Off for webhooks made before it existed.
    public var screenshots: Bool
    /// New auras from the chat's Server tab (owner, 2026-12-02). Off for older webhooks.
    public var auras: Bool = false
    /// Crafting updates from Jake (owner 2026-12-15). Off for older webhooks.
    public var crafting: Bool = false
    public var id: String { name }
    /// The message types ticked, in the order they're shown.
    public var kinds: [String] {
        [(biomes, "Biomes"), (merchants, "Merchants"), (errors, "Errors"), (screenshots, "Screenshots"), (auras, "Auras"), (crafting, "Crafting")].filter(\.0).map(\.1)
    }
    public init(name: String, url: String, enabled: Bool = true, biomes: Bool = true, merchants: Bool = true, errors: Bool = true,
                screenshots: Bool = false) {
        self.name = name; self.url = url; self.enabled = enabled
        self.biomes = biomes; self.merchants = merchants; self.errors = errors; self.screenshots = screenshots
    }
    enum CodingKeys: String, CodingKey { case name, url, enabled, biomes, merchants, errors, screenshots, auras, crafting }
    /// name and url are required; every toggle defaults to on.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        url = try c.decode(String.self, forKey: .url)
        enabled = c.lenient(.enabled, true)
        biomes = c.lenient(.biomes, true)
        merchants = c.lenient(.merchants, true)
        errors = c.lenient(.errors, true)
        screenshots = c.lenient(.screenshots, false)
        auras = c.lenient(.auras, false)
        crafting = c.lenient(.crafting, false)
    }
}

public struct ResetBudgetConfig: Codable, Equatable, Sendable {
    public var maxResets: Int
    public var windowSeconds: Double
    public init(maxResets: Int = 5, windowSeconds: Double = 600) { self.maxResets = maxResets; self.windowSeconds = windowSeconds }
    enum CodingKeys: String, CodingKey { case maxResets, windowSeconds }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        maxResets = c.lenient(.maxResets, 5)
        windowSeconds = c.lenient(.windowSeconds, 600)
    }
}

public struct AppConfig: Codable, Equatable, Sendable {
    public var startHotkey: HotkeySpec = .f1
    public var stopHotkey: HotkeySpec = .f2
    public var webhooks: [WebhookConfig] = []
    /// Biomes to alert on. Empty means every biome except NORMAL.
    public var notifyBiomes: Set<String> = []
    public var macNotifications: Bool = true
    public var resetBudget: ResetBudgetConfig = ResetBudgetConfig()
    public var userInputPauseSeconds: Double = 3.0
    public var captureIntervalSeconds: Double = 2.0
    public var checkForUpdates: Bool = true
    /// Version of the disclaimer/terms the user accepted (0 = never).
    public var acceptedTermsVersion: Int = 0
    public var reelTuning: ReelTuning = ReelTuning()
    public var merchants: MerchantConfig = MerchantConfig()
    public var fishSale: FishSaleConfig = FishSaleConfig()
    /// Off: Start only watches the chat for merchants (and visits them); no fishing.
    public var fishingEnabled = true
    /// At Start, fish where the player stands when the Fish button already shows, instead of walking
    /// the route (owner 2026-12-03).
    public var fishHereIfThere = true
    /// Biome potions (owner, 2026-12-01).
    public var potions = PotionConfig()
    /// Discord captures, aura auto-lock, auto-rejoin (owner, 2026-12-02).
    public var extras = ExtrasConfig()
    /// Crafting at Jake's (owner 2026-12-15).
    public var crafting = CraftConfig()

    public init() {}

    enum CodingKeys: String, CodingKey {
        case startHotkey, stopHotkey, webhooks, notifyBiomes, macNotifications, resetBudget,
             userInputPauseSeconds, captureIntervalSeconds, checkForUpdates, acceptedTermsVersion, reelTuning, merchants, fishSale, fishingEnabled, fishHereIfThere, potions, extras, crafting
    }

    /// Every field is optional on disk so older or hand-edited files keep working.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = AppConfig()
        startHotkey = c.lenient(.startHotkey, d.startHotkey)
        stopHotkey = c.lenient(.stopHotkey, d.stopHotkey)
        webhooks = ((try? c.decodeIfPresent([Lossy<WebhookConfig>].self, forKey: .webhooks)) ?? nil)?.compactMap(\.value) ?? d.webhooks
        notifyBiomes = c.lenient(.notifyBiomes, d.notifyBiomes)
        macNotifications = c.lenient(.macNotifications, d.macNotifications)
        resetBudget = c.lenient(.resetBudget, d.resetBudget)
        userInputPauseSeconds = c.lenient(.userInputPauseSeconds, d.userInputPauseSeconds)
        captureIntervalSeconds = c.lenient(.captureIntervalSeconds, d.captureIntervalSeconds)
        checkForUpdates = c.lenient(.checkForUpdates, d.checkForUpdates)
        acceptedTermsVersion = c.lenient(.acceptedTermsVersion, d.acceptedTermsVersion)
        reelTuning = c.lenient(.reelTuning, d.reelTuning)
        merchants = c.lenient(.merchants, d.merchants)
        fishSale = c.lenient(.fishSale, d.fishSale)
        fishingEnabled = c.lenient(.fishingEnabled, d.fishingEnabled)
        fishHereIfThere = c.lenient(.fishHereIfThere, d.fishHereIfThere)
        potions = c.lenient(.potions, d.potions)
        extras = c.lenient(.extras, d.extras)
        crafting = c.lenient(.crafting, d.crafting)
    }
}
