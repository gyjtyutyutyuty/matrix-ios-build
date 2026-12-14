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

/// fsgetpath enumerates a directory the sandbox refuses to list, and on the
/// early iOS 27 builds the container identifier still lives in an extended
/// attribute. This is the route that finds an app when the container manager,
/// MobileInstallation and LaunchServices all decline.
enum ContainerSweep {
    static let applicationRoot = "/private/var/mobile/Containers/Data/Application"
    private static let identifierAttribute = "com.apple.containermanager.identifier"
    private static let lock = NSLock()
    private static var cache: [String: String] = [:]
    private static var cacheAt = Date.distantPast
    private static let lifetime: TimeInterval = 120
    private(set) static var lastCount = 0

    static func directories(limit: UInt64 = 2_000_000) -> [String] {
        let ceiling = Pathleak.dynamicMaxInode(directory: applicationRoot, ceiling: limit)
        let found = Pathleak.list(directory: applicationRoot, maxInode: ceiling).map { path -> String in
            // Pathleak strips the /private alias; the rest of the pipeline is
            // written against the canonical /private/var spelling.
            path.hasPrefix("/var/") ? "/private" + path : path
        }.filter {
            UUID(uuidString: ($0 as NSString).lastPathComponent) != nil
        }
        lastCount = found.count
        return found
    }

    static func locate(bundles: [String]) -> AppContainerMatch? {
        guard !bundles.isEmpty else { return nil }
        lock.lock()
        if Date().timeIntervalSince(cacheAt) < lifetime,
           let hit = bundles.compactMap({ bundle in cache[bundle].map { (bundle, $0) } }).first {
            lock.unlock()
            return AppContainerMatch(path: hit.1, identifier: hit.0, evidence: "cache")
        }
        lock.unlock()

        let wanted = Set(bundles.map { $0.lowercased() })
        let directories = directories()
        guard !directories.isEmpty else { return nil }

        // The xattr read needs no grant on 27.0.x; that is the whole point of
        // this pass. Only containers without it pay for a grant below.
        for directory in directories {
            guard
                let identifier = attributeIdentifier(directory),
                wanted.contains(identifier.lowercased())
            else {
                continue
            }
            remember(identifier, directory)
            return AppContainerMatch(path: directory, identifier: identifier, evidence: "xattr")
        }

        for directory in directories {
            let handle = SandboxAccess.grant(directory)
            guard handle >= 0 else { continue }
            defer { SandboxAccess.release(handle) }
            guard
                let data = SandboxFS.read(directory + "/" + ContainerMetadata.fileName, limit: 64 * 1024),
                let identifier = ContainerMetadata.identifier(from: data),
                wanted.contains(identifier.lowercased())
            else {
                continue
            }
            remember(identifier, directory)
            return AppContainerMatch(path: directory, identifier: identifier, evidence: "metadata")
        }
        return nil
    }

    private static func remember(_ identifier: String, _ path: String) {
        lock.lock()
        cache[identifier] = path
        cacheAt = Date()
        lock.unlock()
    }

    private static func attributeIdentifier(_ path: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 512)
        let length = getxattr(path, identifierAttribute, &buffer, 511, 0, 0)
        guard length > 0 else { return nil }
        let value = String(cString: buffer)
        return value.isEmpty ? nil : value
    }
}

/// lsd's own database pairs every installed app with its data container even
/// when the container manager refuses the lookup. Locating the store is the
/// only part that may need a grant; parsing it never does.
enum LaunchServicesCatalog {
    private static let lock = NSLock()
    private static var cache: (signature: String, at: Date, snapshot: LaunchServicesSnapshot?)?
    private(set) static var lastSummary = "no"
    private(set) static var lastError = ""

    static func summary() -> String {
        _ = snapshot()
        return lastSummary
    }

    static func containerPath(for bundleID: String) -> String? {
        snapshot()?.containerPath(forBundleID: bundleID)
    }

    static func invalidate() {
        lock.lock()
        cache = nil
        lock.unlock()
    }

