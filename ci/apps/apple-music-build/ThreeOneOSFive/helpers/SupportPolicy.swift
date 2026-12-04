import Foundation

/// Which access chain runs on which iOS build.
///
/// - `kernel`: kexploit_opa334 + sandbox_escape, iOS 17 and 18.0-18.7.1.
/// - `bad_query`: sandbox grants on iOS 26.0-26.6.x.
/// - `worse_query`: sandbox escape on iOS 26.7-26.7.3 and 27.0-27.3.
///
/// The verified build list is the allowlist the compatibility screen shows.
/// Runtime routing is range-based so a point release does not brick the app,
/// while an unknown major stays refused.
enum ExploitSupportPolicy {
    struct VerifiedVersion: Identifiable {
        let major: Int
        let minor: Int
        let patch: Int
        let builds: [String]

        init(_ major: Int, _ minor: Int, _ patch: Int = 0, builds: [String]) {
            self.major = major
            self.minor = minor
            self.patch = patch
            self.builds = builds
        }

        var id: String { "\(major).\(minor).\(patch)" }
        var version: String {
            patch == 0 ? "\(major).\(minor)" : "\(major).\(minor).\(patch)"
        }
    }

    static let supportedMajorVersions = [17, 18, 26, 27]

    // Labels used by onboarding and settings.
    static let verifiedIOS17Range = "17.0–17.7.x · kernel"
    static let verifiedIOS18Range = "18.0–18.7.1 · kernel"
    static let verifiedIOS26Range = "26.0–26.6.1 bad_query · 26.7–26.7.3 worse_query"
    static let verifiedIOS27Range = "27.0–27.3.x · worse_query"
    // Informational metadata mirrored from the upstream project registry.
    static let allowlistIOS26Range = "26.0–26.6.1 bad_query, 26.7–26.7.3 worse_query"
    static let allowlistIOS27Range = "27.0–27.3.x worse_query"
    static let allowlistIOS27BetaBuilds: [(label: String, build: String)] = [
        ("Developer Beta 1", "24A5355q"),
        ("Developer Beta 2", "24A5370h"),
        ("Developer Beta 3 / Public Beta 1", "24A5380h"),
        ("Developer Beta 4 / Public Beta 2", "24A5390f"),
        ("Developer Beta 5", "24A5408d"),
        ("Developer Beta 6", "24A5418b"),
        ("Developer Beta 7", "24A5424a"),
        ("Developer Beta 8", "24A5430a")
    ]

    static let verifiedIOS27BetaBuilds: [(beta: Int, build: String)] = [
        (1, "24A5355q"),
        (2, "24A5370h"),
        (3, "24A5380h"),
        (4, "24A5390f"),
        (5, "24A5408d"),
        (6, "24A5418b"),
        (7, "24A5424a"),
        (8, "24A5430a")
    ]

    static let experimentalIOS27Build = "24C5037i"

    static func iOS27BetaNumber(for build: String) -> Int? {
        verifiedIOS27BetaBuilds.first { $0.build == build }?.beta
    }

