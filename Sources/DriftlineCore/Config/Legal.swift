public enum Legal {
    /// Bump when DISCLAIMER.md or TERMS.md change materially; users are asked to accept again.
    public static let termsVersion = 1

    public static let summary = """
    Driftline is an unofficial tool, not affiliated with Roblox Corporation or the developers of Sol's RNG.

    Using automation in Roblox may break Roblox's Terms of Use and the game's own rules. Your account could be warned, lose items, or be banned. Driftline only reads the screen and presses keys; that lowers the risk but does not remove it.

    Driftline is provided "as is", with no warranty. You are responsible for how you use it. If you are under the age of majority, ask a parent or guardian first.
    """
}

extension AppConfig {
    public var needsTermsAcceptance: Bool { acceptedTermsVersion < Legal.termsVersion }
}
