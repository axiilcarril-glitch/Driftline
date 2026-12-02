import Foundation
import UserNotifications
import DriftlineCore

/// Roblox log → parser → biome changes → app state, macOS notification, Discord.
@MainActor
final class BiomeAlerts {
    private var tailer: LogTailer?
    private var tracker = BiomeTracker()
    private weak var model: AppModel?

    init(model: AppModel) { self.model = model }

    func start() {
        guard tailer == nil else { return }
        let t = LogTailer { [weak self] line in
            let events = BloxstrapParser.parse(line: line)
            guard !events.isEmpty else { return }
            Task { @MainActor in self?.handle(events) }
        }
        t.start()
        tailer = t
    }

    func stop() { tailer?.stop(); tailer = nil }

    private func handle(_ events: [RobloxLogEvent]) {
        guard let model else { return }
        for e in events {
            switch e {
            case .equipped(let aura): model.equippedAura = aura
            case .inMainMenu: model.inMainMenu = true
            case .biome:
                model.inMainMenu = false
                if let change = tracker.ingest(e) {
                    model.currentBiome = change.to
                    // The first biome seen after launch is state, not news.
                    if change.from != nil && shouldNotify(change.to, model.config) {
                        notify(.biome(change), model: model)
                    }
                }
            }
        }
    }

    private func shouldNotify(_ biome: String, _ c: AppConfig) -> Bool {
        c.notifyBiomes.isEmpty ? biome != "NORMAL" : c.notifyBiomes.contains(biome)
    }

    func notify(_ event: AlertEvent, model: AppModel) {
        // A stop is already shown on screen by AppModel.stop (AppNotice), not twice.
        if model.config.macNotifications, !event.isStop { LocalNotifier.post(title: event.title, body: event.detail) }
        let hooks = model.config.webhooks
        guard !hooks.isEmpty else { return }
        Task {
            let results = await model.webhookSender.send(event, to: hooks)
            model.lastAlertResults = results
        }
    }
}

enum LocalNotifier {
    /// UNUserNotificationCenter needs a real app bundle; skip when run unbundled (swift run).
    static var available: Bool { Bundle.main.bundleIdentifier != nil && Bundle.main.bundlePath.hasSuffix(".app") }

    static func requestPermission() {
        guard available else { return }
        UNUserNotificationCenter.current().delegate = ShowWhileInFront.shared
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Driftline's own notices: started, stopped, Roblox not found (owner 2026-12-02).
    @MainActor static func post(_ notice: AppNotice, config: AppConfig) {
        guard config.macNotifications else { return }
        post(title: notice.title, body: notice.body)
    }

    static func post(title: String, body: String) {
        guard available else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}

/// macOS hides an app's notifications while that app is in front (pressing Start in Driftline):
/// show them anyway.
final class ShowWhileInFront: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ShowWhileInFront()
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }
}
