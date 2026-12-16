import CryptoKit
import Foundation

/// Applies a decoded `.NEXIUM` project to the destination container.
///
/// TryStore's own model is `bundleID + relativePath -> replacement bytes`; the
/// package already carries the digests, so every write is verified by reading
/// the file back before the patch is called applied.
///
/// Writes are a transaction: the original bytes of every target are copied to
/// Nexium's own Application Support first, the manifest is journaled before the
/// write, and a failed rule rolls the already-written files back. A completed
/// apply keeps the backup so `restore(packageID:)` can put the originals back.
enum PatchInstaller {
    struct Report {
        let project: String
        let container: String
        let bundleID: String
        let files: [String]
        let directories: [String]
        let backup: String?
    }

    enum Failure: LocalizedError {
        case noContainer(String)
        case noGrant(String)
        case noLicense(String)
        case write(String, String)
        case verify(String)
        case backup(String)
        case noBackup(String)
        case restore(String)

        var errorDescription: String? {
            switch self {
            case .noContainer(let bundle):
                return "No encontré el contenedor de \(bundle). ¿Free Fire instalado?"
            case .noLicense(let reason):
                return reason.isEmpty ? "Activa una key para aplicar parches." : reason
            case .noGrant(let path):
                if SandboxAccess.backend == .worseQuery && !SandboxAccess.hasAppGroup {
                    return "worse_query necesita un App Group en la firma; este IPA se firmó sin uno."
                }
                return "El escape no dio acceso a \(path)."
            case .write(let path, let detail):
                return "No se pudo escribir \(path): \(detail)"
            case .verify(let path):
                return "La copia en \(path) no coincide con el paquete."
            case .backup(let path):
                return "No se pudo respaldar \(path) antes de aplicar."
            case .noBackup(let package):
                return "Ese parche no está aplicado en este dispositivo; no hay nada que restaurar."
            case .restore(let path):
                return "No se pudo restaurar \(path)."
            }
        }
    }

    struct Manifest: Codable {
        struct Entry: Codable {
            let ruleID: String
            let bundleID: String
            let relativePath: String
            let target: String
            let existed: Bool
            let backup: String?
            let originalSHA256: String?
            // Digest of the bytes this app wrote. Without it the only way to
            // answer "is this patch active right now" was the loader's own
            // evidence, which a direct container write never produces.
            let appliedSHA256: String?
        }

        let packageID: String
        let project: String
        let createdAt: Date
        var entries: [Entry]
    }

    private static let applicationRoot = "/private/var/mobile/Containers/Data/Application"
    private static let manifestName = "manifest.json"
    private static let readLimit = 64 << 20

    // MARK: - Container

    /// Bundle identifier → data container, through worse_query's map first and
    /// the metadata plist second. Returns nil when the app is not installed.
    /// Bundle identifier -> data container, in the same order as
    /// ThreeOneOSSix's `ContainerStore.resolveAppContainerPath`: LaunchServices
    /// store, then the container manager, then worse_query's index, then the
    /// metadata plist. No other source is consulted.
    private static let resolvedKey = "nexium.container.resolved"
    private static let resolvedLock = NSLock()
    private static var resolvedCache: [String: String] = [:]
    private static var resolvedLoaded = false
    // Two calls must never pay the sweep at the same time: the boot prewarm
    // and the first tap both ask for the same container, and a duplicated
    // inode walk was the extra minute.
    private static let resolveFlight = NSLock()

    private static func rememberedContainer(for bundleID: String) -> String? {
        resolvedLock.lock()
        if !resolvedLoaded {
            resolvedCache = (UserDefaults.standard.dictionary(forKey: resolvedKey) as? [String: String]) ?? [:]
            resolvedLoaded = true
        }
        let hit = resolvedCache[bundleID]
        resolvedLock.unlock()
        return hit
    }

    private static func rememberContainer(_ path: String, for bundleID: String) {
        resolvedLock.lock()
        resolvedCache[bundleID] = path
        UserDefaults.standard.set(resolvedCache, forKey: resolvedKey)
        resolvedLock.unlock()
    }

