import SwiftUI

/// What's being worked on, so users know it's planned (owner, 2026-12-01).
struct ComingSoonView: View {
    private struct Item: Identifiable {
        let name: String, symbol: String, detail: String
        var id: String { name }
    }

    private let items = [
        Item(name: "Auto Basic Blessing", symbol: "sparkles",
             detail: "Use your Basic Blessings automatically."),
        Item(name: "Auto Grail of Resonance", symbol: "trophy",
             detail: "Use the Grail of Resonance automatically."),
        Item(name: "Potion crafting", symbol: "hammer",
             detail: "Follow your potion crafts like the ones at Jake's."),
    ]

    var body: some View {
        Form {
            Section {
                Text("Work in progress: these features are planned for a future version of Driftline.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Coming soon") {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.symbol).font(.title3).frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(item.name).font(.headline)
                                Text("Soon").font(.caption).padding(.horizontal, 6).padding(.vertical, 1)
                                    .background(.tint.opacity(0.2), in: Capsule())
                            }
                            Text(item.detail).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
    }
}
