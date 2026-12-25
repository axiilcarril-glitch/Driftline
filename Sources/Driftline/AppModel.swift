import AppKit
import Observation
import DriftlineCore

@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    var config: AppConfig { didSet { saveConfig() } }
    var configWarning: String?
    var currentBiome: String?
    var equippedAura: String?
    var inMainMenu = false
    var robloxRunning = false
    /// True while Driftline itself closes and reopens Roblox (ExtrasRunner.rejoin).
    @ObservationIgnored var rejoining = false
    var lastAlertResults: [WebhookResult] = []
    var permissionsOK = false
    var running = false
    var statusMessage = "Idle"
    @ObservationIgnored let updater = Updater()
    // Fishing
    var catches = 0
    var lastCatch: String?
    var phase = "Idle"
    var lastScreen = "—"
    var debugLine = ""
    /// Merchant purchases this session (one Start→Stop); reset at Start.
    var sessionBought: [String: Int] = [:]
    var tab: AppTab = .fishing
    var lastMerchant: String?
    /// Route recording status shown in the Fish Sale tab.
    var routeStatus: String?
    var spotRouteStatus: String?
    var jakeRouteStatus: String?
    var cauldronRouteStatus: String?
    var routeRecording = false
    /// The same task slot, replaying a route to try it (Test route button).
    var routeTesting = false
    /// Potions tab: "Pop now" test running, and its last result.
    var potionTest = false
    var potionStatus: String?
    @ObservationIgnored private var potionTask: Task<Void, Never>?
    /// Crafting tab: "Craft here" running, and its last word.
    var craftingHere = false
    var craftHereStatus: String?
    @ObservationIgnored private var craftHereTask: Task<Void, Never>?
    /// One thing sends input at a time.
    var busy: Bool { running || potionTest || routeRecording || craftingHere }

    @ObservationIgnored let store = ConfigStore(directory: ConfigStore.defaultDirectory)
    @ObservationIgnored let webhookSender = WebhookSender()
    @ObservationIgnored private(set) var biomeAlerts: BiomeAlerts!
    @ObservationIgnored private var hotkeys: Hotkeys?
    @ObservationIgnored private let keepAwake = KeepAwake()
    @ObservationIgnored private var pollTimer: Timer?
    /// The running macro's task (plan 2 assigns it); cancelled on stop.
    @ObservationIgnored var runTask: Task<Void, Never>?

    init() {
        let loaded = ConfigStore(directory: ConfigStore.defaultDirectory).load()
        config = loaded.config
        configWarning = loaded.warning
        biomeAlerts = BiomeAlerts(model: self)
    }

    func launch() {
        biomeAlerts.start()
        UserInputMonitor.shared.start()
        LocalNotifier.requestPermission()
        registerHotkeys()
        refreshStatus()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { [weak self] in self?.refreshStatus() }
        }
        if config.checkForUpdates {
            Task { await self.updater.check() }
        }
    }

    func registerHotkeys() {
        hotkeys?.unregister()
        hotkeys = Hotkeys([
            (config.startHotkey, { @MainActor [weak self] in self?.start() }),
            (config.stopHotkey, { @MainActor [weak self] in self?.stop() }),
            (HotkeySpec.f3, { @MainActor [weak self] in self?.captureSession.snapNow(note: "hotkey") }),
        ])
    }

    @ObservationIgnored lazy var captureSession = CaptureSession(model: self)

    func refreshStatus() {
        permissionsOK = Permissions.allGranted
        robloxRunning = RobloxWindow.runningApp() != nil
        if SupervisorPolicy.stopsForClosedRoblox(running: running, robloxRunning: robloxRunning, rejoining: rejoining) { stop(reason: "Roblox closed") }
    }

    /// Arms the run (awake, focus) and starts the fishing runner.
    func start() {
        guard !busy else { return }
        guard !config.needsTermsAcceptance else { statusMessage = "Accept the terms first"; return }
        guard permissionsOK else { statusMessage = "Grant permissions first"; return }
        guard robloxRunning else {
            statusMessage = "Open Roblox first"
            LocalNotifier.post(.robloxNotFound, config: config)
            return
        }
        running = true
        sessionBought = [:]
        InputPoster.shared.arm()
        keepAwake.begin()
        RobloxWindow.activate()
        statusMessage = "Running"
        phase = "Starting"
        runTask = Task { await FishingRunner.shared.run(model: self) }
        LocalNotifier.post(.started, config: config)
    }

    /// Potions tab button: pop the chosen potions once now, without a biome (to try it out).
    func testPotions() {
        guard !busy else { return }
        guard permissionsOK else { potionStatus = "Grant permissions first"; return }
        guard robloxRunning else { potionStatus = "Open Roblox first"; return }
        guard !config.potions.plan.isEmpty else { potionStatus = "Choose at least one potion first"; return }
        potionTest = true
        potionStatus = "Popping…"
        potionTask = Task {
            RunLog.begin()
            RobloxWindow.activate()
            try? await Task.sleep(for: .milliseconds(700))
            InputPoster.shared.arm()
            do { potionStatus = try await PotionRunner(merchants: MerchantRunner()).pop(model: self) }
            catch { potionStatus = "Stopped: \(error)" }
            InputPoster.shared.disarm()
            InputPoster.shared.releaseAll()
            RunLog.log("potion test: \(potionStatus ?? "-")")
            RunLog.end()
            potionTest = false
            potionTask = nil
        }
    }

    /// Crafting tab button: Add Everything then Craft on the recipe on screen, until stopped (owner 2026-12-24).
    func craftHere() {
        guard !busy else { return }
        guard permissionsOK else { craftHereStatus = "Grant permissions first"; return }
        guard robloxRunning else { craftHereStatus = "Open Roblox first"; return }
        craftingHere = true
        craftHereStatus = "Starting…"
        keepAwake.begin()
        craftHereTask = Task {
            RunLog.begin()
            RunLog.log("craft here started")
            RobloxWindow.activate()
            var end = "Stopped."
            do {
                try await Task.sleep(for: .milliseconds(1200))   // over 1 s: the click on the button isn't the user taking over
                InputPoster.shared.arm()
                end = try await CraftRunner(merchants: MerchantRunner()).craftHere(model: self)
            } catch is CancellationError {} catch { if !Task.isCancelled { end = "Stopped: \(error)" } }
            InputPoster.shared.disarm()
            InputPoster.shared.releaseAll()
            RunLog.log("run ended: craft here: \(end)")
            RunLog.end()
            keepAwake.end()
            craftHereStatus = end
            craftingHere = false
            craftHereTask = nil
        }
    }

    func stop(reason: String = "Stopped") {
        potionTask?.cancel()
        craftHereTask?.cancel()
        if routeRecording { RouteRecording.shared.cancel(model: self) }   // the stop hotkey stops a recording too
        InputPoster.shared.disarm()
        runTask?.cancel()
        runTask = nil
        InputPoster.shared.releaseAll()
        if !craftingHere { keepAwake.end() }   // Craft here ends its own
        let wasRunning = running
        running = false
        statusMessage = reason
        phase = reason
        if wasRunning && reason != "Stopped" { biomeAlerts.notify(.stopped(reason: reason), model: self) }
        if wasRunning { LocalNotifier.post(AppNotice.forStop(reason: reason), config: config) }
    }

    func sendTestWebhook(_ hook: WebhookConfig) {
        var h = hook
        h.enabled = true
        // Names what this webhook will receive; it used to always say "Biome" (owner, 2026-12-02).
        Task { lastAlertResults = await webhookSender.send(.test(h), to: [h]) }
    }

    private func saveConfig() {
        do { try store.save(config) } catch { configWarning = "Could not save settings: \(error.localizedDescription)" }
    }
}
