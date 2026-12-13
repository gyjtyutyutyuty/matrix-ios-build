import Foundation

/// Thin Swift surface over the vendored hotd0g shim.
///
/// hotd0g (Simon Münch, GPL-3.0) resolves a bookmark through Siri Shortcuts'
/// XPC service without the access check its siblings have, then consumes the
/// returned sandbox extension. It covers iOS 15.0 through 27.3 and needs no
/// kernel primitive. Nexium only asks for the target container and the loader
/// inboxes; nothing else in the mobile tree is touched.
enum Hotd0gEscape {
    enum Route: String {
        case bookmark = "bookmark"
        case localFID = "fid"
        case photos = "photos"

        var label: String {
            switch self {
            case .bookmark: return "bookmark"
            case .localFID: return "fid"
            case .photos: return "photos"
            }
        }
    }

    struct Grant {
        let ok: Bool
        let route: Route
        let tokenClass: String
        let tokenBytes: Int
        let handle: Int64
        let gained: Bool
        let resolved: String
        let detail: String

        static let refused = Grant(
            ok: false,
            route: .bookmark,
            tokenClass: "none",
            tokenBytes: 0,
            handle: -1,
            gained: false,
            resolved: "",
            detail: "sin token"
        )

        var summary: String {
            guard ok else { return detail.isEmpty ? "sin token" : detail }
            return "\(route.label) · \(tokenClass) · \(tokenBytes) B"
        }
    }

    struct FileStatus {
        let exists: Bool
        let readable: Bool
        let writable: Bool
        let listable: Bool
        let entries: Int
        let errno: Int32

        static let missing = FileStatus(
            exists: false,
            readable: false,
            writable: false,
            listable: false,
            entries: -1,
            errno: 2
        )
    }

    struct Entry {
        let name: String
        let path: String
        let isDirectory: Bool
        let size: Int
    }

    struct Probe {
        let connected: Bool
        let containerListable: Bool
        let grant: Grant
        let detail: String
    }

    // MARK: - Log

    private static let logLock = NSLock()
    private static var logLines: [String] = []
    private static let logLimit = 60
    private static var loggerInstalled = false

    private static let grantLock = NSLock()
    private static var grantedPaths: [String: Grant] = [:]

    static var recentLog: [String] {
        logLock.lock()
        defer { logLock.unlock() }
        return logLines
    }

    private static func installLogger() {
        logLock.lock()
        let needed = !loggerInstalled
        loggerInstalled = true
        logLock.unlock()
        guard needed else { return }

        hd_set_logger { line in
            logLock.lock()
            logLines.append(line ?? "")
            if logLines.count > logLimit {
                logLines.removeFirst(logLines.count - logLimit)
            }
            logLock.unlock()
        }
    }

    // MARK: - XPC

    /// Opens the VoiceShortcuts connection. Returns false when the daemon
    /// refuses or does not answer; the shim already retries internally.
    static func connect() -> Bool {
        installLogger()
        let reply = dictionary(hd_connect())
        return reply["ok"] as? Bool ?? false
    }

    /// Route ladder, in the order that costs the least.
    ///
    /// 1. plain bookmark — the daemon resolves any mobile-owned path;
    /// 2. LocalStorage `fid=` — inode-addressed, needed when the bookmark is
    ///    refused on iOS 27;
    /// 3. PhotosFileProvider traversal — only under Media/Containers, and only
    ///    when iCloud Drive supplies a carrier bookmark.
    static func grant(_ path: String) -> Grant {
        installLogger()

        let normalized = (path as NSString).standardizingPath

        // The process may already own the path (its own container, or a
        // jailbreak token from an earlier launch). Do not ask the daemon then.
        if isWritable(normalized) {
            grantLock.lock()
            let cached = grantedPaths[normalized]
            grantLock.unlock()
            if let cached { return cached }
            return remember(
                Grant(
                    ok: true,
                    route: .bookmark,
                    tokenClass: "existing",
                    tokenBytes: 0,
                    handle: -1,
                    gained: false,
                    resolved: normalized,
                    detail: ""
                )
            )
        }

        let plain = dictionary(hd_grant(normalized))
        if plain["ok"] as? Bool == true, isWritable(normalized) {
            return remember(makeGrant(plain, route: .bookmark, path: normalized))
        }

        let fid = dictionary(hd_fid_grant(normalized))
        if fid["ok"] as? Bool == true, isWritable(normalized) {
            return remember(makeGrant(fid, route: .localFID, path: normalized))
        }

        // The traversal only accepts Media and Containers; skip the 8 s reply
        // window for every other path.
        let photos: [String: Any]
        if normalized.hasPrefix("/private/var/mobile/Media")
            || normalized.hasPrefix("/private/var/mobile/Containers") {
            photos = dictionary(hd_photos_grant(normalized))
        } else {
            photos = [:]
        }
        if photos["ok"] as? Bool == true, isWritable(normalized) {
            return remember(makeGrant(photos, route: .photos, path: normalized))
        }

        let detail = [
            plain["error"] as? String,
            (fid["detail"] as? String) ?? (fid["error"] as? String),
            photos["error"] as? String,
        ]
        .compactMap { $0 }
        .first { !$0.isEmpty } ?? "sin token"

        return Grant(
            ok: false,
            route: .bookmark,
            tokenClass: "none",
            tokenBytes: 0,
            handle: -1,
            gained: false,
            resolved: normalized,
            detail: detail
        )
    }

