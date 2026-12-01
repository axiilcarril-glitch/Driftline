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
                         ? "On: Start fishes at your spot, and walks back to it after a merchant or a sale."
                         : "Off: Start only watches the chat for merchants and visits them (Merchants tab). No fishing spot needed.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                .glassCard()

                VStack(alignment: .leading, spacing: 8) {
                    Label("How to fish", systemImage: "info.circle").font(.headline)
                    Text("1. In Roblox, walk to a fishing spot until the Fishing panel with the Fish button shows.")
                    Text("2. Press Start (F1) and leave the keyboard alone. Driftline casts, hooks, plays the minigame, closes the result and repeats.")
                    Text("3. If the fishing panel disappears, Driftline stops and alerts you instead of wandering off.")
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
