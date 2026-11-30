import Foundation

public enum Version {
    /// Compares dotted numeric versions ("0.10.0" > "0.9.9"); a leading "v" is ignored.
    public static func isNewer(_ a: String, than b: String) -> Bool {
        func parts(_ s: String) -> [Int] { (s.hasPrefix("v") ? String(s.dropFirst()) : s).split(separator: ".").map { Int($0) ?? 0 } }
        let pa = parts(a), pb = parts(b)
        for i in 0..<max(pa.count, pb.count) {
            let x = i < pa.count ? pa[i] : 0, y = i < pb.count ? pb[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}

/// The latest GitHub release, accepted only if its zip comes from this app's own repository.
public struct ReleaseInfo: Equatable, Sendable {
    public let version: String
    public let zipURL: URL
    public let notes: String

    public static func parse(_ data: Data, owner: String, repo: String) -> ReleaseInfo? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = obj["tag_name"] as? String,
              let assets = obj["assets"] as? [[String: Any]] else { return nil }
        let prefix = "https://github.com/\(owner)/\(repo)/releases/download/"
        let zip = assets.lazy
            .compactMap { $0["browser_download_url"] as? String }
            .first { $0.hasPrefix(prefix) && $0.hasSuffix(".zip") }
        guard let zip, let url = URL(string: zip) else { return nil }
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return ReleaseInfo(version: version, zipURL: url, notes: obj["body"] as? String ?? "")
    }
}
