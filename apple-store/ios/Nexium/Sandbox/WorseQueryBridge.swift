import Foundation

/// Low-level surface over the vendored worse_query escape.
///
/// worse_query (Taj C / forcequitOS, GPL-3.0-or-later) resolves the App Group
/// container bookmark, swaps `Library/Caches` for a controlled pointer and asks
/// `container_query` for paths the sandbox would otherwise refuse. The returned
/// `sandbox_extension_consume` token is the grant; every call after that is
/// ordinary POSIX through `SandboxFS`.
///
/// It needs the App Group entitlement and iOS 26.7 – 27.3. Everything else is
/// handled by `SandboxAccess`, which picks the chain for the running build.
enum WorseQueryEscape {
    static var appGroup: String? {
        guard let raw = worse_query_app_group() else { return nil }
        return raw as String
    }

    static var available: Bool {
        worse_query_available()
    }

    static func osSupported(major: Int, minor: Int, patch: Int) -> Bool {
        ExploitSupportPolicy.supportsWorseQuery(
            major: major,
            minor: minor,
            patch: patch,
            build: ExploitSupportPolicy.osBuild
        )
    }

    static func recover() -> Bool {
        worse_query_recover()
    }

    /// Container path → bundle identifier.
    static func pathIdentifiers() -> [String: String] {
        guard available else { return [:] }
        return worse_query_path_identifiers() as? [String: String] ?? [:]
    }

    /// Bundle identifier → container path.
    static func identifierPaths() -> [String: String] {
        guard available else { return [:] }
        return worse_query_identifier_paths() as? [String: String] ?? [:]
    }
}
