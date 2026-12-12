import Foundation

/// Which out-of-sandbox route the build claims for this OS.
enum EscapeCapability: Equatable {
    case none
    case hotd0g

    var isAvailable: Bool { self == .hotd0g }

    var label: String {
        switch self {
        case .hotd0g: return "hotd0g · iOS 15 – 27.3"
        case .none: return "sin ruta"
        }
    }

    /// hotd0g covers 15.0 through 27.3. Anything newer is unclaimed until a
    /// probe proves otherwise, and anything older than 15 was never tested.
    static func forVersion(major: Int, minor: Int, patch: Int) -> EscapeCapability {
        if major < 15 { return .none }
        if major == 27 && minor > 3 { return .none }
        if major > 27 { return .none }
        return .hotd0g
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

/// Walks `Containers/Data/Application` after hotd0g has granted the parent and
/// matches the target by its container identity, never by directory order.
enum AppContainerLocator {
    static let containerRoot = "/private/var/mobile/Containers"
    static let applicationRoot = "/private/var/mobile/Containers/Data/Application"

    static func locate(bundles: [String]) -> AppContainerMatch? {
        guard !bundles.isEmpty else { return nil }
        return walk { ContainerMetadata.isMatch($0, bundles: bundles) }
    }

    /// Loader identifiers vary by fork, so the loader is matched by fragment
    /// while the game is matched exactly.
    static func locateContaining(_ fragments: [String]) -> AppContainerMatch? {
        let needles = fragments.map { $0.lowercased() }
        guard !needles.isEmpty else { return nil }
        return walk { identifier in
            let value = identifier.lowercased()
            return needles.contains { value.contains($0) }
        }
    }

    private static func walk(_ accept: (String) -> Bool) -> AppContainerMatch? {
        _ = Hotd0gEscape.grant(containerRoot)

        let listing = Hotd0gEscape.list(applicationRoot)
        guard !listing.isEmpty else { return nil }

        for entry in listing where entry.isDirectory {
            let metadata = entry.path + "/" + ContainerMetadata.fileName
            guard
                let data = Hotd0gEscape.read(metadata, limit: 64 * 1024),
                let identifier = ContainerMetadata.identifier(from: data)
            else {
                continue
            }
            if accept(identifier) {
                return AppContainerMatch(
                    path: entry.path,
                    identifier: identifier,
                    evidence: "metadata"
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
