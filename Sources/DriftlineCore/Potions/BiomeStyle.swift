/// Each biome's icon (an SF Symbol) and soft colour in the app (owner 2026-12-03).
public enum BiomeStyle {
    public enum Hue: Sendable { case blue, teal, green, amber, orange, red, pink, purple, grey }

    public static let unknownSymbol = "circle.dashed"

    private static let styles: [String: (String, Hue)] = [
        "glitched": ("bolt.horizontal", .green),
        "dreamspace": ("sparkles", .pink),
        "radiantforest": ("leaf", .green),
        "cyberspace": ("cpu", .blue),
        "starfall": ("moon.stars", .purple),
        "null": ("circle.slash", .teal),
        "corruption": ("allergens", .purple),
        "hell": ("flame", .red),
        "heaven": ("sun.max", .amber),
        "sandstorm": ("hurricane", .orange),
        "rainy": ("cloud.rain", .blue),
        "snowy": ("snowflake", .teal),
        "windy": ("wind", .teal),
    ]

    private static func key(_ biome: String) -> String { biome.lowercased().filter { $0.isLetter } }
    public static func symbol(_ biome: String) -> String { styles[key(biome)]?.0 ?? unknownSymbol }
    public static func hue(_ biome: String) -> Hue { styles[key(biome)]?.1 ?? .grey }
}
