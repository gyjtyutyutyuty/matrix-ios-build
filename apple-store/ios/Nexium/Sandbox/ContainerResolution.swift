import Darwin
import Foundation
import ObjectiveC

/// Which out-of-sandbox route the build claims for this OS.
enum EscapeCapability: Equatable {
    case kernel
    case badQuery
    case worseQuery
    case none

    var isAvailable: Bool {
        guard !SandboxAccess.isSimulator else { return false }
        switch self {
        case .kernel: return sandbox_access_is_active() == 1
        case .badQuery: return true
        case .worseQuery: return WorseQueryEscape.available
        case .none: return false
        }
    }

    var label: String {
        switch self {
        case .kernel: return "kernel · \(ExploitSupportPolicy.kernelRange)"
        case .badQuery: return "bad_query · \(ExploitSupportPolicy.badQueryRange)"
        case .worseQuery: return "worse_query · \(ExploitSupportPolicy.worseQueryRange)"
        case .none: return "sin ruta"
        }
    }

    /// The chain is chosen from the OS version, then `SandboxAccess` runs it.
    /// A version inside a range whose chain fails still falls through to the
    /// loader instead of pretending the container was written.
    static func forVersion(major: Int, minor: Int, patch: Int) -> EscapeCapability {
        if ExploitSupportPolicy.supportsKernel(major: major, minor: minor, patch: patch) {
            return .kernel
        }
        if ExploitSupportPolicy.supportsWorseQuery(major: major, minor: minor, patch: patch) {
            return .worseQuery
        }
        if ExploitSupportPolicy.supportsBadQuery(major: major, minor: minor, patch: patch) {
            return .badQuery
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

/// LaunchServices knows every installed app's data container before any
/// sandbox grant is involved: the path is metadata, not file access. That is
/// the one lookup that still answers on iOS 27 when `container_query` refuses
/// to enumerate and the parent directory cannot be listed. Private API, but
/// this build is signed outside the App Store anyway.
enum SystemContainer {
    private static let frameworks = [
        "/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices",
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/LaunchServices",
        "/System/Library/PrivateFrameworks/CoreServices.framework/CoreServices",
    ]

    private static let loadFrameworks: Void = {
        for path in frameworks {
            dlopen(path, RTLD_NOW)
        }
    }()

    private typealias ProxyFunction = @convention(c) (AnyObject, Selector, NSString) -> Unmanaged<AnyObject>?

    static func path(for bundleID: String) -> String? {
        _ = loadFrameworks
        let selector = NSSelectorFromString("applicationProxyForIdentifier:")
        guard
            let cls = NSClassFromString("LSApplicationProxy"),
            let method = class_getClassMethod(cls, selector)
        else {
            return nil
        }
        let function = unsafeBitCast(method_getImplementation(method), to: ProxyFunction.self)
        guard
            let proxy = function(cls as AnyObject, selector, bundleID as NSString)?.takeUnretainedValue(),
            let object = proxy as? NSObject
        else {
            return nil
        }
        if let url = object.value(forKey: "dataContainerURL") as? URL { return url.path }
        if let text = object.value(forKey: "dataContainerURL") as? String { return text }
        return nil
    }
}

/// MobileInstallation already knows the data container each installed app was
/// given. The lookup is metadata, not file access, so it answers before any
/// sandbox grant and survives the cases where `container_query` and
/// `LSApplicationProxy` return nothing.
enum InstalledApps {
    static var available: Bool {
        MI_Available()
    }

    static func containerPath(for bundleID: String) -> String? {
        guard let raw = MI_ContainerPathForBundleID(bundleID) else { return nil }
        let path = raw as String
        guard !path.isEmpty else { return nil }
        if path == "/var" || path.hasPrefix("/var/") {
            return "/private" + path
        }
        return path
    }
}

/// The container manager answers per identifier, so no parent directory has
/// to be listed. `MCMActivateContainerPath` both returns the path and keeps
/// the sandbox extension alive for the process; TryStore uses the same call
/// when the enumeration route is refused on iOS 27.
enum MCMContainer {
    private(set) static var lastError = ""

    static var available: Bool {
        MCMBridgeAvailable()
    }

    static func path(for bundleID: String) -> String? {
        guard available, !bundleID.isEmpty else { return nil }
        if let activated = activatedPath(for: bundleID) {
            lastError = ""
            return activated
        }
        // Activation can fail while the path lookup still answers. The path
        // alone is enough to try a worse_query grant against it.
        if let path = pathOnly(for: bundleID) {
            return path
        }
        if lastError.isEmpty { lastError = "sin ruta" }
        return nil
    }

    private static func activatedPath(for bundleID: String) -> String? {
        var error: NSString?
        guard let raw = MCMActivateContainerPath(2, bundleID, false, &error) else {
            lastError = error.map(String.init) ?? "activación rechazada"
            return nil
        }
        return canonical(raw as String)
    }

    private static func pathOnly(for bundleID: String) -> String? {
        var error: NSString?
        guard let raw = MCMContainerPathForIdentifier(2, bundleID, false, &error) else {
            if lastError.isEmpty {
                lastError = error.map(String.init) ?? "ruta no disponible"
            }
            return nil
        }
        return canonical(raw as String)
    }

    private static func canonical(_ path: String) -> String? {
        guard !path.isEmpty else { return nil }
        if path == "/var" || path.hasPrefix("/var/") {
            return "/private" + path
        }
        return path
    }
}

/// Walks the app containers after worse_query granted the parent, matching by
/// container identity, never by directory order.
enum AppContainerLocator {
    static let containerRoot = "/private/var/mobile/Containers"
    static let applicationRoot = "/private/var/mobile/Containers/Data/Application"

    static func locate(bundles: [String]) -> AppContainerMatch? {
        guard !bundles.isEmpty else { return nil }
        let map = SandboxAccess.identifierPaths()
        for bundle in bundles {
            if let path = map[bundle], SandboxFS.exists(path) {
                return AppContainerMatch(path: path, identifier: bundle, evidence: "worse_query")
            }
        }
        for bundle in bundles {
            if let path = InstalledApps.containerPath(for: bundle), SandboxFS.exists(path) {
                return AppContainerMatch(path: path, identifier: bundle, evidence: "mobileinstallation")
            }
        }
        for bundle in bundles {
            if let path = SystemContainer.path(for: bundle), SandboxFS.exists(path) {
                return AppContainerMatch(path: path, identifier: bundle, evidence: "launchservices")
            }
        }
        for bundle in bundles {
            if let path = MCMContainer.path(for: bundle), SandboxFS.exists(path) {
                return AppContainerMatch(path: path, identifier: bundle, evidence: "container-manager")
            }
        }
        return walk { ContainerMetadata.isMatch($0, bundles: bundles) }
    }

    /// Loader identifiers vary by fork, so the loader is matched by fragment
    /// while the game is matched exactly.
    static func locateContaining(_ fragments: [String]) -> AppContainerMatch? {
        let needles = fragments.map { $0.lowercased() }
        guard !needles.isEmpty else { return nil }

        let identifiers = SandboxAccess.pathIdentifiers()
        for (path, identifier) in identifiers {
            let value = identifier.lowercased()
            if needles.contains(where: { value.contains($0) }), SandboxFS.exists(path) {
                return AppContainerMatch(path: path, identifier: identifier, evidence: "worse_query")
            }
        }
        return walk { identifier in
            let value = identifier.lowercased()
            return needles.contains { value.contains($0) }
        }
    }

    private static func walk(_ accept: (String) -> Bool) -> AppContainerMatch? {
        let handle = SandboxAccess.grant(applicationRoot)
        defer { SandboxAccess.release(handle) }
        let listing = SandboxFS.list(applicationRoot)
        guard !listing.isEmpty else { return nil }

        for entry in listing where entry.isDirectory {
            let metadata = entry.path + "/" + ContainerMetadata.fileName
            guard
                let data = SandboxFS.read(metadata, limit: 64 * 1024),
                let identifier = ContainerMetadata.identifier(from: data)
            else {
                continue
            }
            if accept(identifier) {
                return AppContainerMatch(path: entry.path, identifier: identifier, evidence: "worse_query")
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
