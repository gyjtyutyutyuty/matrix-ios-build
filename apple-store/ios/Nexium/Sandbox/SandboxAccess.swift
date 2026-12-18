import Darwin
import Foundation

/// The access chain selected for this build.
enum SandboxBackend: String {
    case kernel
    case badQuery = "bad_query"
    case worseQuery = "worse_query"
    case unsupported

    var displayName: String { rawValue }

    var title: String {
        switch self {
        case .kernel: return "kernel"
        case .badQuery: return "bad_query"
        case .worseQuery: return "worse_query"
        case .unsupported: return "sin ruta"
        }
    }
}

/// One place for every sandbox grant.
///
/// Callers keep an opaque `Int64` handle and never branch per backend:
/// - `kernel` patches the process sandbox once, then every POSIX call works.
/// - `bad_query` and `worse_query` return a `sandbox_extension_consume` token.
///
/// `grant` returns a synthetic handle for the kernel backend so the same
/// `handle >= 0` contract holds everywhere.
enum SandboxAccess {
    struct ProbeReport {
        let backend: SandboxBackend
        let available: Bool
        let detail: String
    }

    private static let lock = NSLock()
    private static var cachedBackend: SandboxBackend?
    private static var cachedReady: Bool?

    // A handle is an opaque token, and the release call belongs to whoever
    // issued it. On 26.x a bad_query refusal can be covered by worse_query for
    // the same path, so the two backends can hand out handles in one apply.
    private static let handleLock = NSLock()
    private static var handleBackend: [Int64: SandboxBackend] = [:]
    // A refused grant can stall inside containermanagerd for a minute. Cache
    // the answer briefly so eight packages do not pay it eight times.
    private static let negativesLock = NSLock()
    private static var negatives: [String: (code: Int64, at: Date)] = [:]
    private static let negativeTTL: TimeInterval = 45
    // Set once worse_query grants a path bad_query refused: every later grant
    // in this launch goes straight to it instead of paying the refusal again.
    private static var promoted = false

    private static func remember(_ handle: Int64, _ backend: SandboxBackend) {
        guard handle > 0 else { return }
        handleLock.lock()
        handleBackend[handle] = backend
        handleLock.unlock()
    }

    // The chain is a one-shot per launch: once a grant exists every caller
    // goes straight to the write. `flight` also collapses the burst of taps a
    // user produces into a single run of the exploit.
    private static let flight = NSCondition()
    private static var inFlight = false
    private static var preparedOnce = false

    static var isSimulator: Bool {
#if targetEnvironment(simulator)
        true
#else
        false
#endif
    }

    static var version: (major: Int, minor: Int, patch: Int) {
        let value = ProcessInfo.processInfo.operatingSystemVersion
        return (value.majorVersion, value.minorVersion, value.patchVersion)
    }

    static var backend: SandboxBackend {
        lock.lock()
        defer { lock.unlock() }
        if let cachedBackend { return cachedBackend }
        let v = version
        let selected: SandboxBackend
        if ExploitSupportPolicy.supportsKernel(major: v.major, minor: v.minor, patch: v.patch) {
            selected = .kernel
        } else if ExploitSupportPolicy.supportsWorseQuery(major: v.major, minor: v.minor, patch: v.patch) {
            selected = .worseQuery
        } else if ExploitSupportPolicy.supportsBadQuery(major: v.major, minor: v.minor, patch: v.patch) {
            selected = .badQuery
        } else {
            selected = .unsupported
        }
        cachedBackend = selected
        return selected
    }

    /// 26.0-26.6 grants come from bad_query. When a grant is refused, the
    /// discovery code falls back to fsgetpath, which walks the whole volume:
    /// minutes on a cold device. The answer is read from the version, not from
    /// `backend`, because the walk must be skipped before the first grant
    /// exists and after a worse_query promotion inside bad_query.
    static var avoidsVolumeWalk: Bool {
        let v = version
        return ExploitSupportPolicy.supportsBadQuery(major: v.major, minor: v.minor, patch: v.patch)
    }

    static var isSupported: Bool { backend != .unsupported }

