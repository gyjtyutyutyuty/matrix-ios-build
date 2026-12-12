import Foundation

/// Routes a reverse engineer is meant to find first.
///
/// These literals are deliberately plain. They mirror the shape of the real
/// API, answer with well formed JSON and hand out a token signed by a decoy
/// key that the app's pinned verification key rejects. A client built against
/// them looks functional and is worthless, and every hit tells the server that
/// someone is probing a dumped or hand-patched build.
enum Curtain {
    /// Decoy 1: looks like the activation endpoint.
    static let license = "/api/v1/license"

    /// Decoy 2: looks like the player endpoint.
    static let player = "/api/v1/player"

    /// Status ping so the decoy surface looks like the app's primary API.
    static let status = "/api/v1/status"

    static func isDecoy(_ path: String) -> Bool {
        path.hasPrefix("/api/v1/")
    }
}
