import SwiftUI
import DriftlineCore
import Combine

final class NewWebhookForm: ObservableObject {
    @Published var name = ""
    @Published var url = ""
}

struct SettingsView: View {
    @Bindable var model: AppModel
    @StateObject private var form = NewWebhookForm()

    var body: some View {
        Form {
            Section("Alerts") {
                Toggle("macOS notifications", isOn: $model.config.macNotifications)
                Toggle("Check GitHub for updates (notify only)", isOn: $model.config.checkForUpdates)
            }
            Section("Discord webhooks") {
                ForEach($model.config.webhooks) { $hook in
                    VStack(alignment: .leading) {
                        HStack {
                            Toggle(hook.name, isOn: $hook.enabled).bold().toggleStyle(.tick(AppTab.settings.tickColor))
                            Spacer()
                            Button("Send test") { model.sendTestWebhook(hook) }
                            Button(role: .destructive) {
                                // Name read first: reading it (through the binding) while the list is being
                                // changed crashed the app (owner 2026-12-02, exclusivity violation).
                                let name = hook.name
                                model.config.webhooks.removeAll { $0.name == name }
                            } label: { Image(systemName: "trash") }
                        }
                        SecureField("Webhook URL (kept private)", text: $hook.url).textFieldStyle(.roundedBorder)
                        // Box first, then its name, with room before the next one: the box used to sit
                        // right after its name and look like it belonged to the next (owner 2026-12-02).
                        HStack(spacing: 18) {
                            Toggle("Biomes", isOn: $hook.biomes)
                            Toggle("Merchants", isOn: $hook.merchants)
                            Toggle("Errors", isOn: $hook.errors)
                            Toggle("Screenshots", isOn: $hook.screenshots)
                            Toggle("Auras", isOn: $hook.auras)
                            Toggle("Crafting", isOn: $hook.crafting)
                        }
                        .toggleStyle(.tick(AppTab.settings.tickColor))
                        .fixedSize()
                        if let r = model.lastAlertResults.first(where: { resultName($0) == hook.name }) {
                            Text(describe(r)).font(.caption).foregroundStyle(isSent(r) ? .green : .red)
                        }
                    }
                }
                HStack {
                    TextField("Name", text: $form.name).frame(width: 120)
                    SecureField("Paste webhook URL", text: $form.url)
                    Button("Add") {
                        model.config.webhooks.append(WebhookConfig(name: form.name, url: form.url))
                        form.name = ""; form.url = ""
                    }
                    .disabled(form.name.isEmpty || form.url.isEmpty || model.config.webhooks.contains { $0.name == form.name })
                }
            }
            Section("Hotkeys") {
                LabeledContent("Start", value: model.config.startHotkey.name)
                LabeledContent("Stop", value: model.config.stopHotkey.name)
                LabeledContent("Capture snapshot", value: "F3")
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func resultName(_ r: WebhookResult) -> String {
        switch r { case .sent(let n), .skipped(let n), .failed(let n, _): n }
    }
    private func isSent(_ r: WebhookResult) -> Bool { if case .sent = r { true } else { false } }
    private func describe(_ r: WebhookResult) -> String {
        switch r {
        case .sent: "Sent ✓"
        case .skipped: "Skipped (disabled)"
        case .failed(_, let reason): "Failed: \(reason)"
        }
    }
}