    static func container(for bundleID: String) -> String? {
        resolveFlight.lock()
        defer { resolveFlight.unlock() }

        // The path is stable for the life of an install; one grant is the
        // proof. A reinstall hands out a new UUID, and a stale path that still
        // looks plausible would otherwise fail every write.
        if let cached = rememberedContainer(for: bundleID), plausibleContainer(cached) {
            let handle = SandboxAccess.ensure(cached)
            if handle >= 0 {
                SandboxAccess.release(handle)
                return cached
            }
        }
        if let resolved = resolveContainer(for: bundleID) {
            rememberContainer(resolved, for: bundleID)
            return resolved
        }
        return nil
    }

    private static func resolveContainer(for bundleID: String) -> String? {
        let started = DispatchTime.now().uptimeNanoseconds
        func elapsed() -> Int {
            Int((DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
        }
        func hit(_ path: String, _ source: String) -> String {
            Diagnostics.log(.sandbox, "resolve \(bundleID) · \(source) · \(elapsed()) ms · \(path)")
            return path
        }

        if let own = Bundle.main.bundleIdentifier, own == bundleID {
            let home = NSHomeDirectory()
            if usableContainer(home) { return hit(home, "propio") }
        }

        // iOS 26 goes through 3105's resolver first: container manager, then
        // one metadata scan of the app-data root. That is the path verified
        // across 26.0-26.6; the rest of the ladder stays as a fallback and
        // for 27.x.
        if SandboxAccess.backend == .badQuery,
           let path = ThreeOneOSContainerStore.resolve(bundleID: bundleID) {
            return hit(path, "3105")
        }

        // On 27.2+ the container manager's identifier map is the live source
        // and lsd can keep a tombstoned path.
        if SandboxAccess.backend == .worseQuery {
            if let path = SandboxAccess.identifierPaths()[bundleID], usableContainer(path) {
                return hit(path, "mapa")
            }
            if let path = SandboxAccess.pathIdentifiers().first(where: { $0.value == bundleID })?.key,
               usableContainer(path) {
                return hit(path, "mapa inverso")
            }
        }

        // The container manager answers per identifier, activates the sandbox
        // extension for the path, and costs one XPC round-trip. This is the
        // route TryStore takes first on 26.x; asking MobileInstallation for the
        // whole installed-app table before it blocked the first apply for
        // minutes, and LaunchServices was already answering anyway.
        if let path = MCMContainer.path(for: bundleID), plausibleContainer(path) {
            return hit(path, "mcm")
        }
        if !MCMContainer.lastError.isEmpty {
            Diagnostics.log(.sandbox, "mcm \(bundleID) · \(MCMContainer.lastError)")
        }

        // MobileInstallation carries the data container in its own metadata,
        // so it costs no grant and no directory listing. On 26.x this is the
        // one table that still names the container after the container
        // manager refuses the lookup; asking it first for a single bundle is
        // one dictionary read, not the whole catalog.
        if let path = InstalledApps.containerPath(for: bundleID), plausibleContainer(path) {
            return hit(path, "mobileinstallation")
        }

        // LaunchServices answers from metadata, with no grant and no walk.
        // Read it before the on-disk store: locating that store means listing
        // daemon caches, and on 26.x the fallback for a refused listing is a
        // volume walk measured in minutes.
        if let path = SystemContainer.path(for: bundleID), plausibleContainer(path) {
            return hit(path, "launchservices")
        }

        if let path = LaunchServicesCatalog.containerPath(for: bundleID) {
            let usable = plausibleContainer(path)
            Diagnostics.log(.sandbox, "lsd \(bundleID) · \(elapsed()) ms · \(usable ? "usable" : "sin acceso") · \(path)")
            if usable { return path }
        }

        // The directory walk is cheap once the root grant is active, and the
        // identifier maps were already tried on 27.x. On bad_query the scan
        // ran right after MCM, so this is only the worse_query fallback.
        if SandboxAccess.backend != .badQuery,
           let path = scanContainers(for: bundleID) {
            return hit(path, "barrido")
        }

        // Last resort: enumerate the app containers once, then match by xattr,
        // preference file or metadata plist. On bad_query the parent grant is
        // refused, so the UUIDs come from the inode walk; the result is cached
        // and the next apply never pays for it again.
        if let match = ContainerSweep.locate(bundles: [bundleID]) {
            return hit(match.path, "inodo/xattr \(match.evidence)")
        }

        if SandboxAccess.backend == .worseQuery,
           let path = SandboxAccess.identifierPaths()[bundleID], plausibleContainer(path) {
            return hit(path, "mapa tardío")
        }

        Diagnostics.log(
            .sandbox,
            "resolve \(bundleID) · sin ruta · \(elapsed()) ms · barrido \(ContainerSweep.lastCount)/\(ContainerSweep.lastCeiling) · \(ContainerSweep.lastReport)"
        )
        return nil
    }

    /// Grants the deepest ancestor of `path` that already exists.
    ///
    /// Every package writes under `Documents/contentcache/...`, six folders
    /// deep, and a fresh install has none of them. `bad_query` can only issue
    /// a token for a path that exists, so asking for the folder the install is
    /// about to create was refused by the daemon and paid one XPC round-trip
    /// per level, per package. One token on the nearest existing ancestor
    /// covers the whole subtree: the mkdirs and the write stay plain syscalls.
    private static func grantAncestor(of path: String, into held: inout [Int64]) -> Bool {
        if SandboxFS.isWritable(path) { return true }
        var cursor = normalisedForGrant(path)
        while true {
            if SandboxFS.exists(cursor) {
                let handle = SandboxAccess.ensure(cursor)
                if handle >= 0 {
                    if handle > 0 { held.append(handle) }
                    return true
                }
            }
            let parent = (cursor as NSString).deletingLastPathComponent
            guard parent != cursor, !parent.isEmpty else { return false }
            cursor = parent
        }
    }

    private static func normalisedForGrant(_ path: String) -> String {
        path.hasSuffix("/") && path.count > 1 ? String(path.dropLast()) : path
    }

    private static func scanContainers(for bundleID: String) -> String? {
        // 3105 does exactly this once the escape is active: one traversal
        // grant on the parent, then every identity plist read directly. No
        // per-container query, no MCM, no inode walk.
        let handle = SandboxAccess.ensure(applicationRoot)
        defer { SandboxAccess.release(handle) }
        for entry in SandboxFS.list(applicationRoot) where entry.isDirectory {
            let metadata = entry.path + "/" + ContainerMetadata.fileName
            if let data = SandboxFS.read(metadata, limit: 64 * 1024),
               let identifier = ContainerMetadata.identifier(from: data) {
                if identifier == bundleID { return entry.path }
                continue
            }
            // Some 26.x builds no longer keep the metadata plist. The
            // preference file and the saved application state carry the
            // bundle name verbatim and are exact matches, which is the
            // same inference 3105 uses after its metadata pass.
            if SandboxFS.exists(entry.path + "/Library/Preferences/" + bundleID + ".plist") {
                return entry.path
            }
            if SandboxFS.exists(entry.path + "/Library/Saved Application State/" + bundleID + ".savedState") {
                return entry.path
            }
        }
        return nil
    }

    private static func usableContainer(_ path: String) -> Bool {
        // Only a data container qualifies. LSApplicationProxy also exposes
        // `containerURL`, and that one points at the .app bundle.
        guard plausibleContainer(path) else { return false }
        let canonical = path.hasPrefix("/var/") ? "/private" + path : path
        // Used only where access already exists (own container, worse_query
        // maps); every cross-app source goes through `plausibleContainer`.
        var info = stat()
        return lstat(canonical, &info) == 0 && (info.st_mode & S_IFMT) == S_IFDIR
    }

    /// The shape of a data container, without touching the filesystem.
    ///
    /// On bad_query the sandbox denies lstat on another app's container even
    /// when the container manager hands out the right path, so a probe that
    /// must succeed would reject every real answer. The path is metadata; the
    /// grant the install takes is what proves access.
    private static func plausibleContainer(_ path: String) -> Bool {
        let canonical = path.hasPrefix("/var/") ? "/private" + path : path
        guard canonical.hasPrefix("/private/var/mobile/Containers/Data/Application/") else {
            return false
        }
        // The directory name is a UUID on every build so far, but the filter
        // is not the place to insist: a renamed scheme would hide the game
        // while the path itself is still correct.
        let leaf = (canonical as NSString).lastPathComponent
        return !leaf.isEmpty && !leaf.contains(".")
    }

    /// Writes one marker inside the game's own Documents and removes it, so a
    /// failure names the step instead of hiding behind the share sheet.
    struct ProbeResult {
        let container: String?
        let writable: Bool
        let detail: String
    }

    static func probeDestination(bundleID: String) -> ProbeResult {
        guard let container = container(for: bundleID) else {
            let mapped = SandboxAccess.identifierPaths().count
            let listing = SandboxFS.list(applicationRoot)
            let readable = listing.filter(\.isDirectory).count
            let indexedPath = InstalledApps.containerPath(for: bundleID)
            let launched = SystemContainer.path(for: bundleID) != nil
            let managedPath = MCMContainer.path(for: bundleID)
            let managed = managedPath != nil
            let managerError = MCMContainer.lastError
            let rootGrant = SandboxAccess.ensure(applicationRoot)
            if rootGrant >= 0 { SandboxAccess.release(rootGrant) }
            var indexedGrant: Int64 = -1
            if let indexedPath {
                indexedGrant = SandboxAccess.ensure(indexedPath)
                if indexedGrant >= 0 { SandboxAccess.release(indexedGrant) }
            }
            let swept = ContainerSweep.lastCount
            let store = LaunchServicesCatalog.summary()
            return ProbeResult(
                container: nil,
                writable: false,
                detail: "Contenedor de \(bundleID) no encontrado · mapa \(mapped) · MI \(indexedPath != nil ? "sí" : "no") token \(indexedGrant) · lsd \(store) · barrido \(swept)/\(ContainerSweep.lastCeiling) · LS \(launched ? "sí" : "no") · MCM \(managed ? "sí" : "no") \(managerError) · Data/Application \(readable)/\(listing.count) · token \(rootGrant)."
            )
        }
        let target = (container as NSString).appendingPathComponent("Documents/.nexium-probe")
        let handle = SandboxAccess.ensure(container)
        defer { SandboxAccess.release(handle) }

        let marker = Data("nexium".utf8)
        let wrote = SandboxFS.write(marker, to: target)
        let read = SandboxFS.read(target, limit: 64)
        let removed = SandboxFS.remove(target)

        let detail: String
        if wrote, read == marker, removed {
            detail = "Escritura y borrado confirmados en \(bundleID)."
        } else if !wrote {
            detail = "Contenedor localizado, escritura rechazada."
        } else if read != marker {
            detail = "Escritura hecha, la relectura no coincide."
        } else {
            detail = "Escritura hecha, no se pudo borrar la prueba."
        }
        return ProbeResult(container: container, writable: wrote && read == marker && removed, detail: detail)
    }

    // MARK: - Install

    /// Deletes nothing up front: rules overwrite their target, directories are
    /// created, and every originals is backed up first. A path that escapes the
    /// container is refused by the decoder before we get here.
    static func install(
        packageURL: URL,
        preferredBundles: [String],
        expectedSHA: String? = nil
    ) -> Result<Report, Failure> {
        // Restore is deliberately not gated: an expired key must still be
        // able to put the game's original files back.
        let grant = Entitlement.evaluate(fresh: true)
        guard case .granted = grant else {
            return .failure(.noLicense(grant.reason))
        }

        let decoded: PatchPayload.Decoded
        do {
            decoded = try PatchPayload.decode(packageURL, expectedSHA: expectedSHA)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return .failure(.write(packageURL.lastPathComponent, message))
        }

        let project = decoded.project
        let packageID = decoded.packageID.uuidString

        // Handles taken during the apply stay alive until the last write.
        var held: [Int64] = []
        defer {
            for handle in held { SandboxAccess.release(handle) }
        }

        // Resolve what the rules name first, then the aliases as fallback. The
        // old order asked the ladder for every alias on every apply, and an
        // alias that is not installed (freefireth on a MAX device) costs a
        // full MCM + index walk before it fails.
        var referenced: [String] = []
        for bundle in project.rules.map(\.bundleID) + project.directories.map(\.bundleID) {
            if !referenced.contains(bundle) { referenced.append(bundle) }
        }
        var wanted: [String] = []
        for bundle in referenced + preferredBundles + project.allBundleIdentifiers {
            if !bundle.isEmpty && !wanted.contains(bundle) { wanted.append(bundle) }
        }

        var resolved: [(String, String)] = []
        for bundle in wanted {
            guard let path = container(for: bundle) else { continue }
            if !resolved.contains(where: { $0.0 == path }) {
                resolved.append((path, bundle))
            }
            // One container answers every rule when they share a bundle id;
            // stop before the aliases trigger a second expensive miss.
            if referenced.allSatisfy({ $0 == bundle }) { break }
        }

        // Every identifier source can decline (MCM denied, MobileInstallation
        // empty, LaunchServices exposing only the bundle, lsd unreadable) while
        // the escape itself still grants containers. The package names the
        // exact game files it replaces, so a container that already holds one
        // of them is the right one even when its identity cannot be read.
        if resolved.isEmpty {
            let relatives = project.rules.map(\.relativePath) + project.directories.map(\.relativePath)
            if let match = ContainerSweep.locateByContent(relativePaths: relatives) {
                let bundle = preferredBundles.first
                    ?? project.allBundleIdentifiers.first
                    ?? "Free Fire"
                resolved.append((match.path, bundle))
                Diagnostics.log(.sandbox, "sin identidad · barrido por contenido → \(match.path)")
            }
        }

        guard var primary = resolved.first else {
            return .failure(.noContainer(preferredBundles.first ?? project.allBundleIdentifiers.first ?? "Free Fire"))
        }

        var root = primary.0
        // MCM's activated lease answers isWritable without a query, so the
        // first apply does not pay a bad_query round-trip at all. Only when
        // the lease was refused does the root token take over; a token on the
        // container alone is what 26.5 would not write through.
        var handle: Int64 = SandboxFS.isWritable(root) ? 0 : -1
        if handle < 0, SandboxAccess.backend == .badQuery {
            let rootHandle = SandboxAccess.grant(ContainerSweep.applicationRoot)
            if rootHandle > 0 { held.append(rootHandle) }
            if rootHandle >= 0, SandboxFS.isWritable(root) {
                handle = 0
                Diagnostics.log(.sandbox, "bad_query raíz cubre \(root)")
            } else {
                handle = SandboxAccess.ensure(root)
            }
        } else if handle < 0 {
            handle = SandboxAccess.ensure(root)
        }
        if handle > 0 { held.append(handle) }
        if handle < 0, !SandboxFS.exists(root) {
            // lsd can keep a tombstoned path and MCM denies lookups on 27.0,
            // so a metadata answer may name a container that is gone. Sweep
            // for the install that actually holds the files this package
            // names — but only when the escape already covers the parent, or
            // the sweep itself pays a volume walk.
            let relatives = project.rules.map(\.relativePath) + project.directories.map(\.relativePath)
            let parent = SandboxAccess.ensure(ContainerSweep.applicationRoot)
            if parent > 0 { SandboxAccess.release(parent) }
            if parent >= 0,
               let match = ContainerSweep.locateByContent(relativePaths: relatives),
               match.path != root {
                Diagnostics.log(.sandbox, "sin grant en \(root) · barrido → \(match.path)")
                root = match.path
                primary = (root, primary.1)
                handle = SandboxAccess.ensure(root)
                if handle > 0 { held.append(handle) }
            }
        }
        if handle < 0, !SandboxFS.exists(root) {
            Diagnostics.log(.sandbox, "sin acceso a \(root) · grant \(handle)")
            return .failure(.noGrant(root))
        }

        let folder = backupFolder(for: packageID)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            return .failure(.backup(folder.path))
        }

        var manifest = Manifest(packageID: packageID, project: project.name, createdAt: Date(), entries: [])
        var createdDirectories: [String] = []

        for directory in project.directories {
            guard let base = resolved.first(where: { $0.1 == directory.bundleID })?.0 else {
                rollback(manifest, folder: folder)
                return .failure(.noContainer(directory.bundleID))
            }
            let target = (base as NSString).appendingPathComponent(directory.relativePath)
            let parent = (target as NSString).deletingLastPathComponent
            _ = grantAncestor(of: parent, into: &held)
            guard SandboxFS.createDirectory(target) else {
                rollback(manifest, folder: folder)
                return .failure(.write(target, "no se pudo crear la carpeta: \(String(cString: strerror(errno)))"))
            }
            createdDirectories.append(target)
        }

        var written: [String] = []

        for rule in project.rules {
            guard let base = resolved.first(where: { $0.1 == rule.bundleID })?.0 else {
                rollback(manifest, folder: folder)
                return .failure(.noContainer(rule.bundleID))
            }
            let target = (base as NSString).appendingPathComponent(rule.relativePath)
            let parent = (target as NSString).deletingLastPathComponent
            // The write stages a sibling and renames it over the target, so the
            // token has to cover the directory. A grant on the file alone would
            // let the rename fail after a successful backup.
            _ = grantAncestor(of: parent, into: &held)

            guard SandboxFS.createDirectory(parent) else {
                rollback(manifest, folder: folder)
                return .failure(.write(parent, "no se pudo crear la carpeta: \(String(cString: strerror(errno)))"))
            }

            let existed = SandboxFS.exists(target)
            var backupPath: String?
            var originalDigest: String?
            if existed {
                let file = folder.appendingPathComponent(rule.id.uuidString + ".orig")
                // APFS clone: metadata + extents, no byte copy. The first
                // apply used to duplicate every original before writing,
                // which is where the one-to-three minutes went on a cold
                // install. Fall back to a real copy only if the clone is
                // refused (different volume, sandbox, non-APFS).
                let cloned = SandboxFS.clone(from: target, to: file.path)
                if cloned, let streamed = CryptoBox.sha256Hex(fileAt: URL(fileURLWithPath: target)) {
                    backupPath = file.path
                    originalDigest = streamed
                } else {
                    try? FileManager.default.removeItem(at: file)
                    guard let original = SandboxFS.read(target, limit: readLimit) else {
                        rollback(manifest, folder: folder)
                        return .failure(.backup(target))
                    }
                    do {
                        try original.write(to: file, options: .atomic)
                    } catch {
                        rollback(manifest, folder: folder)
                        return .failure(.backup(target))
                    }
                    backupPath = file.path
                    originalDigest = digest(of: original)
                }
            }

            manifest.entries.append(
                Manifest.Entry(
                    ruleID: rule.id.uuidString,
                    bundleID: rule.bundleID,
                    relativePath: rule.relativePath,
                    target: target,
                    existed: existed,
                    backup: backupPath,
                    originalSHA256: originalDigest,
                    appliedSHA256: digest(of: rule.replacementData)
                )
            )
            guard persist(manifest, folder: folder) else {
                rollback(manifest, folder: folder)
                return .failure(.backup(folder.path))
            }

            guard SandboxFS.replace(rule.replacementData, at: target) else {
                rollback(manifest, folder: folder)
                return .failure(.write(target, "escritura rechazada"))
            }

            guard
                let check = SandboxFS.read(target, limit: max(1, rule.replacementData.count + 1)),
                Data(SHA256.hash(data: check)) == Data(SHA256.hash(data: rule.replacementData))
            else {
                rollback(manifest, folder: folder)
                return .failure(.verify(target))
            }
            written.append(target)
        }

        return .success(
            Report(
                project: project.name,
                container: root,
                bundleID: primary.1,
                files: written,
                directories: createdDirectories,
                backup: folder.path
            )
        )
    }

    // MARK: - Restore

    static func hasBackup(packageID: String) -> Bool {
        FileManager.default.fileExists(atPath: backupFolder(for: packageID).appendingPathComponent(manifestName).path)
    }

    /// Puts every original byte back and removes files that did not exist
    /// before the apply. The manifest stays until every entry succeeded, so a
    /// failed restore can be retried instead of leaving a half state.
    static func restore(packageID: String) -> Result<Int, Failure> {
        let folder = backupFolder(for: packageID)
        guard
            let data = try? Data(contentsOf: folder.appendingPathComponent(manifestName)),
            let manifest = try? decoder.decode(Manifest.self, from: data)
        else {
            return .failure(.noBackup(packageID))
        }

        var restored = 0
        var held: [Int64] = []
        defer {
            for handle in held { SandboxAccess.release(handle) }
        }
        for entry in manifest.entries.reversed() {
            _ = grantAncestor(of: (entry.target as NSString).deletingLastPathComponent, into: &held)

            if entry.existed {
                guard
                    let backup = entry.backup,
                    let bytes = try? Data(contentsOf: URL(fileURLWithPath: backup)),
                    let expected = entry.originalSHA256,
                    digest(of: bytes) == expected
                else {
                    return .failure(.restore(entry.target))
                }
                guard SandboxFS.replace(bytes, at: entry.target) else {
                    return .failure(.restore(entry.target))
                }
                guard
                    let check = SandboxFS.read(entry.target, limit: max(1, bytes.count + 1)),
                    digest(of: check) == expected
                else {
                    return .failure(.restore(entry.target))
                }
            } else {
                _ = SandboxFS.remove(entry.target)
            }
            restored += 1
        }

        try? FileManager.default.removeItem(at: folder)
        return .success(restored)
    }

    // MARK: - Verify

    struct VerifyReport {
        let checked: Int
        let target: String
    }

    /// Reads every file this package wrote and compares it to the digest
    /// recorded at apply time. This is the only honest answer to whether the
    /// patch is active: no loader, no journal from another app, just the bytes
    /// inside the game's container right now.
    static func verify(packageID: String) -> Result<VerifyReport, Failure> {
        let folder = backupFolder(for: packageID)
        guard
            let data = try? Data(contentsOf: folder.appendingPathComponent(manifestName)),
            let manifest = try? decoder.decode(Manifest.self, from: data)
        else {
            return .failure(.noBackup(packageID))
        }

        var held: [Int64] = []
        defer {
            for handle in held { SandboxAccess.release(handle) }
        }

        var checked = 0
        var unverifiable = 0
        for entry in manifest.entries {
            _ = grantAncestor(of: (entry.target as NSString).deletingLastPathComponent, into: &held)
            guard let expected = entry.appliedSHA256, !expected.isEmpty else {
                unverifiable += 1
                continue
            }
            guard
                let bytes = SandboxFS.read(entry.target, limit: readLimit),
                digest(of: bytes) == expected
            else {
                return .failure(.verify(entry.target))
            }
            checked += 1
        }
        if checked == 0 {
            return .failure(.noBackup(manifest.project + (unverifiable > 0 ? " (aplicado antes de la 57)" : "")))
        }
        return .success(VerifyReport(checked: checked, target: manifest.entries.first?.target ?? ""))
    }

    // MARK: - Backup plumbing

    private static var applicationSupport: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
    }

    private static func backupFolder(for packageID: String) -> URL {
        applicationSupport
            .appendingPathComponent("nexium", isDirectory: true)
            .appendingPathComponent("backups", isDirectory: true)
            .appendingPathComponent(packageID.uppercased(), isDirectory: true)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private static func persist(_ manifest: Manifest, folder: URL) -> Bool {
        guard let data = try? encoder.encode(manifest) else { return false }
        return (try? data.write(to: folder.appendingPathComponent(manifestName), options: .atomic)) != nil
    }

    private static func rollback(_ manifest: Manifest, folder: URL) {
        for entry in manifest.entries.reversed() {
            if entry.existed {
                guard
                    let backup = entry.backup,
                    let bytes = try? Data(contentsOf: URL(fileURLWithPath: backup))
                else {
                    continue
                }
                _ = SandboxAccess.ensure((entry.target as NSString).deletingLastPathComponent)
                _ = SandboxFS.write(bytes, to: entry.target)
            } else {
                _ = SandboxFS.remove(entry.target)
            }
        }
        try? FileManager.default.removeItem(at: folder)
    }

    private static func digest(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
