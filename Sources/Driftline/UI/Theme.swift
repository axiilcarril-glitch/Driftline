import SwiftUI
import DriftlineCore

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

// MARK: Colours, category icons and tick boxes (owner 2026-12-03: more colour, never loud)

extension BiomeStyle.Hue {
    /// Soft colours, readable in light and dark mode. Used on small icons and ticks only.
    var color: Color {
        switch self {
        case .blue: Color(red: 0.30, green: 0.56, blue: 0.86)
        case .teal: Color(red: 0.22, green: 0.64, blue: 0.62)
        case .green: Color(red: 0.36, green: 0.66, blue: 0.40)
        case .amber: Color(red: 0.85, green: 0.62, blue: 0.24)
        case .orange: Color(red: 0.87, green: 0.48, blue: 0.30)
        case .red: Color(red: 0.84, green: 0.36, blue: 0.36)
        case .pink: Color(red: 0.84, green: 0.42, blue: 0.60)
        case .purple: Color(red: 0.54, green: 0.48, blue: 0.86)
        case .grey: Color(red: 0.56, green: 0.57, blue: 0.60)
        }
    }
}

extension BiomeStyle {
    static func color(_ biome: String) -> Color { hue(biome).color }
}

/// A small rounded square in a colour with a white symbol, like System Settings' rows.
struct CategoryIcon: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.56, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

/// A rounded tick box that fills with its colour and shows a check mark when on.
struct TickStyle: ToggleStyle {
    var color: Color
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 7) {
                ZStack {
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .fill(configuration.isOn ? AnyShapeStyle(color.gradient) : AnyShapeStyle(.background.opacity(0.4)))
                    RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                        .strokeBorder(configuration.isOn ? Color.clear : Color.secondary.opacity(0.55), lineWidth: 1.2)
                    if configuration.isOn {
                        Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white)
                    }
                }
                .frame(width: 16, height: 16)
                configuration.label
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.snappy(duration: 0.15), value: configuration.isOn)
    }
}

extension ToggleStyle where Self == TickStyle {
    static func tick(_ color: Color) -> TickStyle { TickStyle(color: color) }
}
