import Foundation

enum ExploitSupportPolicy {
    static let verifiedIOS17Range = "17.0–17.7.x"
    static let verifiedIOS18Range = "18.0–18.7.1"
    static let verifiedIOS26BadQueryRange = "26.0–26.6.1"
    static let verifiedIOS26WorseQueryRange = "26.7–26.7.2"
    static let verifiedIOS27Range = "27.0–27.3"

    static func supportsKernelExploit(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }

        if major == 17 {
            return minor <= 7
        }

        if major == 18 {
            return minor < 7 || (minor == 7 && patch <= 1)
        }

        return false
    }

    /// bad_query still works on the builds it was verified for; it is kept as
    /// the primary backend there because it also reaches System Data.
    static func supportsBadQuery(major: Int, minor: Int, patch: Int) -> Bool {
        guard major == 26, minor >= 0, patch >= 0 else { return false }
        return minor < 6 || (minor == 6 && patch <= 1)
    }

    /// worse_query targets iOS 26.7–26.7.3 and 27.0–27.3 beta 1. Apple closed
    /// the chain on 27.3 beta 2, so that patch level is build-gated below.
    static func supportsWorseQuery(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }
        if major == 26 {
            return minor == 7 && patch <= 3
        }
        if major == 27 {
            return minor <= 3
        }
        return false
    }

    /// 27.3 is build-gated: beta 1 (24C5037i) only. Apple closed the chain in
    /// beta 2, so the table is the source of truth for that version.
    static let experimentalIOS27Build = "24C5037i"

    static func isExperimental(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        major == 27 && minor == 3 && patch == 0 && build == experimentalIOS27Build
    }

    static func isSupported(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        if supportsKernelExploit(major: major, minor: minor, patch: patch) { return true }
        if supportsBadQuery(major: major, minor: minor, patch: patch) { return true }
        if supportsWorseQuery(major: major, minor: minor, patch: patch) { return true }
        return isExperimental(major: major, minor: minor, patch: patch, build: build)
    }
}