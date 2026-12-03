import SwiftUI
import Combine
import DriftlineCore

final class WishForm: ObservableObject {
    @Published var name = MerchantCatalog.mari[0]
    @Published var custom = ""
    @Published var jesterName = MerchantCatalog.jesterBuy[0]
}

struct MerchantsView: View {
    @Bindable var model: AppModel
    @StateObject private var form = WishForm()

    var body: some View {
        Form {
            Section("Alerts") {
                Toggle("Alert me when Mari or Jester arrives (watches the chat, never touches it)", isOn: $model.config.merchants.alerts)
                if let m = model.lastMerchant { Text("Last seen: \(m)").font(.callout).foregroundStyle(.secondary) }
            }
            Section("Go to merchants") {
                Toggle("Teleport and buy (needs the Merchant Controller pass)", isOn: $model.config.merchants.goToMerchants)
                Toggle("Send a picture of the shop to Discord (webhooks with Merchants ticked)", isOn: $model.config.merchants.shopScreenshots)
                    .disabled(!model.config.merchants.goToMerchants)
                LabeledContent("Never go below (coins)") {
                    TextField("0", value: $model.config.merchants.minCoins, format: .number).frame(width: 120)
                }
                Stepper("Tries to walk back to fishing: \(model.config.merchants.returnResets)",
                        value: $model.config.merchants.returnResets, in: 5...40)
            }
            Section("Mari: what to buy (totals for one Start→Stop)") {
                wishRows(\.mariWishlist, price: nil)
                HStack {
                    Picker("Add", selection: $form.name) { ForEach(MerchantCatalog.mari, id: \.self) { Text($0) } }.frame(width: 260)
                    Button("Add") { add(form.name, to: \.mariWishlist) }
                }
                HStack {
                    TextField("Other item name (exactly as in the shop)", text: $form.custom)
                    Button("Add") { add(form.custom, to: \.mariWishlist); form.custom = "" }.disabled(form.custom.isEmpty)
                }
            }
            // Jester's shop (owner 2026-12-03), prices from the Sol's RNG wiki.
            Section("Jester: what to buy (totals for one Start→Stop)") {
                wishRows(\.jesterBuy, price: jesterPrice)
                HStack {
                    Picker("Add", selection: $form.jesterName) {
                        ForEach(MerchantCatalog.jesterShop, id: \.name) { i in Text("\(i.name) · \(i.price)").tag(i.name) }
                    }
                    .frame(width: 300)
                    Button("Add") { add(form.jesterName, to: \.jesterBuy) }
                }
                LabeledContent("Never go below (Dark Points)") {
                    TextField("0", value: $model.config.merchants.minDarkPoints, format: .number).frame(width: 120)
                }
                Text("Jester sells for Dark Points (P), which you get by exchanging biome items with him; the Oblivion Potion costs Void Coins. His stock is random each visit. Driftline saves this list now, but doesn't buy from Jester yet: it still only visits Mari.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Rin") {
                Label("Work in progress", systemImage: "hammer")
                    .foregroundStyle(.orange)
                Text("Rin works through a questline, so she needs her own system. Coming in a later version.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }

    private func jesterPrice(_ name: String) -> String? { MerchantCatalog.jesterShop.first { $0.name == name }?.price }

    /// One row per wanted item: Max or an amount, how many were bought, and a trash button.
    @ViewBuilder
    private func wishRows(_ list: WritableKeyPath<MerchantConfig, [WishItem]>, price: ((String) -> String?)?) -> some View {
        ForEach($model.config.merchants[dynamicMember: list]) { $item in
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                    if let p = price?(item.name) { Text(p).font(.caption).foregroundStyle(.secondary) }
                }
                .frame(width: 150, alignment: .leading)
                Toggle("Max", isOn: $item.max).toggleStyle(.tick(AppTab.merchants.tickColor))
                if !item.max {
                    Stepper("\(item.amount)", value: $item.amount, in: 1...999).frame(width: 110)
                }
                Text("bought: \(model.sessionBought[item.name, default: 0])").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    let name = item.name      // read before changing the list (same crash as webhooks)
                    model.config.merchants[keyPath: list].removeAll { $0.name == name }
                } label: { Image(systemName: "trash") }
            }
        }
    }

    private func add(_ name: String, to list: WritableKeyPath<MerchantConfig, [WishItem]>) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !model.config.merchants[keyPath: list].contains(where: { $0.name == n }) else { return }
        model.config.merchants[keyPath: list].append(WishItem(name: n, max: false, amount: 1))
    }
}
