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
        for key in ["dataContainerURL", "containerURL"] {
            // KVC throws NSUnknownKeyException when the key is absent, and the
            // private LSApplicationProxy key set differs across iOS builds.
            // Never ask for a key the proxy does not actually implement.
            guard object.responds(to: NSSelectorFromString(key)) else { continue }
            if let url = object.value(forKey: key) as? URL, !url.path.isEmpty {
                return url.path
            }
            if let text = object.value(forKey: key) as? String, !text.isEmpty {
                return text
            }
        }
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
    private static var missAt = Date.distantPast
    private static var missedBundles = Set<String>()
    private static var directoryCache: (at: Date, list: [String], walked: Bool)?
    private static let lifetime: TimeInterval = 120
    private(set) static var lastCount = 0
    private(set) static var lastCeiling: UInt64 = 0
    private(set) static var lastReport = ""

    /// On bad_query the parent Data/Application cannot be granted: the daemon
    /// answers with a result but refuses the token for a container parent.
    /// A specific child container does get a token, so the UUIDs have to be
    /// enumerated first. The inode walk is the only source that does not need
    /// a grant on the parent; it runs once, then the per-container grants and
    /// the identifier cache make the next apply instant.
    static func directories(limit: UInt64 = 16_000_000, allowVolumeWalk: Bool = false) -> [String] {
        lock.lock()
        if let cached = directoryCache, Date().timeIntervalSince(cached.at) < lifetime,
           !cached.list.isEmpty || !allowVolumeWalk || cached.walked {
            lock.unlock()
            lastCount = cached.list.count
            return cached.list
        }
        lock.unlock()

        // The ceiling is only the coarse probe's start. The real watermark is
        // the highest allocated inode, and the list is bounded by that. A 2M
        // cap silently dropped every container created after it, which is how
        // a recently installed game went missing from a 246-app list.
        // Same order as ThreeOneOSSix: a plain directory listing when the
        // sandbox allows it, fsgetpath inode walk only as the fallback.
        // The grant has to be held while the listing runs. Releasing it first
        // revoked the very access the listing needs, so 26.x fell into the
        // inode walk even when the parent grant had just succeeded.
        let rootGrant = SandboxAccess.ensure(applicationRoot)
        var found = SandboxFS.list(applicationRoot).map(\.path)
        if rootGrant > 0 { SandboxAccess.release(rootGrant) }
        var walked = false
        if found.isEmpty {
            // bad_query on 26.x cannot grant the shared Application parent,
            // and a parent grant is what the direct listing needs. The inode
            // walk answers with the UUIDs and needs no parent access at all.
            // LaunchServices still skips it: its daemon caches are a different
            // tree and the store is not worth minutes on the first apply.
            if SandboxAccess.avoidsVolumeWalk && !allowVolumeWalk {
                lastCeiling = 0
                lock.lock()
                directoryCache = (Date(), [], false)
                lock.unlock()
                lastCount = 0
                return []
            }
            let started = DispatchTime.now().uptimeNanoseconds
            let ceiling = Pathleak.dynamicMaxInode(directory: applicationRoot, ceiling: limit)
            found = Pathleak.list(directory: applicationRoot, maxInode: ceiling).map { path -> String in
                path.hasPrefix("/var/") ? "/private" + path : path
            }
            lastCeiling = ceiling
            walked = true
            let ms = Int((DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
            Diagnostics.log(.sandbox, "barrido de inodos: \(found.count) dirs · techo \(ceiling) · \(ms) ms")
        } else {
            lastCeiling = 0
            Diagnostics.log(.sandbox, "listado directo: \(found.count) containers")
        }
        found = found.filter { path -> Bool in
            let leaf = (path as NSString).lastPathComponent
            return !leaf.isEmpty && !leaf.hasPrefix(".") && !leaf.contains(".")
        }
        lock.lock()
        directoryCache = (Date(), found, walked)
        lock.unlock()
        lastCount = found.count
        return found
    }

    /// The packages name the exact game files they replace. A container that
    /// already holds one of those files is the game's, no identifier needed.
    ///
    /// The root grant is not always recursive, so the ancestor chain is walked
    /// one level at a time: each level is granted before the next is tested.
    /// A level that does not exist (every container except the game's) fails
    /// its lstat immediately, so the walk stays cheap.
    static func locateByContent(relativePaths: [String]) -> AppContainerMatch? {
        let paths = relativePaths.filter { !$0.isEmpty }
        guard !paths.isEmpty else { return nil }

        var granted = 0
        var withDocuments = 0
        var withContentCache = 0
        for directory in directories(allowVolumeWalk: true) {
            let root = SandboxAccess.grant(directory)
            guard root >= 0 else { continue }
            granted += 1

            if SandboxFS.exists(directory + "/Documents") { withDocuments += 1 }
            if SandboxFS.exists(directory + "/Documents/contentcache") {
                withContentCache += 1
                Diagnostics.log(.sandbox, "contentcache en \(directory)")
            }

            var match: String?
            for relative in paths {
                let components = relative.split(separator: "/").map(String.init)
                guard !components.isEmpty else { continue }
                var cursor = directory
                var held: Int64 = -1
                var visible = true
                for component in components {
                    cursor += "/" + component
                    if SandboxFS.exists(cursor) { continue }
                    let token = SandboxAccess.grant(cursor)
                    guard token >= 0, SandboxFS.exists(cursor) else {
                        if token >= 0 { SandboxAccess.release(token) }
                        visible = false
                        break
                    }
                    if held >= 0 { SandboxAccess.release(held) }
                    held = token
                }
                if held >= 0 { SandboxAccess.release(held) }
                if visible {
                    match = directory
                    break
                }
            }
            // The token is released per directory, not at function exit: a
            // defer inside the loop held one extension per container until the
            // whole sweep returned.
            SandboxAccess.release(root)
            if let match {
                Diagnostics.log(.sandbox, "Barrido por contenido: \(granted) grants → \(match)")
                return AppContainerMatch(path: match, identifier: "", evidence: "contenido")
            }
        }
        Diagnostics.log(.sandbox, "Barrido por contenido sin coincidencia · \(granted) grants · \(withDocuments) con Documents · \(withContentCache) con contentcache · inodo \(lastCeiling)")
        return nil
    }

    static func locate(bundles: [String]) -> AppContainerMatch? {
        guard !bundles.isEmpty else { return nil }
        let wanted = Set(bundles.map { $0.lowercased() })

        lock.lock()
        if Date().timeIntervalSince(cacheAt) < lifetime,
           let hit = bundles.compactMap({ bundle in cache[bundle.lowercased()].map { (bundle, $0) } }).first {
            lock.unlock()
            return AppContainerMatch(path: hit.1, identifier: hit.0, evidence: "cache")
        }
        if Date().timeIntervalSince(missAt) < lifetime, wanted.isSubset(of: missedBundles) {
            let recent = lastReport
            lock.unlock()
            Diagnostics.log(.sandbox, "Barrido reciente sin coincidencia · \(recent)")
            return nil
        }
        lock.unlock()

        let directories = directories(allowVolumeWalk: true)
        guard !directories.isEmpty else {
            recordMiss("inodo 0", bundles: bundles)
            return nil
        }

        // The xattr read needs no grant on 27.0.x; that is the whole point of
        // this pass. Only containers without it pay for a grant below.
        var xattrCount = 0
        for directory in directories {
            guard let identifier = attributeIdentifier(directory) else { continue }
            xattrCount += 1
            remember(identifier, directory)
            if wanted.contains(identifier.lowercased()) {
                Diagnostics.log(.sandbox, "Barrido: xattr \(xattrCount)/\(directories.count) → \(identifier)")
                return AppContainerMatch(path: directory, identifier: identifier, evidence: "xattr")
            }
        }

        var grants = 0
        var readable = 0
        var seenPreferences = Set<String>()
        for directory in directories {
            let handle = SandboxAccess.grant(directory)
            guard handle >= 0 else { continue }
            grants += 1

            // 26.x refuses the attribute until the container itself is
            // granted; 27 answers without one. The pre-grant pass above reads
            // it for free where it works, and this retry covers the other
            // case before the slower preference and metadata probes.
            if let identifier = attributeIdentifier(directory) {
                remember(identifier, directory)
                if wanted.contains(identifier.lowercased()) {
                    SandboxAccess.release(handle)
                    Diagnostics.log(.sandbox, "Barrido: xattr con grant \(grants)/\(directories.count) → \(identifier)")
                    return AppContainerMatch(path: directory, identifier: identifier, evidence: "xattr")
                }
            }

            // Readable names under Library/Preferences are the last per-app
            // identity left on 27.x once the xattr and the metadata plist are
            // gone. They also prove whether an app is installed at all.
            if seenPreferences.count < 400 {
                for entry in SandboxFS.list(directory + "/Library/Preferences")
                where entry.name.hasSuffix(".plist") && !entry.name.hasPrefix(".") {
                    seenPreferences.insert(String(entry.name.dropLast(6)))
                }
            }

            // The preference file is named after the bundle and survives the
            // metadata plist changes across 27.x. One stat per candidate is
            // cheaper than trusting a plist that may no longer exist.
            let prefMatch = bundles.first(where: {
                SandboxFS.exists(directory + "/Library/Preferences/" + $0 + ".plist")
            })

            // 3105 falls back to the saved application state when the
            // preference file is absent; the directory name is the bundle.
            let stateMatch = prefMatch == nil
                ? bundles.first(where: {
                    SandboxFS.exists(directory + "/Library/Saved Application State/" + $0 + ".savedState")
                })
                : nil

            let metadata = SandboxFS.read(directory + "/" + ContainerMetadata.fileName, limit: 64 * 1024)
            // Released per container: a defer in the loop would hold one
            // extension per directory until the sweep ended.
            SandboxAccess.release(handle)

            if let identity = prefMatch ?? stateMatch {
                remember(identity, directory)
                Diagnostics.log(.sandbox, "Barrido: grants \(grants)/\(directories.count) prefs → \(identity)")
                return AppContainerMatch(path: directory, identifier: identity, evidence: "prefs")
            }

            guard let data = metadata, let identifier = ContainerMetadata.identifier(from: data) else {
                continue
            }
            readable += 1
            remember(identifier, directory)
            if wanted.contains(identifier.lowercased()) {
                Diagnostics.log(.sandbox, "Barrido: grants \(grants)/\(directories.count) metadata \(readable) → \(identifier)")
                return AppContainerMatch(path: directory, identifier: identifier, evidence: "metadata")
            }
        }
        recordMiss("dirs \(directories.count) (inodo \(lastCeiling)) · xattr \(xattrCount) · grants \(grants) · metadata \(readable)", bundles: bundles)
        let sample = seenPreferences.sorted().prefix(60).joined(separator: ",")
        Diagnostics.log(.sandbox, "prefs \(seenPreferences.count) · \(sample)")
        return nil
    }

    private static func remember(_ identifier: String, _ path: String) {
        lock.lock()
        cache[identifier.lowercased()] = path
        missedBundles.remove(identifier.lowercased())
        cacheAt = Date()
        lock.unlock()
    }

    private static func recordMiss(_ report: String, bundles: [String]) {
        lock.lock()
        missAt = Date()
        lastReport = report
        missedBundles.formUnion(bundles.map { $0.lowercased() })
        lock.unlock()
        Diagnostics.log(.sandbox, "Barrido sin coincidencia · \(report)")
    }

    private static func attributeIdentifier(_ path: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 512)
        let length = getxattr(path, identifierAttribute, &buffer, 511, 0, 0)
        guard length > 0 else { return nil }
        let value = String(cString: buffer)
        return value.isEmpty ? nil : value
    }
}

