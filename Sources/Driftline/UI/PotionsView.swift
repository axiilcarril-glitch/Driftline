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
                HStack(spacing: 6) {
                    Text("Biome now:")
                    if let b = model.currentBiome {
                        Image(systemName: BiomeStyle.symbol(b)).foregroundStyle(BiomeStyle.color(b))
                        Text(b.capitalized)
                    } else {
                        Text("not seen yet").foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
            }

            Section("Biomes") {
                // Each biome with its own icon and colour; its box fills with that colour (owner 2026-12-03).
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(PotionConfig.allBiomes, id: \.self) { b in
                        let on = model.config.potions.biomes.contains(b)
                        Toggle(isOn: biome(b)) {
                            HStack(spacing: 6) {
                                Image(systemName: BiomeStyle.symbol(b)).foregroundStyle(BiomeStyle.color(b)).frame(width: 18)
                                Text(b)
                            }
                        }
                        .toggleStyle(.tick(BiomeStyle.color(b)))
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(BiomeStyle.color(b).opacity(on ? 0.14 : 0.04), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(BiomeStyle.color(b).opacity(on ? 0.35 : 0.12), lineWidth: 0.8))
                    }
                }
            }

            section("Potions", PotionCatalog.potions)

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
                Picker(selection: pops(n)) {
                    ForEach(choices, id: \.self) { c in
                        Text(c == 0 ? "Off" : c == PotionConfig.max ? "Max" : "\(c) per biome").tag(c)
                    }
                } label: {
                    let used = (model.config.potions.pops[n] ?? 0) > 0
                    HStack(spacing: 8) {
                        Image(systemName: used ? "flask.fill" : "flask")
                            .foregroundStyle(used ? AppTab.potions.color : .secondary).frame(width: 16)
                        Text(n)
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
