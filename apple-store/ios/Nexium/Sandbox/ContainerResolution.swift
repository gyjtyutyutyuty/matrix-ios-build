import Foundation

/// Which out-of-sandbox route the build claims for this OS.
enum EscapeCapability: Equatable {
    case none
    case worseQuery
    case hotd0g

    var isAvailable: Bool {
        switch self {
        case .worseQuery: return WorseQueryEscape.available
        case .hotd0g: return true
        case .none: return false
        }
    }

    var label: String {
        switch self {
        case .worseQuery: return "worse_query · iOS 17 – 27.x"
        case .hotd0g: return "hotd0g · iOS 15 – 27.3"
        case .none: return "sin ruta"
        }
    }

    /// worse_query needs iOS 17+ and a signed App Group; it is the route we
    /// always try first. hotd0g remains the fallback for older builds.
    static func forVersion(major: Int, minor: Int, patch: Int) -> EscapeCapability {
        if WorseQueryEscape.osSupported(major: major, minor: minor, patch: patch),
           WorseQueryEscape.available {
            return .worseQuery
        }
        if major >= 15, !(major == 27 && minor > 3), major <= 27 {
            return .hotd0g
        }
        return .none
    }
}

/// Reads the container identity plist without touching anything else.
enum ContainerMetadata {
    static let fileName = ".com.apple.mobile_container_manager.metadata.plist"

    static func identifier(from data: Data) -> String? {
        guard
            let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
            let dictionary = object as? [String: Any]
        else {
            return nil
        }
        return dictionary["MCMMetadataIdentifier"] as? String
    }

    static func isMatch(_ identifier: String, bundles: [String]) -> Bool {
        let value = identifier.lowercased()
        return bundles.contains { value == $0.lowercased() }
    }
}

struct AppContainerMatch {
    let path: String
    let identifier: String
    let evidence: String
}

/// Walks the app containers after worse_query (or hotd0g) granted the parent,
/// matching by container identity, never by directory order.
enum AppContainerLocator {
    static let containerRoot = "/private/var/mobile/Containers"
    static let applicationRoot = "/private/var/mobile/Containers/Data/Application"

    static func locate(bundles: [String]) -> AppContainerMatch? {
        guard !bundles.isEmpty else { return nil }
        let map = WorseQueryEscape.identifierPaths()
        for bundle in bundles {
            if let path = map[bundle], WorseQueryEscape.exists(path) {
                return AppContainerMatch(path: path, identifier: bundle, evidence: "worse_query")
            }
        }
        return walk { ContainerMetadata.isMatch($0, bundles: bundles) }
    }

    /// Loader identifiers vary by fork, so the loader is matched by fragment
    /// while the game is matched exactly.
    static func locateContaining(_ fragments: [String]) -> AppContainerMatch? {
        let needles = fragments.map { $0.lowercased() }
        guard !needles.isEmpty else { return nil }

        let identifiers = WorseQueryEscape.pathIdentifiers()
        for (path, identifier) in identifiers {
            let value = identifier.lowercased()
            if needles.contains(where: { value.contains($0) }), WorseQueryEscape.exists(path) {
                return AppContainerMatch(path: path, identifier: identifier, evidence: "worse_query")
            }
        }
        return walk { identifier in
            let value = identifier.lowercased()
            return needles.contains { value.contains($0) }
        }
    }

    private static func walk(_ accept: (String) -> Bool) -> AppContainerMatch? {
        let useWorseQuery = WorseQueryEscape.available
        if useWorseQuery {
            _ = WorseQueryEscape.grant(containerRoot)
        } else {
            _ = Hotd0gEscape.grant(containerRoot)
        }

        let listing: [(path: String, isDirectory: Bool)]
        if useWorseQuery {
            listing = WorseQueryEscape.list(applicationRoot).map { ($0.path, $0.isDirectory) }
        } else {
            listing = Hotd0gEscape.list(applicationRoot).map { ($0.path, $0.isDirectory) }
        }
        guard !listing.isEmpty else { return nil }

        for entry in listing where entry.isDirectory {
            let metadata = entry.path + "/" + ContainerMetadata.fileName
            let data: Data?
            if useWorseQuery {
                data = WorseQueryEscape.read(metadata, limit: 64 * 1024)
            } else {
                data = Hotd0gEscape.read(metadata, limit: 64 * 1024)
            }
            guard let data, let identifier = ContainerMetadata.identifier(from: data) else {
                continue
            }
            if accept(identifier) {
                return AppContainerMatch(
                    path: entry.path,
                    identifier: identifier,
                    evidence: useWorseQuery ? "worse_query" : "hotd0g"
                )
            }
        }
        return nil
    }
}

/// Ordered destinations for a verified package.
///
/// The loader inbox wins: it is the folder every TryStore fork scans. The
/// mobile Documents folder is the Files-visible fallback, and the game's own
/// Documents is the last resort for a loader that watches the target.
enum DeliveryPlan {
    static func candidates(tryStoreContainer: String?, targetContainer: String?) -> [String] {
        var paths: [String] = []
        if let tryStoreContainer, !tryStoreContainer.isEmpty {
            paths.append(tryStoreContainer + "/Documents/Inbox")
        }
        paths.append("/private/var/mobile/Documents/TryStore")
        if let targetContainer, !targetContainer.isEmpty {
            paths.append(targetContainer + "/Documents/TryStore")
        }
        return paths
    }
}

/// Which containers a patch may land in. The package's own bundle wins, then
/// the other Free Fire flavour, so a `freefireth` skin still resolves when the
/// device only has `freefiremax` (and the reverse).
enum PatchTargets {
    static let freeFire = ["com.dts.freefiremax", "com.dts.freefireth"]

    static func bundles(for patch: AimPatch) -> [String] {
        var seen = Set<String>()
        return ([patch.bundle] + freeFire).filter { bundle in
            !bundle.isEmpty && seen.insert(bundle).inserted
        }
    }
}
