import SwiftUI
import Combine
import DriftlineCore

final class WishForm: ObservableObject {
    @Published var name = MerchantCatalog.mari[0]
    @Published var custom = ""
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
                ForEach($model.config.merchants.mariWishlist) { $item in
                    HStack {
                        Text(item.name).frame(width: 150, alignment: .leading)
                        Toggle("Max", isOn: $item.max).toggleStyle(.tick(AppTab.merchants.tickColor))
                        if !item.max {
                            Stepper("\(item.amount)", value: $item.amount, in: 1...999).frame(width: 110)
                        }
                        Text("bought: \(model.sessionBought[item.name, default: 0])").font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button(role: .destructive) {
                            let name = item.name      // read before changing the list (same crash as webhooks)
                            model.config.merchants.mariWishlist.removeAll { $0.name == name }
                        } label: { Image(systemName: "trash") }
                    }
                }
                HStack {
                    Picker("Add", selection: $form.name) { ForEach(MerchantCatalog.mari, id: \.self) { Text($0) } }.frame(width: 260)
                    Button("Add") { add(form.name) }
                }
                HStack {
                    TextField("Other item name (exactly as in the shop)", text: $form.custom)
                    Button("Add") { add(form.custom); form.custom = "" }.disabled(form.custom.isEmpty)
                }
            }
            Section("Jester") {
                LabeledContent("Never go below (Dark Points)") {
                    TextField("0", value: $model.config.merchants.minDarkPoints, format: .number).frame(width: 120)
                }
                Text("Buying from and selling to Jester come once his shop and Exchange screens are recorded. Arrival alerts already work; this limit is saved now.")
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

    private func add(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !model.config.merchants.mariWishlist.contains(where: { $0.name == n }) else { return }
        model.config.merchants.mariWishlist.append(WishItem(name: n, max: false, amount: 1))
    }
}