    /// Cheap capability check used by badges: the kernel chain answers from the
    /// ucred it already patched, worse_query answers with its App Group, and
    /// bad_query is version-gated until `activate()` runs.
    static var isAvailable: Bool {
        guard !isSimulator else { return false }
        switch backend {
        case .kernel: return sandbox_access_is_active() == 1
        case .badQuery: return true
        case .worseQuery: return WorseQueryEscape.available
        case .unsupported: return false
        }
    }

    /// The real answer: cached after `activate()` or the Settings probe.
    static var isReady: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cachedReady ?? false
    }

    static var appGroup: String? { WorseQueryEscape.appGroup }
    static var hasAppGroup: Bool { appGroup != nil }

    static func invalidate() {
        lock.lock()
        cachedReady = nil
        lock.unlock()
        negativesLock.lock()
        negatives.removeAll()
        negativesLock.unlock()
    }

    /// Heals an interrupted Library/Caches swap. Called once at launch.
    static func prepare() {
        guard backend == .worseQuery else { return }
        lock.lock()
        preparedOnce = true
        lock.unlock()
        if !WorseQueryEscape.recover() {
            Diagnostics.log(.sandbox, "worse_query: la recuperación de Caches no aplicó")
        }
    }

    /// Runs the chain for the selected backend. Never call on the main thread:
    /// the kernel path takes seconds and the device may hitch.
    @discardableResult
    static func activate() -> Bool {
        guard !isSimulator else { return cache(false) }

        flight.lock()
        if isReady {
            flight.unlock()
            return true
        }
        while inFlight {
            flight.wait()
            if isReady {
                flight.unlock()
                return true
            }
        }
        inFlight = true
        flight.unlock()

        let result = runChain()

        flight.lock()
        inFlight = false
        flight.broadcast()
        flight.unlock()
        return cache(result)
    }

    private static func runChain() -> Bool {
        switch backend {
        case .kernel:
            return activateKernel()
        case .badQuery:
            let handle = grant("/var/mobile/Containers/Data/Application")
            if handle >= 0 {
                release(handle)
                return true
            }
            return false
        case .worseQuery:
            prepareOnce()
            guard let group = appGroup,
                  let groupURL = FileManager.default.containerURL(
                    forSecurityApplicationGroupIdentifier: group
                  ) else { return false }
            // Same probe order as TryStore: the group container is the path
            // worse_query actually swaps, so prove it first, then the root.
            let groupHandle = grant(groupURL.path)
            if groupHandle >= 0 {
                release(groupHandle)
                return true
            }
            let handle = grant("/var/mobile/Containers/Data/Application")
            if handle >= 0 {
                release(handle)
                return true
            }
            return false
        case .unsupported:
            return false
        }
    }

    /// The Caches swap repair walks the group Library. Once per launch is
    /// enough: repeating it added seconds to every apply.
    private static func prepareOnce() {
        lock.lock()
        let already = preparedOnce
        preparedOnce = true
        lock.unlock()
        guard !already else { return }
        prepare()
    }

    /// Non-destructive probe, safe to call from the Settings button.
    static func probe() -> ProbeReport {
        if isSimulator {
            return ProbeReport(
                backend: backend,
                available: false,
                detail: "Simulador: sin cadena de sandbox; usa un dispositivo."
            )
        }
        switch backend {
        case .unsupported:
            return ProbeReport(
                backend: backend,
                available: false,
                detail: "Sin cadena para iOS \(version.major).\(version.minor).\(version.patch)."
            )
        case .kernel:
            let active = sandbox_access_is_active() == 1
            cache(active)
            return ProbeReport(
                backend: backend,
                available: active,
                detail: active
                    ? "kernel activo · lectura y escritura fuera del sandbox"
                    : "kernel inactivo · pulsa PROBAR ESCAPE para lanzar la cadena"
            )
        case .badQuery:
            let handle = grant("/var/mobile/Containers/Data/Application")
            let ok = handle >= 0
            if ok { release(handle) }
            cache(ok)
            return ProbeReport(
                backend: backend,
                available: ok,
                detail: ok
                    ? "bad_query activo · concesión sobre Data/Application"
                    : "bad_query rechazó la concesión."
            )
        case .worseQuery:
            guard let group = appGroup,
                  let groupURL = FileManager.default.containerURL(
                    forSecurityApplicationGroupIdentifier: group
                  ) else {
                cache(false)
                return ProbeReport(
                    backend: backend,
                    available: false,
                    detail: "Falta el App Group en la firma; pega la app con un perfil que lo incluya."
                )
            }
            let groupHandle = grant(groupURL.path)
            if groupHandle >= 0 {
                release(groupHandle)
                cache(true)
                return ProbeReport(
                    backend: backend,
                    available: true,
                    detail: "worse_query activo · App Group concedido · \(group)"
                )
            }
            let handle = grant("/var/mobile/Containers/Data/Application")
            let ok = handle >= 0
            if ok { release(handle) }
            cache(ok)
            return ProbeReport(
                backend: backend,
                available: ok,
                detail: ok
                    ? "worse_query activo · Data/Application concedido · \(group)"
                    : "worse_query con grupo \(group), sin token sobre Data/Application."
            )
        }
    }

    // MARK: - Grants

    @discardableResult
    static func grant(_ path: String) -> Int64 {
        guard !isSimulator else { return -1 }
        let clean = normalised(path)
        guard !clean.isEmpty else { return -1 }

        // A refused grant can cost a minute inside containermanagerd. One
        // package failing is enough; the other seven should not pay it again.
        negativesLock.lock()
        if let cached = negatives[clean], Date().timeIntervalSince(cached.at) < negativeTTL {
            negativesLock.unlock()
            return cached.code
        }
        negativesLock.unlock()

        let result = grantUncached(clean)
        negativesLock.lock()
        if result < 0 {
            negatives[clean] = (result, Date())
        } else {
            negatives.removeValue(forKey: clean)
        }
        negativesLock.unlock()
        return result
    }

    private static func grantUncached(_ clean: String) -> Int64 {
        switch backend {
        case .kernel:
            return sandbox_access_is_active() == 1 ? 0 : -1
        case .badQuery:
            // TryStore grants every path through bad_query directly. No
            // fallback state: a refused root grant must not make later
            // per-container grants skip the chain that actually works.
            if promoted, WorseQueryEscape.available {
                let alt = clean.withCString { worse_query_grant($0) }
                if alt >= 0 {
                    remember(alt, .worseQuery)
                    return alt
                }
            }
            var buffer = Array(clean.utf8CString)
            let handle = buffer.withUnsafeMutableBufferPointer { pointer in
                bad_query(pointer.baseAddress, true, nil, false)
            }
            if handle >= 0 {
                remember(handle, .badQuery)
                return handle
            }
            // 26.x can refuse a container that the group query still grants.
            // TryStore stops worse_query at 26.7, but the primitive is the
            // same container query the device already runs on 27, and the
            // signing profile carries the App Group. One attempt, healed after.
            let reason = bad_query_last_error().map { String(cString: $0) } ?? ""
            Diagnostics.log(
                .sandbox,
                "bad_query rechazó \(clean) · \(reason.isEmpty ? "sin detalle" : reason)"
            )
            guard WorseQueryEscape.available else { return handle }
            let alt = clean.withCString { worse_query_grant($0) }
            if alt >= 0 {
                promoted = true
                remember(alt, .worseQuery)
                Diagnostics.log(
                    .sandbox,
                    "bad_query rechazó \(clean) · worse_query concedió · se usa worse_query"
                )
                return alt
            }
            _ = WorseQueryEscape.recover()
            return handle
        case .worseQuery:
            // require_write: a read-only token used to pass verification and
            // then fail every rename, which read as "the escape did nothing".
            var handle = clean.withCString { worse_query_grant_ex($0, 1) }
            // -5: the App Group's Library/Caches is mid-swap (an interrupted
            // apply, or another app sharing the group). Heal once and retry.
            if handle == -5 {
                _ = worse_query_recover()
                handle = clean.withCString { worse_query_grant_ex($0, 1) }
            }
            if handle >= 0 {
                remember(handle, .worseQuery)
                return handle
            }
            // iOS 27.0 refuses the per-container query while the container
            // manager denies lookups. The shared parent still grants, and one
            // extension covers its whole subtree, so walk up until the path
            // the caller needs is actually writable.
            for parent in ancestors(of: clean) {
                let alt = parent.withCString { worse_query_grant_ex($0, 1) }
                guard alt >= 0 else { continue }
                if SandboxFS.isWritable(clean) {
                    remember(alt, .worseQuery)
                    Diagnostics.log(.sandbox, "worse_query: el padre \(parent) cubre \(clean)")
                    return alt
                }
                worse_query_release(alt)
            }
            Diagnostics.log(.sandbox, "worse_query rechazó \(clean) · código \(handle)")
            return handle
        case .unsupported:
            return -1
        }
    }

    /// A grant for `path` only when the process cannot already write there.
    /// A sandbox extension covers the whole subtree, so after the root grant
    /// every child path is a plain POSIX call instead of another swap
    /// round-trip through containermanagerd. That round-trip was the cost.
    static func ensure(_ path: String) -> Int64 {
        guard !isSimulator else { return -1 }
        if SandboxFS.isWritable(path) { return 0 }
        return grant(path)
    }

    static func release(_ handle: Int64) {
        guard handle > 0 else { return }
        handleLock.lock()
        let issuer = handleBackend.removeValue(forKey: handle) ?? backend
        handleLock.unlock()
        switch issuer {
        case .badQuery: bad_query_release(handle)
        case .worseQuery: worse_query_release(handle)
        case .kernel, .unsupported: break
        }
    }

    // MARK: - Container maps

    static func pathIdentifiers() -> [String: String] {
        guard backend == .worseQuery else { return [:] }
        return WorseQueryEscape.pathIdentifiers()
    }

    static func identifierPaths() -> [String: String] {
        guard backend == .worseQuery else { return [:] }
        return WorseQueryEscape.identifierPaths()
    }

    // MARK: - Internals

    private static func activateKernel() -> Bool {
        if sandbox_access_is_active() == 1 { return true }
        // A hooked process makes the kernel chain both unreliable and riskier;
        // refuse before any kernel write and leave the UI to report honestly.
        if JailbreakDetector.refusesKernelChainInInjectedProcess() { return false }
        Diagnostics.log(.sandbox, "kernel: lanzando kexploit_opa334…")
        let result = kexploit_opa334()
        guard result == 0 else {
            Diagnostics.log(.sandbox, "kernel: kexploit_opa334 devolvió \(result)")
            return false
        }
        let process = proc_self()
        guard process != 0 else {
            Diagnostics.log(.sandbox, "kernel: proc_self() devolvió 0")
            return false
        }
        let escaped = sandbox_escape(process)
        let active = sandbox_access_is_active() == 1
        Diagnostics.log(
            .sandbox,
            "kernel: sandbox_escape=\(escaped) activo=\(active ? "sí" : "no")"
        )
        return active
    }

    @discardableResult
    private static func cache(_ value: Bool) -> Bool {
        lock.lock()
        cachedReady = value
        lock.unlock()
        return value
    }

    /// Containers between `path` and the shared app-data root, nearest first.
    /// A sandbox extension for a directory covers its whole subtree, so the
    /// parent is a valid door when the per-container query is refused.
    private static func ancestors(of path: String) -> [String] {
        var cursor = normalised(path)
        if cursor.hasPrefix("/var/") { cursor = "/private" + cursor }
        let floor = "/private/var/mobile/Containers/Data/Application"
        var out: [String] = []
        while cursor.count > floor.count, cursor.hasPrefix(floor + "/") {
            cursor = (cursor as NSString).deletingLastPathComponent
            if cursor == floor || cursor.hasPrefix(floor + "/") {
                out.append(cursor)
            }
        }
        return out
    }

    private static func normalised(_ path: String) -> String {
        var clean = (path as NSString).standardizingPath
        if clean.hasSuffix("/") && clean.count > 1 {
            clean.removeLast()
        }
        return clean
    }
}
