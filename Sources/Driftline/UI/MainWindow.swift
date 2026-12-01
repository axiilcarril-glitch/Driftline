import SwiftUI
import DriftlineCore

struct MainWindow: View {
    @Bindable var model: AppModel

    var body: some View {
        Group {
            if model.config.needsTermsAcceptance {
                TermsView(model: model)
            } else if !model.permissionsOK {
                PermissionsView()
            } else {
                TabView {
                    StatusView(model: model).tabItem { Label("Status", systemImage: "gauge") }
                    FishingView(model: model).tabItem { Label("Fishing", systemImage: "fish") }
                    MerchantsView(model: model).tabItem { Label("Merchants", systemImage: "cart") }
                    CaptureView(model: model).tabItem { Label("Capture", systemImage: "camera") }
                    SettingsView(model: model).tabItem { Label("Settings", systemImage: "gearshape") }
                }
                .padding(.top, 4)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Text("Driftline \(AppInfo.versionLabel)").font(.caption2).foregroundStyle(.secondary).padding(.bottom, 4)
        }
        .frame(minWidth: 520, minHeight: 420)
    }
}

struct StatusView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let w = model.configWarning { Text(w).foregroundStyle(.orange) }
            UpdateBanner(updater: model.updater)
            LabeledContent("Roblox", value: model.robloxRunning ? (model.inMainMenu ? "Main menu" : "Running") : "Not open")
            LabeledContent("Biome", value: model.currentBiome ?? "Waiting for a change…")
            LabeledContent("Equipped aura", value: model.equippedAura ?? "—")
            LabeledContent("Macro", value: model.statusMessage)
            HStack {
                Button("Start (\(model.config.startHotkey.name))") { model.start() }
                    .disabled(model.running || !model.robloxRunning)
                Button("Stop (\(model.config.stopHotkey.name))") { model.stop() }
                    .disabled(!model.running)
            }
            Text("Fishing: Fishing tab. Merchants: Merchants tab.")
                .font(.footnote).foregroundStyle(.secondary)
            #if DEBUG
            Divider()
            Button("Debug: tap Space in Roblox in 3 s") {
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    InputPoster.shared.arm()
                    defer { if !model.running { InputPoster.shared.disarm() } }
                    do { try await InputPoster.shared.press(.space, holdMs: 60); model.statusMessage = "Sent Space" }
                    catch { model.statusMessage = "\(error)" }
                }
            }
            #endif
            Spacer()
        }
        .padding(20)
    }
}

struct UpdateBanner: View {
    @Bindable var updater: Updater

    var body: some View {
        switch updater.state {
        case .idle:
            EmptyView()
        case .available(let r):
            HStack {
                Text("Driftline \(r.version) is available.")
                Button("Update now") { Task { await updater.install(r) } }
            }
        case .working(let msg):
            HStack { ProgressView().controlSize(.small); Text(msg) }
        case .failed(let msg):
            VStack(alignment: .leading) {
                Text(msg).foregroundStyle(.red)
                Link("Open the releases page", destination: URL(string: AppInfo.releasesURL)!)
            }
        }
    }
}
