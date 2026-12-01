import Foundation

enum AppInfo {
    /// e.g. "0.1.0 · build 20261130.2031-28b961d"
    static var versionLabel: String {
        let i = Bundle.main.infoDictionary
        let v = i?["CFBundleShortVersionString"] as? String ?? "dev", b = i?["CFBundleVersion"] as? String ?? "dev"
        return "\(v) · build \(b)"
    }

    /// Set these to the GitHub repository before publishing.
    static let githubOwner = "axiilcarril-glitch"
    static let githubRepo = "Driftline"
    static var releasesURL: String { "https://github.com/\(githubOwner)/\(githubRepo)/releases" }
    static var latestReleaseAPI: String { "https://api.github.com/repos/\(githubOwner)/\(githubRepo)/releases/latest" }
}
