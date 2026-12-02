/// Roblox's own menu (Escape): People / Settings / Report / Help tabs, "Unmute All", and the
/// "Reset Character", "Leave", "Resume" buttons. Left open, keys meant for the game press its buttons
/// (owner 2026-12-02 13:48: Space on "Unmute All").
public enum RobloxMenu {
    static func fold(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "o", with: "a").filter { $0.isLetter } }

    public static func isOpen(_ boxes: [TextBox]) -> Bool {
        let words = boxes.map { fold($0.text) }
        if words.contains(where: { $0.contains("respawnyaurcharacter") }) { return false }   // the respawn prompt
        // Strong signs: only the menu shows these as whole boxes.
        let strong = words.filter { w in
            w.hasPrefix("resetcharac") || w == "resume" || w == "resumeesc" || w.hasPrefix("unmuteall")
        }.count
        let tabs = words.filter { ["people", "settings", "report", "help", "record", "leave", "leavel", "captures"].contains($0) }.count
        return strong >= 2 || (strong >= 1 && tabs >= 1)
    }
}
