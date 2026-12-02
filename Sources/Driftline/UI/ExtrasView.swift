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
                Text("At a calm moment Driftline opens the inventory (Items) and the Aura Storage, takes a picture of each and posts them to the webhooks with “Screenshots” ticked (Settings tab).")
                    .font(.callout).foregroundStyle(.secondary)
                if model.config.extras.captureMinutes > 0, !model.config.webhooks.contains(where: { $0.enabled && $0.screenshots }) {
                    Text("No webhook has “Screenshots” ticked yet: nothing will be sent.").font(.callout).foregroundStyle(.orange)
                }
            }

            Section("New auras on Discord") {
                Picker("Check the chat's Server tab", selection: $model.config.extras.auraFeedMinutes) {
                    ForEach(feedChoices, id: \.self) { m in Text(m == 0 ? "Off" : "Every \(m) min").tag(m) }
                }
                Text("While waiting for a bite, Driftline opens the chat's Server tab, posts the auras found since its last look to the webhooks with “Auras” ticked (Settings tab), then goes back to the Here tab. The first look only remembers where it is, so old auras aren't sent. Turn off the Global messages in the chat yourself, so only your server's auras show.")
                    .font(.callout).foregroundStyle(.secondary)
                if model.config.extras.auraFeedMinutes > 0, !model.config.webhooks.contains(where: { $0.enabled && $0.auras }) {
                    Text("No webhook has “Auras” ticked yet: nothing will be read or sent.").font(.callout).foregroundStyle(.orange)
                }
            }

            Section("Aura auto-lock") {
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
                    Text("Type a number: 2500000, 2,500,000, 750k, 2.5M or 1b. Leave it empty for Off.")
                        .font(.callout).foregroundStyle(.red)
                } else {
                    Text(model.config.extras.auraLockFrom == 0 ? "Off: no aura is locked."
                         : "Locks auras of 1 in \(RarityInput.format(model.config.extras.auraLockFrom)) or rarer.")
                        .font(.callout)
                }
                Text("Every hour Driftline opens the Aura Storage, clicks each aura and presses Lock on the unlocked ones at least this rare, so a new roll can’t replace them. It stops at the first aura below that rarity (the storage lists the rarest first). It never presses Remove or Unlock.")
                    .font(.callout).foregroundStyle(.secondary)
            }

            Section("Auto-rejoin") {
                Toggle("Rejoin my private server every day after the day change", isOn: $model.config.extras.rejoinEnabled)
                SecureField("Private server link (kept private)", text: $model.config.extras.rejoinLink)
                    .textFieldStyle(.roundedBorder)
                if !model.config.extras.rejoinLink.isEmpty, RejoinLink.appURL(model.config.extras.rejoinLink) == nil {
                    Text("This isn't a Roblox private server link (roblox.com/share?code=… or …?privateServerLinkCode=…).")
                        .font(.callout).foregroundStyle(.red)
                }
                Stepper(value: $model.config.extras.rejoinMinuteUTC, in: 0...180, step: 1) {
                    Text("Rejoin at \(RejoinSchedule.localTime(minuteUTC: model.config.extras.rejoinMinuteUTC)) (your time)")
                }
                Text("The game's day changes at midnight UTC. Driftline quits Roblox, opens your server, clicks Play once it has loaded, then walks back to fishing (if fishing is on).")
                    .font(.callout).foregroundStyle(.secondary)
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