    static let verifiedVersions: [VerifiedVersion] = [
        .init(17, 0, builds: ["21A301", "21A326", "21A327", "21A329", "21A331"]),
        .init(17, 0, 1, builds: ["21A340"]),
        .init(17, 0, 2, builds: ["21A350", "21A351"]),
        .init(17, 0, 3, builds: ["21A360"]),
        .init(17, 1, builds: ["21B74", "21B80"]),
        .init(17, 1, 1, builds: ["21B91"]),
        .init(17, 1, 2, builds: ["21B101"]),
        .init(17, 2, builds: ["21C62"]),
        .init(17, 2, 1, builds: ["21C66"]),
        .init(17, 3, builds: ["21D50"]),
        .init(17, 3, 1, builds: ["21D61"]),
        .init(17, 4, builds: ["21E219"]),
        .init(17, 4, 1, builds: ["21E236", "21E237"]),
        .init(17, 5, builds: ["21F79"]),
        .init(17, 5, 1, builds: ["21F90"]),
        .init(17, 5, 2, builds: ["21F101"]),
        .init(17, 6, builds: ["21G80"]),
        .init(17, 6, 1, builds: ["21G93", "21G101"]),
        .init(17, 7, builds: ["21H15", "21H16"]),
        .init(17, 7, 1, builds: ["21H216"]),
        .init(17, 7, 2, builds: ["21H221"]),
        .init(17, 7, 3, builds: ["21H312"]),

        .init(18, 0, builds: ["22A3351", "22A3354"]),
        .init(18, 0, 1, builds: ["22A3370"]),
        .init(18, 1, builds: ["22B83"]),
        .init(18, 1, 1, builds: ["22B91"]),
        .init(18, 2, builds: ["22C152", "22C154"]),
        .init(18, 2, 1, builds: ["22C161"]),
        .init(18, 3, builds: ["22D63", "22D64", "22D8063"]),
        .init(18, 3, 1, builds: ["22D72", "22D8075"]),
        .init(18, 3, 2, builds: ["22D82", "22D8082"]),
        .init(18, 4, builds: ["22E240"]),
        .init(18, 4, 1, builds: ["22E252"]),
        .init(18, 5, builds: ["22F76"]),
        .init(18, 6, builds: ["22G86"]),
        .init(18, 6, 1, builds: ["22G90"]),
        .init(18, 6, 2, builds: ["22G100"]),
        .init(18, 7, builds: ["22H20"]),
        .init(18, 7, 1, builds: ["22H31"]),
        .init(18, 7, 2, builds: ["22H124"]),
        .init(18, 7, 3, builds: ["22H217"]),
        .init(18, 7, 4, builds: ["22H218"]),
        .init(18, 7, 5, builds: ["22H311"]),
        .init(18, 7, 6, builds: ["22H320"]),
        .init(18, 7, 7, builds: ["22H333", "22H340"]),
        .init(18, 7, 8, builds: ["22H351", "22H352"]),
        .init(18, 7, 9, builds: ["22H355"]),
        .init(18, 7, 10, builds: ["22H374"]),
        .init(18, 7, 11, builds: ["22H384"]),
        .init(18, 7, 12, builds: ["22H390"]),

        .init(26, 0, builds: ["23A256", "23A258", "23A330", "23A341", "23A345"]),
        .init(26, 0, 1, builds: ["23A355", "23A357", "23A365"]),
        .init(26, 1, builds: ["23B85"]),
        .init(26, 2, builds: ["23C55"]),
        .init(26, 2, 1, builds: ["23C71"]),
        .init(26, 3, builds: ["23D127", "23D90", "23D8128"]),
        .init(26, 3, 1, builds: ["23D8133"]),
        .init(26, 4, builds: ["23E246"]),
        .init(26, 4, 1, builds: ["23E254"]),
        .init(26, 4, 2, builds: ["23E261"]),
        .init(26, 5, builds: ["23F77"]),
        .init(26, 5, 1, builds: ["23F81"]),
        .init(26, 5, 2, builds: ["23F84"]),
        .init(26, 6, builds: ["23G71"]),
        .init(26, 6, 1, builds: ["23G80", "23G83"]),
        .init(26, 6, 2, builds: ["23G90"]),
        .init(26, 7, builds: ["23H20", "23H24"]),
        .init(26, 7, 1, builds: ["23H30"]),
        .init(26, 7, 2, builds: ["23H128"]),
        .init(26, 7, 3, builds: ["23H131"]),

        .init(27, 0, builds: verifiedIOS27BetaBuilds.map { $0.build } + [
            "24A343", "24A349", "24A388", "24A391", "24A400",
            "24A425", "24A427", "24A435", "24A437", "24A8428"
        ]),
        .init(27, 0, 1, builds: ["24A445", "24A446"]),
        .init(27, 1, builds: ["24A94229", "24A94232", "24A94425"]),
        .init(27, 2, builds: [
            "24B115", "24B119", "24B120", "24B5084k",
            "24B5089g", "24B5099f", "24B5110a", "24B91020"
        ]),
        .init(27, 2, 1, builds: ["24B156", "24B91034"]),
        .init(27, 3, builds: [experimentalIOS27Build])
    ]

    static func buildCount(forMajor major: Int) -> Int {
        verifiedVersions
            .filter { $0.major == major }
            .reduce(0) { $0 + $1.builds.count }
    }

    static func isVerifiedBuild(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        verifiedVersions.contains {
            $0.major == major && $0.minor == minor && $0.patch == patch && $0.builds.contains(build)
        }
    }

    /// The kernel chain covers 17 through 18.7.1. 18.7.2 moved past the
    /// kexploit_opa334 offsets, so it is deliberately not supported here:
    /// this app has no pairing-tunnel fallback.
    static func supportsKernelExploit(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }
        if major == 17 { return minor <= 7 }
        if major == 18 { return minor < 7 || (minor == 7 && patch <= 1) }
        return false
    }

    /// bad_query reaches app containers on the whole 26.0-26.6 line,
    /// including 26.6.2 which the first policy cut off.
    static func supportsBadQuery(major: Int, minor: Int, patch: Int) -> Bool {
        guard major == 26, minor >= 0, patch >= 0 else { return false }
        return minor <= 6
    }

    /// worse_query covers 26.7-26.7.3 and every 27.0-27.3 build.
    static func supportsWorseQuery(major: Int, minor: Int, patch: Int) -> Bool {
        guard minor >= 0, patch >= 0 else { return false }
        if major == 26 { return minor == 7 && patch <= 3 }
        if major == 27 { return minor <= 3 }
        return false
    }

    static func isExperimental(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        major == 27 && minor == 3 && patch == 0 && build == experimentalIOS27Build
    }

    static func backendName(major: Int, minor: Int, patch: Int) -> String {
        if supportsKernelExploit(major: major, minor: minor, patch: patch) { return "kernel" }
        if supportsWorseQuery(major: major, minor: minor, patch: patch) { return "worse_query" }
        if supportsBadQuery(major: major, minor: minor, patch: patch) { return "bad_query" }
        return "unsupported"
    }

    static func isSupported(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        if supportsKernelExploit(major: major, minor: minor, patch: patch) { return true }
        if supportsBadQuery(major: major, minor: minor, patch: patch) { return true }
        if supportsWorseQuery(major: major, minor: minor, patch: patch) { return true }
        if isExperimental(major: major, minor: minor, patch: patch, build: build) { return true }
        // An exact build still counts when a range rule was tightened later.
        return isVerifiedBuild(major: major, minor: minor, patch: patch, build: build)
            && backendName(major: major, minor: minor, patch: patch) != "unsupported"
    }

    /// Legacy name kept for the status card: true when any access chain
    /// applies, not only the kernel one.
    static func isKernelExploitSupported(major: Int, minor: Int, patch: Int, build: String) -> Bool {
        guard isSupported(major: major, minor: minor, patch: patch, build: build) else { return false }
        return backendName(major: major, minor: minor, patch: patch) != "unsupported"
    }
}
