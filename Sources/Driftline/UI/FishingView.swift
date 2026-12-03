import SwiftUI
import DriftlineCore

struct FishingView: View {
    @Bindable var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Fishing", isOn: $model.config.fishingEnabled).font(.headline).disabled(model.running)
                    Text(model.config.fishingEnabled
                         ? "Start walks to the fishing spot and fishes."
                         : "Off: Start resets you to the spawn and does everything else from there.")
                        .font(.callout).foregroundStyle(.secondary)
                    Toggle("If the Fish button already shows, fish right there", isOn: $model.config.fishHereIfThere)
                        .disabled(model.running || !model.config.fishingEnabled)
                }
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Label("Route to the fishing spot", systemImage: "point.topleft.down.to.point.bottomright.curvepath").font(.headline)
                    if let r = model.config.merchants.spotRoute {
                        Text("Your route: \(String(format: "%.1f", Double(r.durationMs) / 1000)) s.")
                    } else if SpotRoute.builtIn != nil {
                        Text("Built-in route. Record your own only if it misses.").foregroundStyle(.secondary)
                    } else {
                        Text("No route: start at the spot yourself.").foregroundStyle(.secondary)
                    }
                    HStack {
                        if model.routeRecording {
                            Button("Stop (don't save)") { RouteRecording.shared.cancel(model: model) }
                        } else {
                            Button(model.config.merchants.spotRoute == nil ? "Record route" : "Record again") { RouteRecording.shared.start(model: model, target: .fishingSpot) }
                                .disabled(model.running)
                                .help("Walk with W A S D, Space and ← →. Stops by itself at the spot.")
                        }
                        if model.config.merchants.spotRoute != nil, !model.routeRecording {
                            Button("Delete route", role: .destructive) { model.config.merchants.spotRoute = nil }
                        }
                    }
                    if let s = model.spotRouteStatus { Text(s).font(.callout) }
                }
                .font(.callout)
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Label("Live", systemImage: "waveform").font(.headline)
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                        GridRow { Text("Now").foregroundStyle(.secondary); Text(model.phase) }
                        GridRow { Text("Screen").foregroundStyle(.secondary); Text(model.lastScreen) }
                        GridRow { Text("Last catch").foregroundStyle(.secondary); Text(model.lastCatch ?? "—") }
                    }
                    if !model.debugLine.isEmpty {
                        Text(model.debugLine).font(.caption.monospaced()).foregroundStyle(.secondary)
                    }
                    Text("Start F1 · Stop F2 · clicking or typing pauses it.")
                        .font(.footnote).foregroundStyle(.tertiary)
                }
                .glassCard()
            }
            .padding(.vertical, 8)
        }
    }
}
