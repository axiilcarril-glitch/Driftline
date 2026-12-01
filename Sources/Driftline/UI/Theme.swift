import SwiftUI

/// Driftline's look: Liquid Glass surfaces, muted blue-grey accents, nothing vibrant.
enum Theme {
    /// Soft slate blue used for accents and the running state.
    static let tint = Color(red: 0.45, green: 0.56, blue: 0.66)
    static let calm = Color(red: 0.55, green: 0.66, blue: 0.62)    // running / OK
    static let amber = Color(red: 0.78, green: 0.66, blue: 0.45)   // paused / attention
    static let radius: CGFloat = 18
}

extension View {
    /// A Liquid Glass card (macOS 26+), frosted material on older systems.
    @ViewBuilder
    func glassCard(padding: CGFloat = 14) -> some View {
        if #available(macOS 26.0, *) {
            self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular, in: .rect(cornerRadius: Theme.radius))
        } else {
            self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
        }
    }

    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent { self.buttonStyle(.glassProminent) } else { self.buttonStyle(.glass) }
        } else {
            if prominent { self.buttonStyle(.borderedProminent) } else { self.buttonStyle(.bordered) }
        }
    }

    /// Translucent window background where the system supports it.
    @ViewBuilder
    func translucentWindow() -> some View {
        if #available(macOS 15.0, *) {
            self.containerBackground(.ultraThinMaterial, for: .window)
        } else {
            self.background(.ultraThinMaterial)
        }
    }
}

/// Small label + value block used in the header.
struct Metric: View {
    let title: String
    let value: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.medium)).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
