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
                         ? "On: Start walks to the fishing spot by itself and fishes there, and walks back to it after a merchant or a sale."
                         : "Off: Start only watches the chat for merchants and visits them (Merchants tab). No fishing spot needed.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Label("Route to the fishing spot", systemImage: "point.topleft.down.to.point.bottomright.curvepath").font(.headline)
                    if let r = model.config.merchants.spotRoute {
                        Text("Recorded: \(String(format: "%.1f", Double(r.durationMs) / 1000)) s, \(r.presses) key presses. Start works from anywhere, and every walk back replays it.")
                    } else if SpotRoute.builtIn != nil {
                        Text("Using Driftline's built-in route: Start works from anywhere. Record your own only if it doesn't work for you.").foregroundStyle(.secondary)
                    } else {
                        Text("Not recorded: start at the spot yourself; after a merchant or a sale, Driftline searches its way back.").foregroundStyle(.secondary)
                    }
                    Text("Press Record: Driftline resets you and turns the camera to the MOST ROLLED board, then walk to the fishing spot with W A S D, Space and the ← → arrows (turning the camera with the mouse isn't recorded). Recording ends by itself when the Fishing panel appears.")
                        .font(.callout).foregroundStyle(.secondary)
                    HStack {
                        if model.routeRecording {
                            Button("Stop (don't save)") { RouteRecording.shared.cancel(model: model) }
                        } else {
                            Button(model.config.merchants.spotRoute == nil ? "Record route" : "Record again") { RouteRecording.shared.start(model: model, target: .fishingSpot) }
                                .disabled(model.running)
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
                    Label("How to fish", systemImage: "info.circle").font(.headline)
                    Text("1. Open Roblox and join the game. You can be anywhere: Driftline resets you and walks to the fishing spot by itself.")
                    Text("2. Press Start (F1) and leave the keyboard alone. Driftline casts, hooks, plays the minigame, closes the result and repeats.")
                    Text("3. If the fishing panel disappears, Driftline walks back to the spot; if it can't get there, it stops and alerts you.")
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
                    Text("Clicking or typing pauses it (during the minigame: a key, scroll or right click). F2 stops it.")
                        .font(.footnote).foregroundStyle(.tertiary)
                }
                .glassCard()
            }
            .padding(.vertical, 8)
        }
    }
}
