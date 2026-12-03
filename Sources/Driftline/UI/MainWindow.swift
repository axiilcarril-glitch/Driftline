import SwiftUI
import DriftlineCore

struct MainWindow: View {
    @Bindable var model: AppModel

    private var tabSelection: Binding<AppTab?> {
        Binding(get: { model.tab }, set: { if let t = $0 { model.tab = t } })
    }

    var body: some View {
        Group {
            if model.config.needsTermsAcceptance {
                TermsView(model: model)
            } else if !model.permissionsOK {
                PermissionsView()
            } else {
                // Categories on the side (owner 2026-12-03), each with its own soft colour.
                NavigationSplitView {
                    List(selection: tabSelection) {
                        Section {
                            ForEach(AppTab.main) { SidebarRow(tab: $0).tag($0) }
                        }
                        Section {
                            ForEach(AppTab.other) { SidebarRow(tab: $0).tag($0) }
                        }
                    }
                    .listStyle(.sidebar)
                    .navigationSplitViewColumnWidth(min: 160, ideal: 180, max: 220)
                } detail: {
                    VStack(spacing: 12) {
                        HeaderCard(model: model)
                        UpdateBanner(updater: model.updater)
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
                        .tint(model.tab.tickColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                    .padding(.horizontal, 14).padding(.top, 10)
                    .navigationTitle(model.tab.title)
                }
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

/// The glass header on one line: state, biome, catches, merchant, Start and Stop (owner 2026-12-03).
struct HeaderCard: View {
    @Bindable var model: AppModel

    private var state: (String, Color) {
        if model.running { return model.phase.hasPrefix("Paused") ? ("Paused", Theme.amber) : ("Running", Theme.calm) }
        return ("Idle", .secondary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    Circle().fill(state.1).frame(width: 8, height: 8)
                    Text(state.0).font(.callout.weight(.medium))
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(state.1.opacity(0.16), in: Capsule())
                let biome = model.currentBiome
                HeaderChip(symbol: biome.map(BiomeStyle.symbol) ?? "cloud.sun", color: biome.map(BiomeStyle.color) ?? .secondary,
                           value: biome?.capitalized ?? "—", help: "Biome")
                HeaderChip(symbol: "fish", color: AppTab.fishing.color, value: "\(model.catches)", help: "Catches")
                HeaderChip(symbol: "cart", color: AppTab.merchants.color, value: model.lastMerchant ?? "—", help: "Last merchant")
                HeaderChip(symbol: "gamecontroller", color: model.robloxRunning ? Theme.calm : .secondary,
                           value: model.robloxRunning ? (model.inMainMenu ? "Menu" : "Roblox") : "Closed", help: "Roblox")
                Spacer(minLength: 8)
                Button { model.start() } label: { Label("Start", systemImage: "play.fill") }
                    .glassButton(prominent: true)
                    .disabled(model.running || model.potionTest || model.routeRecording || !model.robloxRunning)
                    .help("F1")
                Button { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                    .glassButton()
                    .disabled(!model.running)
                    .help("F2")
            }
            let detail = model.running ? model.phase : model.statusMessage
            if !["Idle", "Stopped", "Running", "Starting"].contains(detail) {
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .glassCard(padding: 12)
    }
}

/// A coloured symbol and a value, its name in the tooltip.
struct HeaderChip: View {
    let symbol: String
    let color: Color
    let value: String
    let help: String
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(value).monospacedDigit().lineLimit(1)
        }
        .font(.callout)
        .help(help)
    }
}

/// One category in the sidebar.
struct SidebarRow: View {
    let tab: AppTab
    var body: some View {
        HStack(spacing: 9) {
            CategoryIcon(symbol: tab.symbol, color: tab.color)
            Text(tab.title)
        }
        .padding(.vertical, 2)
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
    static let main: [AppTab] = [.fishing, .merchants, .fishSale, .potions, .extras, .capture]
    static let other: [AppTab] = [.settings, .comingSoon]

    var hue: BiomeStyle.Hue {
        switch self {
        case .fishing: .blue
        case .merchants: .amber
        case .fishSale: .green
        case .potions: .purple
        case .extras: .pink
        case .capture: .orange
        case .settings, .comingSoon: .grey
        }
    }
    var color: Color { hue.color }
    /// Ticks and switches in this tab: its colour, or Driftline's slate blue for the grey ones.
    var tickColor: Color { hue == .grey ? Theme.tint : color }

    var symbol: String {
        switch self {
        case .fishing: "fish.fill"
        case .merchants: "cart.fill"
        case .fishSale: "dollarsign"
        case .potions: "flask.fill"
        case .extras: "wand.and.stars"
        case .capture: "camera.fill"
        case .settings: "gearshape.fill"
        case .comingSoon: "sparkles"
        }
    }
}
