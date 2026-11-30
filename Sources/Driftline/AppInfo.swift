enum AppInfo {
    /// Set these to the GitHub repository before publishing.
    static let githubOwner = "OWNER"
    static let githubRepo = "Driftline"
    static var releasesURL: String { "https://github.com/\(githubOwner)/\(githubRepo)/releases" }
    static var latestReleaseAPI: String { "https://api.github.com/repos/\(githubOwner)/\(githubRepo)/releases/latest" }
}
