import SwiftUI
import DriftlineCore

struct FishingView: View {
    @Bindable var model: AppModel

    var body: some View {
        let rec = model.recorder
        VStack(alignment: .leading, spacing: 14) {
            GroupBox("1 · Route to the fishing spot") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.routeExists ? "✅ Route recorded." : "No route yet. Record it once:")
                    Text("Click Record: Driftline resets your character to spawn. Then walk to the fishing spot with W/A/S/D (Space to jump), turning the camera with the mouse as usual, until the Fishing panel appears, and press F2 (or Stop).")
                        .font(.callout).foregroundStyle(.secondary)
                    HStack {
                        if rec.recording {
                            Button("Stop recording (F2)") { model.routeExists = rec.end() || model.routeExists }
                            Text("\(rec.stepCount) steps").monospacedDigit()
                        } else {
                            Button(model.routeExists ? "Record again" : "Record route") { Task { await rec.begin() } }
                                .disabled(!model.robloxRunning || model.running)
                        }
                    }
                    if let m = rec.message { Text(m).font(.callout) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            GroupBox("2 · Fish") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button("Start (\(model.config.startHotkey.name))") { model.start() }
                            .disabled(model.running || !model.routeExists || !model.robloxRunning)
                        Button("Stop (\(model.config.stopHotkey.name))") { model.stop() }.disabled(!model.running)
                    }
                    LabeledContent("Now", value: model.phase)
                    LabeledContent("Screen", value: model.lastScreen)
                    LabeledContent("Catches", value: "\(model.catches)" + (model.lastCatch.map { " (last: \($0))" } ?? ""))
                    if !model.debugLine.isEmpty { Text(model.debugLine).font(.caption.monospaced()).foregroundStyle(.secondary) }
                    Text("Leave the Mac alone while it fishes. Touching the mouse or keyboard pauses it; F2 stops it.")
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