    private static func remember(_ grant: Grant) -> Grant {
        let key = (grant.resolved as NSString).standardizingPath
        grantLock.lock()
        grantedPaths[key] = grant
        grantLock.unlock()
        return grant
    }

    private static func makeGrant(_ raw: [String: Any], route: Route, path: String) -> Grant {
        Grant(
            ok: true,
            route: route,
            tokenClass: raw["tokenClass"] as? String ?? "none",
            tokenBytes: (raw["tokenBytes"] as? NSNumber)?.intValue ?? 0,
            handle: (raw["handle"] as? NSNumber)?.int64Value ?? -1,
            gained: raw["gainedAccess"] as? Bool ?? false,
            resolved: raw["resolvedPath"] as? String ?? path,
            detail: ""
        )
    }

    // MARK: - Filesystem, after the token is consumed

    static func status(_ path: String) -> FileStatus {
        let raw = dictionary(hd_status(path))
        guard !raw.isEmpty else { return .missing }
        return FileStatus(
            exists: raw["exists"] as? Bool ?? false,
            readable: raw["readable"] as? Bool ?? false,
            writable: raw["writable"] as? Bool ?? false,
            listable: raw["listable"] as? Bool ?? false,
            entries: (raw["entryCount"] as? NSNumber)?.intValue ?? -1,
            errno: (raw["errnoValue"] as? NSNumber)?.int32Value ?? 0
        )
    }

    static func isWritable(_ path: String) -> Bool {
        status(path).writable
    }

    static func list(_ path: String) -> [Entry] {
        let raw = dictionary(hd_list(path))
        guard let rows = raw["entries"] as? [[String: Any]] else { return [] }
        return rows.compactMap { row in
            guard let name = row["name"] as? String, let full = row["path"] as? String else { return nil }
            return Entry(
                name: name,
                path: full,
                isDirectory: row["isDir"] as? Bool ?? false,
                size: (row["size"] as? NSNumber)?.intValue ?? 0
            )
        }
    }

    static func read(_ path: String, limit: Int = 1 << 20) -> Data? {
        let raw = dictionary(hd_read(path, 0, UInt64(max(1, limit))))
        guard raw["ok"] as? Bool ?? false else { return nil }
        return raw["data"] as? Data
    }

    // MARK: - Diagnostic probe

    /// Connects and asks for the container parent once. Call off the main
    /// thread: the daemon has an 8 s reply budget.
    static func probe() -> Probe {
        let connected = connect()
        guard connected else {
            return Probe(
                connected: false,
                containerListable: false,
                grant: .refused,
                detail: "VoiceShortcuts no responde; reinicia el dispositivo."
            )
        }

        let root = "/private/var/mobile/Containers"
        let before = status(root)
        let grant = grant(root)
        let after = status(root)
        let detail = grant.ok
            ? "Contenedores \(after.listable ? "listos" : "sin listar") · \(grant.summary)"
            : "Sin token: \(grant.detail)"

        return Probe(
            connected: true,
            containerListable: after.listable || before.listable,
            grant: grant,
            detail: detail
        )
    }

    // MARK: - Bridging

    private static func dictionary(_ value: [AnyHashable: Any]?) -> [String: Any] {
        guard let value else { return [:] }
        return value.reduce(into: [String: Any]()) { result, item in
            guard let key = item.key as? String else { return }
            result[key] = item.value
        }
    }
}
