import Foundation

/// The auto-lock's "1 in N", typed by the player (owner 2026-12-02): "2500000", "2,500,000",
/// "1 in 99,999", "750k", "2.5M", "1b". Empty or 0 = off. nil = not a number.
public enum RarityInput {
    public static func parse(_ text: String) -> Int? {
        var s = text.lowercased().replacingOccurrences(of: " ", with: "")
        if s.hasPrefix("1in") { s.removeFirst(3) }
        if s.isEmpty { return 0 }
        let units: [Character: Double] = ["k": 1e3, "m": 1e6, "b": 1e9]
        var scale = 1.0
        if let last = s.last, let u = units[last] {
            scale = u
            s.removeLast()
            s = s.replacingOccurrences(of: ",", with: ".")    // "1,5m"
            guard s.filter({ $0 == "." }).count <= 1 else { return nil }
        } else {
            s = s.filter { $0 != "," && $0 != "." }            // grouping only
        }
        guard !s.isEmpty, s.allSatisfy({ $0.isNumber || $0 == "." }), let v = Double(s) else { return nil }
        let n = (v * scale).rounded()
        guard n >= 0, n <= Double(Int.max / 2) else { return nil }
        return Int(n)
    }

    public static func format(_ n: Int) -> String {
        guard n > 0 else { return "" }
        let f = NumberFormatter(); f.numberStyle = .decimal; f.locale = Locale(identifier: "en_US")
        return f.string(from: NSNumber(value: n)) ?? String(n)
    }
}
