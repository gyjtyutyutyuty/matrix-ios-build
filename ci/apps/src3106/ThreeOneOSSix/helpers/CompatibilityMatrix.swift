import Foundation

/// One row of the compatibility table the GUI renders.
///
/// The row never decides support on its own: `covers(...)` delegates to
/// `ExploitSupportPolicy`, so a change to a version boundary in the policy
/// moves the GUI with it. `majors` and `minors` only split the policy's answer
/// into the rows a user reads (26.0–26.6.1 vs 26.7–26.7.2, 27.0–27.2 vs the
/// build-gated 27.3) — they can narrow a row, never widen one.
struct CompatibilityRange: Identifiable, Equatable {
    enum Backend: String {
        case kernel
        case badQuery = "bad_query"
        case worseQuery = "worse_query"
    }

    let id: String
    let osLabel: String
    let range: String
    let backend: Backend
    let majors: [Int]
    let minors: ClosedRange<Int>
    /// Localization key for the row's caveat, if it has one.
    let noteKey: String?

    func covers(
        major: Int,
        minor: Int,
        patch: Int,
        build: String,
        isA10: Bool = false
    ) -> Bool {
        guard majors.contains(major), minors.contains(minor) else { return false }
        switch backend {
        case .kernel:
            return ExploitSupportPolicy.supportsKernelExploit(
                major: major, minor: minor, patch: patch, isA10: isA10
            )
        case .badQuery:
            return ExploitSupportPolicy.supportsBadQuery(
                major: major, minor: minor, patch: patch
            )
        case .worseQuery:
            return ExploitSupportPolicy.supportsWorseQuery(
                major: major, minor: minor, patch: patch, build: build
            )
        }
    }
}

/// The single table behind the Settings summary, the Compatibility screen and
/// onboarding. Values come from `ExploitSupportPolicy` so the strings a user
/// reads cannot drift from the boundaries the exploit enforces.
enum CompatibilityMatrix {
    static let rows: [CompatibilityRange] = [
        CompatibilityRange(
            id: "ios17",
            osLabel: "iOS 17",
            range: ExploitSupportPolicy.verifiedIOS17Range,
            backend: .kernel,
            majors: [17],
            minors: 0...7,
            noteKey: "compat.note.a10"
        ),
        CompatibilityRange(
            id: "ios18",
            osLabel: "iOS 18",
            range: ExploitSupportPolicy.verifiedIOS18Range,
            backend: .kernel,
            majors: [18],
            minors: 0...7,
            noteKey: "compat.note.ios18"
        ),
        CompatibilityRange(
            id: "ios26-bad-query",
            osLabel: "iOS 26",
            range: ExploitSupportPolicy.verifiedIOS26BadQueryRange,
            backend: .badQuery,
            majors: [26],
            minors: 0...6,
            noteKey: "compat.note.bad_query"
        ),
        CompatibilityRange(
            id: "ios26-worse-query",
            osLabel: "iOS 26.7",
            range: ExploitSupportPolicy.verifiedIOS26WorseQueryRange,
            backend: .worseQuery,
            majors: [26],
            minors: 7...7,
            noteKey: "compat.note.worse_query"
        ),
        CompatibilityRange(
            id: "ios27",
            osLabel: "iOS 27",
            range: ExploitSupportPolicy.verifiedIOS27Range,
            backend: .worseQuery,
            majors: [27],
            minors: 0...2,
            noteKey: "compat.note.worse_query"
        ),
        CompatibilityRange(
            id: "ios27-build-gated",
            osLabel: "iOS 27.3",
            range: "\(ExploitSupportPolicy.verifiedIOS27BuildGatedRange) · "
                + ExploitSupportPolicy.verifiedIOS27Builds.joined(separator: ", "),
            backend: .worseQuery,
            majors: [27],
            minors: 3...3,
            noteKey: "compat.note.build_gated"
        ),
    ]

    /// The row that admits the running device, or nil when none does.
    static func row(
        major: Int,
        minor: Int,
        patch: Int,
        build: String,
        isA10: Bool = false
    ) -> CompatibilityRange? {
        rows.first {
            $0.covers(
                major: major, minor: minor, patch: patch, build: build, isA10: isA10
            )
        }
    }
}
