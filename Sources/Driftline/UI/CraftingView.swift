import SwiftUI
import DriftlineCore

/// Local UI state without the @State macro (not shipped with Command Line Tools).
@MainActor
private final class CraftForm: ObservableObject {
    @Published var tab = CraftTab.gear
    @Published var typed = ""
}

/// Crafts to follow at Jake's: what to craft, how often to check, the way there (owner 2026-12-15).
struct CraftingView: View {
    @Bindable var model: AppModel
    @StateObject private var form = CraftForm()

    private var cfg: CraftConfig { model.config.crafting }

    var body: some View {
        Form {
            Section {
                Toggle("Check my crafts at Jake's", isOn: $model.config.crafting.enabled)
                Picker("Check every", selection: $model.config.crafting.everyMinutes) {
                    Text("30 minutes").tag(30)
                    Text("hour").tag(60)
                    Text("2 hours").tag(120)
                    Text("4 hours").tag(240)
                }
                if cfg.enabled {
                    if cfg.targets.isEmpty { warning("Choose a craft below.") }
                    if cfg.effectiveRoute() == nil { warning("Record the route to Jake below.") }
                    if !model.config.webhooks.contains(where: { $0.enabled && $0.crafting }) {
                        warning("For Discord updates, tick Crafting on a webhook in Settings.")
                    }
                }
            }

            Section("My crafts") {
                ForEach(cfg.targets, id: \.self) { t in row(t) }
                Picker("Tab", selection: $form.tab) { ForEach(CraftTab.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented)
                HStack {
                    Menu("Add from the list") {
                        ForEach(CraftCatalog.names(form.tab).filter { n in !cfg.targets.contains { $0.name == n } }, id: \.self) { n in
                            Button(n) { add(n) }
                        }
                    }
                    .fixedSize()
                    TextField("Or type its name", text: $form.typed, prompt: Text("Name as Jake shows it")).labelsHidden().onSubmit { add(form.typed) }
                    Button("Add") { add(form.typed) }.disabled(form.typed.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

            Section("What Driftline may press") {
                Toggle("Turn Auto on if it's off", isOn: $model.config.crafting.turnAutoOn)
                Text("Only for the first craft in the list: Auto follows one craft at a time.").font(.callout).foregroundStyle(.secondary)
                Toggle("Press Craft when everything is there", isOn: $model.config.crafting.craftWhenReady)
                Text("This uses up the ingredients.").font(.callout).foregroundStyle(.secondary)
            }

            Section("Route to Jake") {
                if let r = cfg.route {
                    Text("Your route: \(String(format: "%.1f", Double(r.durationMs) / 1000)) s.")
                } else if JakeRoute.builtIn != nil {
                    Text("Built-in route. Record your own only if it misses.").foregroundStyle(.secondary)
                } else {
                    Text("No route yet.").foregroundStyle(.secondary)
                }
                HStack {
                    if model.routeRecording {
                        Button("Stop (don't save)") { RouteRecording.shared.cancel(model: model) }
                    } else {
                        Button(cfg.route == nil ? "Record route" : "Record again") { RouteRecording.shared.start(model: model, target: .jake) }
                            .disabled(model.running)
                            .help("Walk with W A S D, Space and ← →. Stops by itself when Jake's “Talk” shows.")
                        if cfg.route != nil {
                            Button("Delete route", role: .destructive) { model.config.crafting.route = nil }
                        }
                    }
                }
                if let s = model.jakeRouteStatus { Text(s).font(.callout) }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(Theme.amber)
    }

    private func row(_ t: CraftTarget) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name)
                let recipe = cfg.last.first { $0.name == t.name }?.recipe
                Text(t.tab.rawValue + (recipe.map { " · \($0.filter(\.done).count) of \($0.count) ingredients done at the last check" } ?? ""))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if cfg.targets.first == t {
                Text("First").font(.caption).foregroundStyle(.secondary)
            } else {
                Button("Make first") {
                    model.config.crafting.targets.removeAll { $0 == t }
                    model.config.crafting.targets.insert(t, at: 0)
                }
                .controlSize(.small)
            }
            Button(role: .destructive) { remove(t) } label: { Image(systemName: "trash") }.help("Stop following \(t.name)")
        }
    }

    private func add(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !cfg.targets.contains(where: { $0.name == n }) else { return }
        model.config.crafting.targets.append(CraftTarget(name: n, tab: form.tab))
        form.typed = ""
    }

    private func remove(_ t: CraftTarget) {
        model.config.crafting.targets.removeAll { $0 == t }
        model.config.crafting.last.removeAll { $0.name == t.name }
    }
}
