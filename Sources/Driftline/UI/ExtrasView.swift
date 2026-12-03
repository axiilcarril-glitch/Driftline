import SwiftUI
import DriftlineCore

/// Discord captures, aura auto-lock, auto-rejoin (owner, 2026-12-02).
struct ExtrasView: View {
    @Bindable var model: AppModel
    private let captureChoices = [0, 30, 60, 120, 240]
    private let feedChoices = [0, 5, 10, 20, 30]
    /// What's typed in the auto-lock box (owner 2026-12-02: any number, not a short list).
    @StateObject private var lock = LockForm()

    var body: some View {
        Form {
            Section("Discord captures") {
                Picker("Send the inventory and auras", selection: $model.config.extras.captureMinutes) {
                    ForEach(captureChoices, id: \.self) { m in Text(m == 0 ? "Off" : m < 60 ? "Every \(m) min" : "Every \(m / 60) h").tag(m) }
                }
                if model.config.extras.captureMinutes > 0, !model.config.webhooks.contains(where: { $0.enabled && $0.screenshots }) {
                    Text("No webhook has “Screenshots” ticked yet: nothing will be sent.").font(.callout).foregroundStyle(.orange)
                }
            }

            Section("New auras on Discord") {
                Picker("Check the chat's Server tab", selection: $model.config.extras.auraFeedMinutes) {
                    ForEach(feedChoices, id: \.self) { m in Text(m == 0 ? "Off" : "Every \(m) min").tag(m) }
                }
                Text("Turn off Global messages in the Roblox chat so only your server's auras show.")
                    .font(.callout).foregroundStyle(.secondary)
                if model.config.extras.auraFeedMinutes > 0, !model.config.webhooks.contains(where: { $0.enabled && $0.auras }) {
                    Text("No webhook has “Auras” ticked yet: nothing will be read or sent.").font(.callout).foregroundStyle(.orange)
                }
            }

            Section("Aura auto-lock") {
                Toggle("Lock rare auras every hour", isOn: $model.config.extras.auraLockEnabled)
                if model.config.extras.auraLockEnabled {
                LabeledContent("Lock auras from 1 in") {
                    TextField("Off", text: $lock.text, prompt: Text("e.g. 2,500,000 or 2.5M"))
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 200)
                        .onSubmit { lock.text = RarityInput.format(model.config.extras.auraLockFrom) }
                        .onChange(of: lock.text) { _, new in
                            if let n = RarityInput.parse(new) { model.config.extras.auraLockFrom = n }
                        }
                }
                if RarityInput.parse(lock.text) == nil {
                    Text("Type a number like 2500000, 750k or 2.5M.")
                        .font(.callout).foregroundStyle(.red)
                } else {
                    Text(model.config.extras.auraLockFrom == 0 ? "Type a rarity to lock from."
                         : "Locks 1 in \(RarityInput.format(model.config.extras.auraLockFrom)) or rarer.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                }
            }

            Section("Auto-rejoin") {
                Toggle("Rejoin my private server every day", isOn: $model.config.extras.rejoinEnabled)
                SecureField("Private server link (kept private)", text: $model.config.extras.rejoinLink)
                    .textFieldStyle(.roundedBorder)
                if !model.config.extras.rejoinLink.isEmpty, RejoinLink.appURL(model.config.extras.rejoinLink) == nil {
                    Text("This isn't a Roblox private server link (roblox.com/share?code=… or …?privateServerLinkCode=…).")
                        .font(.callout).foregroundStyle(.red)
                }
                Stepper(value: $model.config.extras.rejoinMinuteUTC, in: 0...180, step: 1) {
                    Text("Rejoin at \(RejoinSchedule.localTime(minuteUTC: model.config.extras.rejoinMinuteUTC)) (your time)")
                }
            }
        }
        .formStyle(.grouped)
        .onAppear {
            guard !lock.loaded else { return }
            lock.loaded = true
            lock.text = RarityInput.format(model.config.extras.auraLockFrom)
        }
        .scrollContentBackground(.hidden)
    }
}

/// Local UI state without the @State macro (not shipped with Command Line Tools).
@MainActor
final class LockForm: ObservableObject {
    @Published var text = ""
    var loaded = false
}
