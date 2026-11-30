import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
    }
}

@main
struct DriftlineApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let model = AppModel.shared

    var body: some Scene {
        Window("Driftline", id: "main") {
            MainWindow(model: model)
                .task { model.launch() }
        }
        MenuBarExtra("Driftline", systemImage: model.running ? "fish.fill" : "fish") {
            MenuContent(model: model)
        }
    }
}
