import SwiftUI

struct MenuContent: View {
    @Bindable var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Text("Biome: \(model.currentBiome ?? "—")")
        Text(model.statusMessage)
        Divider()
        Button(model.running ? "Stop" : "Start") { model.running ? model.stop() : model.start() }
        Button("Open Driftline") { openWindow(id: "main"); NSApp.activate() }
        Divider()
        Text("Version \(AppInfo.versionLabel)")
        Button("Quit Driftline") { NSApp.terminate(nil) }
    }
}
