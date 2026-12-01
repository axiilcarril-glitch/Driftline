import SwiftUI
import DriftlineCore

/// Biome potions (owner, 2026-12-01): when a ticked biome starts, Driftline leaves fishing, pops the
/// chosen potions, waits for the biome to end and fishes again on the same spot.
struct PotionsView: View {
    @Bindable var model: AppModel
    private let columns = [GridItem(.adaptive(minimum: 160), alignment: .leading)]
    private let choices = [0, 1, 2, 3, 4, 5, 10, 20, PotionConfig.max]

    var body: some View {
        Form {
            Section {
                ForEach(BiomeItemCatalog.items, id: \.self) { n in
                    Picker(n, selection: minutes(n)) {
                        ForEach(itemChoices(n), id: \.self) { m in
                            Text(m == 0 ? "Off" : "Every \(m) min").tag(m)
                        }
                    }
                }
                Text("Used like the potions (search, then Use), only while none of the biomes ticked below is on, to bring one. Never more often than the game allows (Strange Controller 20 min, Biome Randomizer 35 min).")
                    .font(.callout).foregroundStyle(.secondary)
            } header: {
                Text("Biome items")
            }

            Section {
                Toggle("Pop potions when one of these biomes starts", isOn: $model.config.potions.enabled)
                Text("Driftline leaves fishing, opens the inventory, searches each chosen potion and uses it (1 at a time) up to the number you chose — or until it no longer shows. When the biome ends, it fishes again on the same spot.")
                    .font(.callout).foregroundStyle(.secondary)
                Text("Biome now: \(model.currentBiome ?? "not seen yet")").font(.callout)
            }

            Section("Biomes") {
                LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
                    ForEach(PotionConfig.allBiomes, id: \.self) { b in
                        Toggle(b, isOn: biome(b)).toggleStyle(.checkbox)
                    }
                }
            }

            section("Your potions", PotionCatalog.owners)
            section("Other potions", PotionCatalog.others)

            Section("Try it") {
                HStack {
                    Button(model.potionTest ? "Popping…" : "Pop now") { model.testPotions() }
                        .disabled(model.running || model.potionTest)
                    Text("Uses the chosen potions once, right now, without waiting for a biome. Stop with your stop hotkey.")
                        .font(.callout).foregroundStyle(.secondary)
                }
                if let s = model.potionStatus { Text(s).font(.callout) }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func section(_ title: String, _ names: [String]) -> some View {
        Section {
            ForEach(names, id: \.self) { n in
                Picker(n, selection: pops(n)) {
                    ForEach(choices, id: \.self) { c in
                        Text(c == 0 ? "Off" : c == PotionConfig.max ? "Max" : "\(c) per biome").tag(c)
                    }
                }
            }
        } header: {
            HStack {
                Text(title)
                Spacer()
                Text("\(names.filter { (model.config.potions.pops[$0] ?? 0) > 0 }.count) used").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func pops(_ name: String) -> Binding<Int> {
        Binding(get: { model.config.potions.pops[name] ?? 0 },
                set: { model.config.potions.pops[name] = $0 == 0 ? nil : $0 })
    }

    private func itemChoices(_ name: String) -> [Int] {
        let cd = BiomeItemCatalog.cooldownMinutes[name] ?? 20
        return [0] + [cd, 25, 30, 40, 45, 60, 90, 120].filter { $0 >= cd }.reduce(into: [Int]()) { if !$0.contains($1) { $0.append($1) } }
    }

    private func minutes(_ name: String) -> Binding<Int> {
        Binding(get: { model.config.potions.itemMinutes[name] ?? 0 },
                set: { model.config.potions.itemMinutes[name] = $0 == 0 ? nil : $0 })
    }

    private func biome(_ b: String) -> Binding<Bool> {
        Binding(get: { model.config.potions.biomes.contains(b) },
                set: { on in
                    if on { model.config.potions.biomes.insert(b) } else { model.config.potions.biomes.remove(b) }
                })
    }
}