enum InodeScan {
    /// Paths directly inside `directory`, resolved through `fsgetpath`. No
    /// listing, no grant: the vnode cache answers for the whole volume.
    static func entries(in directory: String, limit: UInt64 = 16_000_000) -> [String] {
        let ceiling = Pathleak.dynamicMaxInode(directory: directory, ceiling: limit)
        let leaked = Pathleak.list(directory: directory, maxInode: ceiling)
        let wantsPrivate = directory.hasPrefix("/private/")
        return leaked.map { path in
            wantsPrivate && path.hasPrefix("/var/") ? "/private" + path : path
        }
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

    /// Parsed snapshot on disk. The byte parser costs minutes on a 12 MB
    /// store, and every launch paid it again because only the raw store path
    /// was remembered. Storing the decoded maps makes the second launch
    /// instant; the signature (path + size + mtime) invalidates it.
    private struct Persisted: Codable {
        let signature: String
        let containerBundleIDs: [String: String]
        let displayNames: [String: String]
        let bundleNames: [String: String]
        let containerPaths: [String]
        let bundlePaths: [String: String]
        let layoutLabel: String
        let mappedContainerCount: Int
        let decodedNameCount: Int
    }

    private static var snapshotFile: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let directory = base.appendingPathComponent("Nexium", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent("lsd-snapshot.json")
    }

    private static func loadPersisted(signature: String) -> LaunchServicesSnapshot? {
        guard signature != "none",
              let file = snapshotFile,
              let data = try? Data(contentsOf: file),
              data.count < 32 * 1024 * 1024,
              let stored = try? JSONDecoder().decode(Persisted.self, from: data),
              stored.signature == signature,
              stored.mappedContainerCount > 0
        else { return nil }
        return LaunchServicesSnapshot(
            containerBundleIDs: stored.containerBundleIDs,
            displayNames: stored.displayNames,
            bundleNames: stored.bundleNames,
            containerPaths: stored.containerPaths,
            bundlePaths: stored.bundlePaths,
            layoutLabel: stored.layoutLabel,
            mappedContainerCount: stored.mappedContainerCount,
            decodedNameCount: stored.decodedNameCount
        )
    }

    private static func persist(_ snapshot: LaunchServicesSnapshot, signature: String) {
        guard signature != "none", let file = snapshotFile else { return }
        let stored = Persisted(
            signature: signature,
            containerBundleIDs: snapshot.containerBundleIDs,
            displayNames: snapshot.displayNames,
            bundleNames: snapshot.bundleNames,
            containerPaths: snapshot.containerPaths,
            bundlePaths: snapshot.bundlePaths,
            layoutLabel: snapshot.layoutLabel,
            mappedContainerCount: snapshot.mappedContainerCount,
            decodedNameCount: snapshot.decodedNameCount
        )
        guard let data = try? JSONEncoder().encode(stored) else { return }
        try? data.write(to: file, options: .atomic)
    }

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
        let started = DispatchTime.now().uptimeNanoseconds

        if let cached = cache {
            let lifetime: TimeInterval = cached.snapshot == nil ? 120 : 300
            if Date().timeIntervalSince(cached.at) < lifetime {
                return cached.snapshot
            }
        }

        // A previous launch already found the store. The decoded snapshot is
        // on disk; parsing the same file again costs minutes on a 12 MB store.
        if let remembered = rememberedStore() {
            if let stored = loadPersisted(signature: remembered.signature) {
                lastSummary = "\(stored.layoutLabel)/\(stored.mappedContainerCount)"
                lastError = "recordado en disco"
                cache = (remembered.signature, Date(), stored)
                let ms = Int((DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
                Diagnostics.log(.sandbox, "lsd instantáneo · \(ms) ms · \(stored.mappedContainerCount) contenedores")
                return stored
            }
            if let snapshot = LaunchServicesStore.parse(remembered.data),
               snapshot.mappedContainerCount > 0 {
                persist(snapshot, signature: remembered.signature)
                lastSummary = "\(snapshot.layoutLabel)/\(snapshot.mappedContainerCount)"
                lastError = "recordado"
                cache = (remembered.signature, Date(), snapshot)
                let ms = Int((DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
                Diagnostics.log(.sandbox, "lsd recordado · \(ms) ms · \(remembered.data.count) B")
                return snapshot
            }
        }

        var notes: [String] = []
        var best: (snapshot: LaunchServicesSnapshot, signature: String, bytes: Int, path: String)?

        for directory in storeDirectories(notes: &notes) {
            let names = fileNames(in: directory, notes: &notes)
            for name in names {
                let path = (directory as NSString).appendingPathComponent(name)
                let (data, token) = read(path, parent: directory)
                guard let data else {
                    notes.append("\(name) ilegible token \(token)")
                    continue
                }
                guard data.count <= LaunchServicesStore.maximumStoreBytes else {
                    notes.append("\(name) \(data.count) B")
                    continue
                }
                guard let parsed = LaunchServicesStore.parse(data) else {
                    notes.append("\(name) parse \(data.count) B")
                    continue
                }
                notes.append("\(name) \(parsed.layoutLabel)/\(parsed.mappedContainerCount)")
                if best == nil || parsed.mappedContainerCount > best!.snapshot.mappedContainerCount {
                    best = (parsed, "\(path)|\(data.count)", data.count, path)
                }
            }
            // One store maps every container; the remaining mirrors are older
            // and probing a denied one costs a containermanagerd timeout (the
            // three-minute first apply on 27.0). Stop at the first full map
            // there; 26.x keeps the full scan because its mirrors differ.
            if SandboxAccess.backend == .worseQuery,
               let found = best, found.snapshot.mappedContainerCount >= 64 {
                notes.append("\(abbreviate(directory)) suficiente")
                break
            }
        }

        lastError = notes.joined(separator: " · ")
        guard let best else {
            lastSummary = "no"
            cache = ("none", Date(), nil)
            Diagnostics.log(.sandbox, "lsd: \(lastError.isEmpty ? "sin candidatos" : lastError)")
            return nil
        }

        lastSummary = "\(best.snapshot.layoutLabel)/\(best.snapshot.mappedContainerCount)"
        persist(best.snapshot, signature: best.signature)
        cache = (best.signature, Date(), best.snapshot)
        UserDefaults.standard.set(best.path, forKey: "nexium.lsd.store")
        let ms = Int((DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
        Diagnostics.log(
            .sandbox,
            "lsd: \(best.path) layout=\(best.snapshot.layoutLabel) contenedores=\(best.snapshot.mappedContainerCount) bytes=\(best.bytes) · \(ms) ms · \(lastError)"
        )
        return best.snapshot
    }

    private static func rememberedStore() -> (path: String, signature: String, data: Data)? {
        guard let path = UserDefaults.standard.string(forKey: "nexium.lsd.store"),
              let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              let size = (attributes[.size] as? NSNumber)?.intValue,
              size >= LaunchServicesStore.minimumStoreBytes,
              size <= LaunchServicesStore.maximumStoreBytes,
              let modified = attributes[.modificationDate] as? Date,
              let data = SandboxFS.read(path, limit: LaunchServicesStore.maximumStoreBytes)
        else {
            UserDefaults.standard.removeObject(forKey: "nexium.lsd.store")
            return nil
        }
        return (path, "\(path)|\(size)|\(modified.timeIntervalSince1970)", data)
    }

    private static func storeDirectories(notes: inout [String]) -> [String] {
        var directories: [String] = []
        var seen = Set<String>()
        func add(_ raw: String) {
            let path = canonical(raw)
            guard !path.isEmpty, seen.insert(path).inserted else { return }
            directories.append(path)
        }

        var lsdError: NSString?
        if let lsd = MCMActivateContainerPath(10, "com.apple.lsd", false, &lsdError) {
            add((lsd as String) + "/Library/Caches")
            notes.append("MCM lsd sí")
        } else {
            notes.append("MCM lsd \(lsdError.map(String.init) ?? "no")")
        }

        // The store is not in lsd's own container. It sits in whichever daemon
        // container owns the LaunchServices cache, so every daemon cache is
        // inspected. Filtering by identifier was why the store was never
        // found on 27: the owning container does not answer as com.apple.lsd.
        var inspected = 0
        for root in [
            "/private/var/mobile/Containers/Data/InternalDaemon",
            "/private/var/mobile/Containers/Data/System",
        ] {
            let grant = SandboxAccess.grant(root)
            defer {
                if grant >= 0 { SandboxAccess.release(grant) }
            }
            var candidates = SandboxFS.list(root).filter(\.isDirectory).map(\.path)
            if candidates.isEmpty {
                // The inode walk exists to cover a refused listing. On 26.x the
                // grant to these daemon roots is refused too, so the walk scans
                // millions of inodes: five minutes on the first apply of a cold
                // device, and the answer is cached afterwards, which is exactly
                // the "first time slow, then instant" the device showed.
                if SandboxAccess.avoidsVolumeWalk {
                    notes.append("\(abbreviate(root)) recorrido omitido")
                    continue
                }
                candidates = InodeScan.entries(in: root).filter { path in
                    let leaf = (path as NSString).lastPathComponent
                    return !leaf.isEmpty && !leaf.hasPrefix(".") && !leaf.contains(".")
                }
            }
            notes.append("\(abbreviate(root)) \(candidates.count) dirs")
            for path in candidates {
                add(path + "/Library/Caches")
                inspected += 1
            }
        }
        // Last: on iOS 27 both are denied, and a refused grant can stall
        // inside containermanagerd for a minute each. The daemon cache above
        // already carries the full map, so these only matter elsewhere.
        add("/private/var/mobile/Library/Caches")
        add("/private/var/db/lsd")
        notes.append("daemon caches \(inspected)")
        return directories
    }

    private static func fileNames(in directory: String, notes: inout [String]) -> [String] {
        func wanted(_ path: String) -> Bool {
            let name = (path as NSString).lastPathComponent
            return name.hasPrefix("com.apple.LaunchServices-") && name.hasSuffix(".csstore")
        }

        // The container root comes first: a grant on the container is what
        // makes its Library/Caches reachable when the nested path itself is
        // refused.
        let container = (directory as NSString).deletingLastPathComponent
        let rootGrant = SandboxAccess.grant(container)
        defer {
            if rootGrant >= 0 { SandboxAccess.release(rootGrant) }
        }
        let grant = SandboxAccess.grant(directory)
        defer {
            if grant >= 0 { SandboxAccess.release(grant) }
        }
        if let names = try? FileManager.default.contentsOfDirectory(atPath: directory) {
            let hits = names.filter { $0.hasPrefix("com.apple.LaunchServices-") && $0.hasSuffix(".csstore") }
            notes.append("\(abbreviate(directory)) root \(rootGrant) token \(grant) \(names.count) nombres \(hits.count) store")
            return hits
        }

        // The directory refuses to list even with the grant. Resolve the store
        // entries by inode instead; that needs no directory access at all.
        // On 26.x that walk is millions of inodes per directory, and this runs
        // for every cache directory in the search: five minutes on the first
        // apply, cached afterwards. bad_query skips it and relies on the
        // directories that do list.
        guard !SandboxAccess.avoidsVolumeWalk else {
            notes.append("\(abbreviate(directory)) recorrido omitido")
            return []
        }
        let hits = InodeScan.entries(in: directory)
            .filter(wanted)
            .map { ($0 as NSString).lastPathComponent }
        notes.append("\(abbreviate(directory)) root \(rootGrant) token \(grant) inodo \(hits.count) store")
        return hits
    }

    private static func read(_ path: String, parent: String) -> (Data?, Int64) {
        if let data = try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe) {
            return (data, -1)
        }
        let token = SandboxAccess.grant(parent)
        defer {
            if token >= 0 { SandboxAccess.release(token) }
        }
        return (try? Data(contentsOf: URL(fileURLWithPath: path), options: .mappedIfSafe), token)
    }

    private static func abbreviate(_ path: String) -> String {
        path.replacingOccurrences(of: "/private/var/mobile/Containers/Data/", with: "")
            .replacingOccurrences(of: "/private/var/mobile", with: "~")
            .replacingOccurrences(of: "/private/var", with: "var")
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

/// Which containers a patch may land in. MAX only: every package in the
/// catalogue is built against `com.dts.freefiremax`, and writing the same
/// rules into the normal Free Fire container was silently patching the wrong
/// app when the MAX lookup was refused.
enum PatchTargets {
    static let freeFire = ["com.dts.freefiremax"]

    static func bundles(for patch: AimPatch) -> [String] {
        var seen = Set<String>()
        return ([patch.bundle] + freeFire).filter { bundle in
            !bundle.isEmpty && seen.insert(bundle).inserted
        }
    }
}
