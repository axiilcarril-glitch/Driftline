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
                VStack(spacing: 14) {
                    HeaderCard(model: model)
                    UpdateBanner(updater: model.updater)
                    TabView {
                        FishingView(model: model).tabItem { Label("Fishing", systemImage: "fish") }
                        MerchantsView(model: model).tabItem { Label("Merchants", systemImage: "cart") }
                        CaptureView(model: model).tabItem { Label("Capture", systemImage: "camera") }
                        SettingsView(model: model).tabItem { Label("Settings", systemImage: "gearshape") }
                        #if DEBUG
                        StatusView(model: model).tabItem { Label("Debug", systemImage: "ladybug") }
                        #endif
                    }
                }
                .padding(16)
            }
        }
        .tint(Theme.tint)
        .safeAreaInset(edge: .bottom) {
            Text("Driftline \(AppInfo.versionLabel)").font(.caption2).foregroundStyle(.tertiary).padding(.bottom, 4)
        }
        .frame(minWidth: 620, minHeight: 560)
        .translucentWindow()
    }
}

/// The glass header: state, key numbers and the main buttons.
struct HeaderCard: View {
    @Bindable var model: AppModel

    private var state: (String, Color) {
        if model.running { return model.phase.hasPrefix("Paused") ? ("Paused", Theme.amber) : ("Running", Theme.calm) }
        return ("Idle", .secondary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Driftline").font(.title2.weight(.semibold))
                HStack(spacing: 6) {
                    Circle().fill(state.1).frame(width: 8, height: 8)
                    Text(state.0).font(.callout).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(.thinMaterial, in: Capsule())
                Spacer()
                Button { model.start() } label: { Label("Start", systemImage: "play.fill") }
                    .glassButton(prominent: true)
                    .disabled(model.running || !model.robloxRunning)
                    .help("F1")
                Button { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                    .glassButton()
                    .disabled(!model.running)
                    .help("F2")
            }
            HStack(spacing: 16) {
                Metric(title: "Roblox", value: model.robloxRunning ? (model.inMainMenu ? "Menu" : "Open") : "Closed", symbol: "gamecontroller")
                Metric(title: "Biome", value: model.currentBiome?.capitalized ?? "—", symbol: "cloud.sun")
                Metric(title: "Catches", value: "\(model.catches)", symbol: "fish")
                Metric(title: "Merchant", value: model.lastMerchant ?? "—", symbol: "cart")
            }
            Text(model.running ? model.phase : model.statusMessage)
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
        }
        .glassCard(padding: 18)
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
