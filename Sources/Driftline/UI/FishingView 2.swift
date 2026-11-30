import SwiftUI
import DriftlineCore

struct FishingView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupBox("How to fish") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("1. In Roblox, walk to the fishing spot until the Fishing panel (with the Fish button) shows.")
                    Text("2. Press Start (F1) and leave the keyboard alone. Driftline casts, hooks, plays the minigame and repeats.")
                    Text("3. If the fishing panel disappears, Driftline stops and alerts you instead of wandering off.")
                }
                .font(.callout)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            GroupBox("Fish") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button("Start (\(model.config.startHotkey.name))") { model.start() }
                            .disabled(model.running || !model.robloxRunning)
                        Button("Stop (\(model.config.stopHotkey.name))") { model.stop() }.disabled(!model.running)
                    }
                    LabeledContent("Now", value: model.phase)
                    LabeledContent("Screen", value: model.lastScreen)
                    LabeledContent("Catches", value: "\(model.catches)" + (model.lastCatch.map { " (last: \($0))" } ?? ""))
                    if !model.debugLine.isEmpty { Text(model.debugLine).font(.caption.monospaced()).foregroundStyle(.secondary) }
                    Text("Clicking or typing pauses it; moving the mouse is fine. F2 stops it.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            Spacer()
        }
        .padding(20)
    }
}
