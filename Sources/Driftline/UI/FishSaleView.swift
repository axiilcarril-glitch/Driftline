import SwiftUI
import DriftlineCore

/// Selling to Captain Flarg: everything (default, owner 2026-12-03), or only the ticked fish, where a
/// fish is sold only when its species AND its mutation are both ticked (owner, 2026-12-01).
struct FishSaleView: View {
    @Bindable var model: AppModel
    private let columns = [GridItem(.adaptive(minimum: 190), alignment: .leading)]
    private let rarities: [FishRarity] = [.common, .uncommon, .rare, .legendary, .special, .junk]

    var body: some View {
        Form {
            Section {
                Toggle("Sell fish when the inventory is full", isOn: $model.config.fishSale.autoSell)
                Picker("What to sell", selection: $model.config.fishSale.sellEverything) {
                    Text("Everything").tag(true)
                    Text("Only ticked fish").tag(false)
                }
                .pickerStyle(.segmented)
                .disabled(!model.config.fishSale.autoSell)
                if !model.config.fishSale.autoSell {
                    Text("Off: fishing stops when the inventory is full.").font(.callout).foregroundStyle(.secondary)
                }
            }

            Section("Route to Captain Flarg") {
                if let r = model.config.fishSale.route {
                    Text("Your route: \(String(format: "%.1f", Double(r.durationMs) / 1000)) s.")
                } else if FlargRoute.builtIn != nil {
                    Text("Built-in route. Record your own only if it misses.").foregroundStyle(.secondary)
                } else {
                    Text("No route: Driftline searches for him.").foregroundStyle(.secondary)
                }
                HStack {
                    if model.routeRecording {
                        Button("Stop (don't save)") { RouteRecording.shared.cancel(model: model) }
                    } else {
                        Button(model.config.fishSale.route == nil ? "Record route" : "Record again") { RouteRecording.shared.start(model: model) }
                            .disabled(model.running)
                            .help("Walk with W A S D, Space and ← →. Stops by itself when “Talk” shows.")
                    }
                    if model.config.fishSale.route != nil, !model.routeRecording {
                        Button("Delete route", role: .destructive) { model.config.fishSale.route = nil }
                    }
                }
                if let s = model.routeStatus { Text(s).font(.callout) }
            }

            if !model.config.fishSale.sellEverything { lists }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder private var lists: some View {
            Section {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    Toggle("No mutation", isOn: mutation(FishSaleConfig.noMutation)).toggleStyle(.tick(AppTab.fishSale.tickColor))
                    ForEach(FishMutation.allCases, id: \.self) { m in
                        Toggle(isOn: mutation(m.rawValue)) {
                            Text("\(m.rawValue) ") + Text("\(m.biome) · ×\(m.multiplier.formatted())").foregroundStyle(.secondary)
                        }
                        .toggleStyle(.tick(AppTab.fishSale.tickColor))
                    }
                }
            } header: {
                header("Mutations", names: [FishSaleConfig.noMutation] + FishMutation.allCases.map(\.rawValue), set: \.sellMutations)
            }

            ForEach(rarities, id: \.self) { rarity in
                let fish = FishCatalog.fish(in: rarity)
                Section {
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                        ForEach(fish) { f in
                            Toggle(isOn: species(f.name)) {
                                if let b = f.biome { Text("\(f.name) ") + Text(b).foregroundStyle(.secondary) } else { Text(f.name) }
                            }
                            .toggleStyle(.tick(AppTab.fishSale.tickColor))
                        }
                    }
                } header: {
                    header(title(rarity), names: fish.map(\.name), set: \.sellFish)
                }
            }
    }

    private func title(_ r: FishRarity) -> String {
        switch r {
        case .special: "Pearls (rarity not announced yet)"
        case .junk: "Junk"
        default: "\(r.rawValue) · ×\(r.multiplier.map { $0.formatted() } ?? "?")"
        }
    }

    /// Section title with "Sell all" / "Keep all" for that group.
    private func header(_ title: String, names: [String], set: WritableKeyPath<FishSaleConfig, Set<String>>) -> some View {
        HStack {
            Text(title)
            Spacer()
            let selected = names.filter { model.config.fishSale[keyPath: set].contains($0) }.count
            Text("\(selected)/\(names.count) sold").font(.caption).foregroundStyle(.secondary)
            Button("Sell all") { model.config.fishSale[keyPath: set].formUnion(names) }.controlSize(.small)
            Button("Keep all") { model.config.fishSale[keyPath: set].subtract(names) }.controlSize(.small)
        }
    }

    private func species(_ name: String) -> Binding<Bool> { member(name, \.sellFish) }
    private func mutation(_ name: String) -> Binding<Bool> { member(name, \.sellMutations) }

    private func member(_ name: String, _ set: WritableKeyPath<FishSaleConfig, Set<String>>) -> Binding<Bool> {
        Binding(get: { model.config.fishSale[keyPath: set].contains(name) },
                set: { on in
                    if on { model.config.fishSale[keyPath: set].insert(name) } else { model.config.fishSale[keyPath: set].remove(name) }
                })
    }
}
