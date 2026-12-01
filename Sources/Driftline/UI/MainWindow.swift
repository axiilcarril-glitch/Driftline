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
                    Picker("", selection: $model.tab) {
                        ForEach(AppTab.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 840)
                    Group {
                        switch model.tab {
                        case .fishing: FishingView(model: model)
                        case .merchants: MerchantsView(model: model)
                        case .fishSale: FishSaleView(model: model)
                        case .potions: PotionsView(model: model)
                        case .extras: ExtrasView(model: model)
                        case .comingSoon: ComingSoonView()
                        case .capture: CaptureView(model: model)
                        case .settings: SettingsView(model: model)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
                    .disabled(model.running || model.potionTest || model.routeRecording || !model.robloxRunning)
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
            let detail = model.running ? model.phase : model.statusMessage
            if !["Idle", "Stopped", "Running", "Starting"].contains(detail) {
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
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

enum AppTab: String, CaseIterable, Identifiable {
    case fishing, merchants, fishSale, potions, extras, capture, settings, comingSoon
    var id: String { rawValue }
    var title: String { self == .fishSale ? "Fish Sale" : self == .comingSoon ? "Coming Soon" : rawValue.capitalized }
    var symbol: String {
        switch self {
        case .fishing: "fish"
        case .merchants: "cart"
        case .fishSale: "dollarsign.circle"
        case .potions: "flask"
        case .extras: "wand.and.stars"
        case .capture: "camera"
        case .settings: "gearshape"
        case .comingSoon: "sparkles"
        }
    }
}
