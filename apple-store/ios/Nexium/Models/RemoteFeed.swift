import Foundation

/// Live content pushed from the edge.
///
/// Signed with the license key and verified against the pinned public key, so
/// a modified response or a captured one cannot be replayed once `revision`
/// moves. Every section is optional: absent means "keep the shipped copy".
struct RemoteFeed: Decodable {
    struct Notice: Decodable {
        let text: String
        let kind: String?
        let until: Int64?
    }

    let revision: Int
    let updated: Int64?
    let minBuild: String?
    let killSwitch: Bool?
    let notice: Notice?
    let news: [NewsItem]?
    let store: [StoreProduct]?
    let tutorials: [Tutorial]?
    let socials: [SocialLink]?
    let patches: [AimPatch]?

    var noticeIsLive: Bool {
        guard let notice, !notice.text.isEmpty else { return false }
        guard let until = notice.until, until > 0 else { return true }
        return until > Int64(Date().timeIntervalSince1970)
    }
}

extension BuildInfo {
    /// Numeric dotted comparison: "2.0.10" > "2.0.9".
    static func isBehind(_ version: String, minBuild: String?) -> Bool {
        guard let minBuild, !minBuild.isEmpty else { return false }
        let current = version.split(separator: "(").first.map(String.init) ?? version
        let left = current.split(separator: ".").map { Int($0) ?? 0 }
        let right = minBuild.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(left.count, right.count)
        for index in 0..<count {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a < b { return true }
            if a > b { return false }
        }
        return false
    }
}
