import SwiftUI
import DriftlineCore

/// Local UI state without the @State macro (not shipped with Command Line Tools).
@MainActor
private final class CraftForm: ObservableObject {
    @Published var tab = CraftTab.gear
    @Published var typed = ""
}

/// Crafts to follow at Jake's and at the potion cauldron: what to craft, how often to check, the way there (owner 2026-12-15).
struct CraftingView: View {
    @Bindable var model: AppModel
    @StateObject private var form = CraftForm()

    private var cfg: CraftConfig { model.config.crafting }
    private var hereSeconds: Binding<Int> {
        Binding(get: { model.config.crafting.hereEverySeconds }, set: { model.config.crafting.hereEverySeconds = CraftConfig.hereSeconds($0) })
    }

    var body: some View {
        Form {
            Section("Craft here (no walking)") {
                Text("Stand at Jake or the potion cauldron, open the menu and choose a craft. Driftline presses Add Everything, then Craft, again and again until you stop it. It works even with Crafting off below.")
                    .font(.callout).foregroundStyle(.secondary)
                warning("Add Everything puts all the ingredients you have into the recipe on screen. The first time, the game asks you to confirm: answer it yourself and tick “Don't show this again for this item”.")
                HStack {
                    Text("Press Craft every")
                    TextField("10", value: hereSeconds, format: .number).labelsHidden().multilineTextAlignment(.trailing).frame(width: 60)
                    Stepper("seconds", value: hereSeconds, in: 5...900, step: 5)
                }
                Text("From 5 seconds to 900 (15 minutes): Roblox disconnects after 20 minutes without input.")
                    .font(.callout).foregroundStyle(.secondary)
                if !model.config.webhooks.contains(where: { $0.enabled && $0.crafting }) {
                    warning("To hear about each craft on Discord, tick Crafting on a webhook in Settings.")
                }
                if model.craftingHere {
                    Button("Stop") { model.stop() }
                } else {
                    Button("Start crafting here") { model.craftHere() }.disabled(model.busy || !model.robloxRunning)
                }
                if let status = model.craftHereStatus { Text(status).font(.callout) }
            }

            Section {
                Toggle("Crafting", isOn: $model.config.crafting.enabled).font(.headline)
                Text(cfg.enabled
                     ? "While the macro runs, Driftline goes to check your crafts, then comes back."
                     : "Off: Driftline never goes to Jake or the cauldron.")
                    .font(.callout).foregroundStyle(.secondary)
                Picker("Check every", selection: $model.config.crafting.everyMinutes) {
                    Text("30 minutes").tag(30)
                    Text("hour").tag(60)
                    Text("2 hours").tag(120)
                    Text("4 hours").tag(240)
                }
                .disabled(!cfg.enabled)
                if cfg.enabled {
                    if cfg.targets.isEmpty { warning("Choose a craft below.") }
                    ForEach(CraftStation.allCases.filter { !cfg.targets(at: $0).isEmpty && cfg.effectiveRoute(to: $0) == nil }, id: \.self) {
                        warning("Record the route to \($0.name) below.")
                    }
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
                    TextField("Or type its name", text: $form.typed, prompt: Text("Name as the game shows it")).labelsHidden().onSubmit { add(form.typed) }
                    Button("Add") { add(form.typed) }.disabled(form.typed.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .disabled(!cfg.enabled)

            Section("What Driftline may press") {
                Toggle("Turn Auto on if it's off", isOn: $model.config.crafting.turnAutoOn)
                Text("Only for the first craft in the list: Auto follows one craft at a time.").font(.callout).foregroundStyle(.secondary)
                Toggle("Press Craft when everything is there", isOn: $model.config.crafting.craftWhenReady)
                Text("This uses up the ingredients.").font(.callout).foregroundStyle(.secondary)
            }
            .disabled(!cfg.enabled)

            routeSection("Route to Jake", .jake, own: $model.config.crafting.route, status: model.jakeRouteStatus,
                         builtIn: JakeRoute.builtIn != nil, stops: "Jake's “Talk”")
            routeSection("Route to the potion cauldron", .cauldron, own: $model.config.crafting.cauldronRoute, status: model.cauldronRouteStatus,
                         builtIn: CauldronRoute.builtIn != nil, stops: "the cauldron's “Craft Potion”")
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func routeSection(_ title: String, _ target: RouteTarget, own: Binding<FlargRoute?>, status: String?,
                              builtIn: Bool, stops: String) -> some View {
        Section(title) {
            if let r = own.wrappedValue {
                Text("Your route: \(String(format: "%.1f", Double(r.durationMs) / 1000)) s.")
            } else {
                Text(builtIn ? "Built-in route. Record your own only if it misses." : "No route yet.").foregroundStyle(.secondary)
            }
            HStack {
                if model.routeRecording {
                    Button(model.routeTesting ? "Stop the test" : "Stop (don't save)") { RouteRecording.shared.cancel(model: model) }
                } else {
                    Button(own.wrappedValue == nil ? "Record route" : "Record again") { RouteRecording.shared.start(model: model, target: target) }
                        .disabled(model.busy)
                        .help("Walk with W A S D (Z Q S D on a French keyboard) or ↑ ↓, Space, and ← → to turn. Stops by itself when \(stops) shows.")
                    if own.wrappedValue != nil || builtIn {
                        Button("Test route") { RouteRecording.shared.test(target == .jake ? .jake : .cauldron, model: model) }
                            .disabled(model.busy || !model.robloxRunning)
                            .help("Walks there once, now, and says whether it arrives. Doesn't touch your crafts.")
                    }
                    if own.wrappedValue != nil { Button("Delete route", role: .destructive) { own.wrappedValue = nil } }
                }
            }
            if let status { Text(status).font(.callout) }
        }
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
