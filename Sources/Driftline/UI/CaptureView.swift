import SwiftUI
import Combine

final class CaptureForm: ObservableObject {
    @Published var label = "fishing minigame"
}

struct CaptureView: View {
    @Bindable var model: AppModel
    @StateObject private var form = CaptureForm()
    private let presets = ["spawn", "walk to fishing spot", "fishing minigame", "merchant", "biome"]

    var body: some View {
        let s = model.captureSession
        VStack(alignment: .leading, spacing: 12) {
            Text("Capture session").font(.title3.bold())
            Text("Records screenshots of the Roblox window only, every \(model.config.captureIntervalSeconds, specifier: "%.0f") s plus whenever you press F3. The result is a zip you can share to help tune detection.")
                .foregroundStyle(.secondary)
            Picker("What are you recording?", selection: $form.label) {
                ForEach(presets, id: \.self) { Text($0) }
            }
            .disabled(s.active)
            HStack {
                if s.active {
                    Button("Stop and save") { Task { try? await s.end() } }
                    Button("Snap now (F3)") { s.snapNow(note: "manual") }
                    Text("\(s.count) frames").monospacedDigit()
                } else {
                    Button("Start capturing") { RobloxWindow.activate(); s.begin(label: form.label) }
                        .disabled(!model.robloxRunning)
                }
            }
            if let e = s.lastError { Text(e).foregroundStyle(.red).font(.callout) }
            if let z = s.lastZip { Text("Saved \(z.lastPathComponent)").font(.callout).foregroundStyle(.green) }
            Spacer()
        }
        .padding(20)
    }
}
