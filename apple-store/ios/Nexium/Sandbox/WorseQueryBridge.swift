import Foundation
import Darwin

/// Swift surface over the vendored worse_query escape.
///
/// worse_query (Taj C / forcequitOS, GPL-3.0-or-later) resolves the App Group
/// container bookmark, swaps `Library/Caches` for a controlled pointer and asks
/// `container_query` for paths the sandbox would otherwise refuse. The returned
/// `sandbox_extension_consume` token is the grant; every call after that is
/// ordinary POSIX.
///
/// It needs the App Group entitlement and iOS 17.0 – 27.x. When either is
/// missing `available` is false and the caller must not pretend otherwise.
enum WorseQueryEscape {
    struct Entry {
        let name: String
        let path: String
        let isDirectory: Bool
        let size: Int
    }

    struct Probe {
        let available: Bool
        let appGroup: String?
        let osSupported: Bool
        let groupGranted: Bool
        let containerListable: Bool
        let detail: String
    }

    // MARK: - Capability

    static var appGroup: String? {
        guard let raw = worse_query_app_group() else { return nil }
        return raw as String
    }

    static var available: Bool {
        worse_query_available()
    }

    /// worse_query covers 17.0 – 27.x. The version gate is advisory: the real
    /// answer is `available`, which needs the signed group.
    static func osSupported(major: Int, minor: Int, patch: Int) -> Bool {
        if major < 17 { return false }
        if major > 27 { return false }
        return true
    }

    // MARK: - Grants

    static func recover() -> Bool {
        worse_query_recover()
    }

    @discardableResult
    static func grant(_ path: String) -> Int64 {
        let clean = normalised(path)
        guard !clean.isEmpty else { return -1 }
        return clean.withCString { worse_query_grant($0) }
    }

    static func release(_ handle: Int64) {
        guard handle >= 0 else { return }
        worse_query_release(handle)
    }

    static func forgetAll() {
        worse_query_forget_all()
    }

    // MARK: - Container maps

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

    // MARK: - Filesystem, after a grant

    static func isWritable(_ path: String) -> Bool {
        let clean = normalised(path)
        return access(clean, W_OK) == 0
    }

    static func exists(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: normalised(path), isDirectory: &isDirectory)
    }

    static func list(_ path: String) -> [Entry] {
        let clean = normalised(path)
        guard
            let names = try? FileManager.default.contentsOfDirectory(atPath: clean)
        else {
            return []
        }
        return names.compactMap { name in
            let full = (clean as NSString).appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            FileManager.default.fileExists(atPath: full, isDirectory: &isDirectory)
            let attributes = try? FileManager.default.attributesOfItem(atPath: full)
            let size = (attributes?[.size] as? NSNumber)?.intValue ?? 0
            return Entry(name: name, path: full, isDirectory: isDirectory.boolValue, size: size)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// POSIX read, not FileHandle: a sandbox extension token covers the fd
    /// returned by `open` even when Foundation's higher layers refuse the path.
    static func read(_ path: String, limit: Int = 1 << 20) -> Data? {
        let clean = normalised(path)
        let fd = open(clean, O_RDONLY)
        guard fd >= 0 else { return nil }
        defer { close(fd) }

        let cap = max(1, limit)
        var data = Data()
        data.reserveCapacity(min(cap, 1 << 16))
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)

        while data.count < cap {
            let want = min(buffer.count, cap - data.count)
            let got = buffer.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return 0 }
                return Darwin.read(fd, base, want)
            }
            if got <= 0 { break }
            data.append(contentsOf: buffer[0..<got])
            if got < want { break }
        }
        return data
    }

    /// Plain `open` + `write`. `Data.write(options: .atomic)` renames a temp
    /// file into place, and that rename is the first thing a container
    /// extension refuses, which is how an apply used to die halfway through.
    @discardableResult
    static func write(_ data: Data, to path: String) -> Bool {
        let clean = normalised(path)
        let parent = (clean as NSString).deletingLastPathComponent
        if !parent.isEmpty {
            try? FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
        }

        let fd = open(clean, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        guard !data.isEmpty else { return true }

        let ok: Bool = data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return false }
            var offset = 0
            while offset < raw.count {
                let wrote = Darwin.write(fd, base.advanced(by: offset), raw.count - offset)
                if wrote <= 0 { return false }
                offset += wrote
            }
            return true
        }
        guard ok else { return false }
        _ = fsync(fd)
        return true
    }

    /// Deletes a file the restore path created; grants the parent first so the
    /// sandbox extension covers the unlink as well.
    @discardableResult
    static func remove(_ path: String) -> Bool {
        let clean = normalised(path)
        let parent = (clean as NSString).deletingLastPathComponent
        if !parent.isEmpty {
            _ = grant(parent)
        }
        do {
            try FileManager.default.removeItem(atPath: clean)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Probe

    /// Cheap: it exercises the real query on the App Group first. Call off the
    /// main thread; the container query is not free.
    static func probe() -> Probe {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let supported = osSupported(
            major: version.majorVersion,
            minor: version.minorVersion,
            patch: version.patchVersion
        )
        let group = appGroup
        guard supported else {
            return Probe(
                available: false,
                appGroup: group,
                osSupported: false,
                groupGranted: false,
                containerListable: false,
                detail: "iOS \(version.majorVersion).\(version.minorVersion) fuera del rango de worse_query."
            )
        }
        guard let group else {
            return Probe(
                available: false,
                appGroup: nil,
                osSupported: true,
                groupGranted: false,
                containerListable: false,
                detail: "Falta el App Group en la firma; worse_query no puede pedir tokens."
            )
        }

        var groupGranted = false
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) {
            let handle = grant(url.path)
            groupGranted = handle >= 0
            release(handle)
        }

        let root = "/private/var/mobile/Containers"
        let rootHandle = grant(root)
        if rootHandle >= 0 { release(rootHandle) }
        let listable = !list("/private/var/mobile/Containers/Data/Application").isEmpty

        let detail = groupGranted
            ? "worse_query activo · \(group)"
            : "worse_query sin token: firma sin App Group utilizable"

        return Probe(
            available: groupGranted || listable,
            appGroup: group,
            osSupported: true,
            groupGranted: groupGranted,
            containerListable: listable,
            detail: detail
        )
    }

    // MARK: - Helpers

    private static func normalised(_ path: String) -> String {
        var clean = (path as NSString).standardizingPath
        if clean.hasSuffix("/") && clean.count > 1 {
            clean.removeLast()
        }
        return clean
    }
}
