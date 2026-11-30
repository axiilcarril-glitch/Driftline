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
    var lastAlertResults: [WebhookResult] = []
    var permissionsOK = false
    var running = false
    var statusMessage = "Idle"
    var updateAvailable: String?
    // Fishing
    var catches = 0
    var lastCatch: String?
    var phase = "Idle"
    var lastScreen = "—"
    var debugLine = ""
    var routeExists = RouteStore().load(RouteRecorder.routeName) != nil
    @ObservationIgnored lazy var recorder = RouteRecorder()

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
        LocalNotifier.requestPermission()
        registerHotkeys()
        refreshStatus()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { [weak self] in self?.refreshStatus() }
        }
        if config.checkForUpdates {
            Task { self.updateAvailable = await UpdateChecker.latestVersion() }
        }
    }

    func registerHotkeys() {
        hotkeys?.unregister()
        hotkeys = Hotkeys([
            (config.startHotkey, { @MainActor [weak self] in self?.start() }),
            (config.stopHotkey, { @MainActor [weak self] in
                guard let self else { return }
                if self.recorder.recording { self.routeExists = self.recorder.end() || self.routeExists } else { self.stop() }
            }),
            (HotkeySpec.f3, { @MainActor [weak self] in self?.captureSession.snapNow(note: "hotkey") }),
        ])
    }

    @ObservationIgnored lazy var captureSession = CaptureSession(model: self)

    func refreshStatus() {
        permissionsOK = Permissions.allGranted
        robloxRunning = RobloxWindow.runningApp() != nil
        if running && !robloxRunning { stop(reason: "Roblox closed") }
    }

    /// Foundation build: arms the run (awake, focus). The fishing loop plugs in here in plan 2.
    func start() {
        guard !running else { return }
        guard !config.needsTermsAcceptance else { statusMessage = "Accept the terms first"; return }
        guard permissionsOK else { statusMessage = "Grant permissions first"; return }
        guard robloxRunning else { statusMessage = "Open Roblox first"; return }
        guard routeExists else { statusMessage = "Record the route to the fishing spot first (Fishing tab)"; return }
        running = true
        InputPoster.shared.arm()
        keepAwake.begin()
        RobloxWindow.activate()
        statusMessage = "Running"
        phase = "Starting"
        runTask = Task { await FishingRunner.shared.run(model: self) }
    }

    func stop(reason: String = "Stopped") {
        InputPoster.shared.disarm()
        runTask?.cancel()
        runTask = nil
        InputPoster.shared.releaseAll()
        keepAwake.end()
        let wasRunning = running
        running = false
        statusMessage = reason
        phase = reason
        if wasRunning && reason != "Stopped" { biomeAlerts.notify(.stopped(reason: reason), model: self) }
    }

    func sendTestWebhook(_ hook: WebhookConfig) {
        var h = hook
        h.enabled = true; h.biomes = true
        Task { lastAlertResults = await webhookSender.send(.biome(BiomeChange(from: "NORMAL", to: "TEST")), to: [h]) }
    }

    private func saveConfig() {
        do { try store.save(config) } catch { configWarning = "Could not save settings: \(error.localizedDescription)" }
    }
}