    static func snapshot() -> LaunchServicesSnapshot? {
        lock.lock()
        defer { lock.unlock() }

        if let cached = cache {
            let lifetime: TimeInterval = cached.snapshot == nil ? 10 : 300
            if Date().timeIntervalSince(cached.at) < lifetime {
                return cached.snapshot
            }
        }

        guard let newest = storeCandidates().max(by: { left, right in
            if left.modified != right.modified { return left.modified < right.modified }
            return left.size < right.size
        }) else {
            lastSummary = "no"
            lastError = "store no encontrado"
            cache = ("none", Date(), nil)
            Diagnostics.log(.sandbox, "LaunchServices store: no encontrado")
            return nil
        }

        let signature = "\(newest.url.path)|\(newest.size)|\(newest.modified.timeIntervalSince1970)"
        if let cached = cache, cached.signature == signature {
            cache = (signature, Date(), cached.snapshot)
            return cached.snapshot
        }

        let handle = SandboxAccess.grant(newest.parent)
        defer {
            if handle >= 0 { SandboxAccess.release(handle) }
        }
        guard
            let data = try? Data(contentsOf: newest.url, options: .mappedIfSafe),
            data.count <= LaunchServicesStore.maximumStoreBytes
        else {
            lastSummary = "ilegible"
            lastError = "lectura denegada \(newest.url.lastPathComponent) token \(handle)"
            cache = (signature, Date(), nil)
            Diagnostics.log(.sandbox, "LaunchServices store ilegible \(newest.url.path) token \(handle)")
            return nil
        }
        guard let snapshot = LaunchServicesStore.parse(data) else {
            lastSummary = "parse falló"
            lastError = "parse \(data.count) B"
            cache = (signature, Date(), nil)
            Diagnostics.log(.sandbox, "LaunchServices store parse falló bytes=\(data.count)")
            return nil
        }

        lastSummary = "\(snapshot.layoutLabel)/\(snapshot.mappedContainerCount)"
        lastError = ""
        cache = (signature, Date(), snapshot)
        Diagnostics.log(
            .sandbox,
            "LaunchServices store \(newest.url.lastPathComponent) layout=\(snapshot.layoutLabel) contenedores=\(snapshot.mappedContainerCount) bytes=\(data.count)"
        )
        return snapshot
    }

    private struct Candidate {
        let url: URL
        let parent: String
        let size: Int
        let modified: Date
    }

    private static func storeCandidates() -> [Candidate] {
        var directories: [String] = []
        var seen = Set<String>()
        func addDirectory(_ raw: String) {
            let path = canonical(raw)
            guard !path.isEmpty, seen.insert(path).inserted else { return }
            directories.append(path)
        }

        var lsdError: NSString?
        if let lsd = MCMActivateContainerPath(10, "com.apple.lsd", false, &lsdError) {
            addDirectory((lsd as String) + "/Library/Caches")
        }
        addDirectory("/private/var/mobile/Library/Caches")
        addDirectory("/private/var/db/lsd")

        // iOS 27 keeps lsd in the System data containers. The listing is free
        // when the parent is readable; the metadata names the right one.
        let systemRoot = "/private/var/mobile/Containers/Data/System"
        let systemGrant = SandboxAccess.grant(systemRoot)
        defer {
            if systemGrant >= 0 { SandboxAccess.release(systemGrant) }
        }
        for entry in SandboxFS.list(systemRoot) where entry.isDirectory {
            if identifierAttribute(entry.path) == "com.apple.lsd" {
                addDirectory(entry.path + "/Library/Caches")
            }
        }

        var candidates: [Candidate] = []
        for directory in directories {
            let grant = SandboxAccess.grant(directory)
            defer {
                if grant >= 0 { SandboxAccess.release(grant) }
            }
            let manager = FileManager.default
            guard let names = try? manager.contentsOfDirectory(atPath: directory) else { continue }
            for name in names
            where name.hasPrefix("com.apple.LaunchServices-") && name.hasSuffix(".csstore") {
                let path = (directory as NSString).appendingPathComponent(name)
                guard
                    let attributes = try? manager.attributesOfItem(atPath: path),
                    let size = attributes[.size] as? NSNumber,
                    size.intValue >= LaunchServicesStore.minimumStoreBytes,
                    size.intValue <= LaunchServicesStore.maximumStoreBytes,
                    let modified = attributes[.modificationDate] as? Date,
                    let header = try? FileHandle(forReadingFrom: URL(fileURLWithPath: path))
                else {
                    continue
                }
                let magic = (try? header.read(upToCount: 4)) ?? Data()
                try? header.close()
                guard magic == Data([0x62, 0x64, 0x73, 0x6C]) else { continue }
                candidates.append(Candidate(
                    url: URL(fileURLWithPath: path),
                    parent: directory,
                    size: size.intValue,
                    modified: modified
                ))
            }
        }
        return candidates
    }

    private static func canonical(_ path: String) -> String {
        let clean = path.count > 1 && path.hasSuffix("/") ? String(path.dropLast()) : path
        if clean == "/var" || clean.hasPrefix("/var/") { return "/private" + clean }
        return clean
    }

    private static func identifierAttribute(_ path: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 512)
        let length = getxattr(path, "com.apple.containermanager.identifier", &buffer, 511, 0, 0)
        guard length > 0 else { return nil }
        let value = String(cString: buffer)
        return value.isEmpty ? nil : value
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
            if let path = LaunchServicesCatalog.containerPath(for: bundle), SandboxFS.exists(path) {
                return AppContainerMatch(path: path, identifier: bundle, evidence: "lsd-store")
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
        if let swept = ContainerSweep.locate(bundles: bundles) {
            return swept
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
