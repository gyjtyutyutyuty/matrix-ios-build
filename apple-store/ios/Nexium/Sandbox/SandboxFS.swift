import Darwin
import Foundation

/// Filesystem access after a grant from whichever backend is active.
///
/// POSIX only. A sandbox extension is consumed for a vnode, so `open`,
/// `readdir` and `mkdirat` are the calls that carry the token. Foundation's
/// path helpers re-resolve through its own layers and are the first thing a
/// container extension refuses, which is why a directory with a valid token
/// used to list as empty and every container lookup failed.
enum SandboxFS {
    struct Entry {
        let name: String
        let path: String
        let isDirectory: Bool
        let size: Int
    }

    static func isWritable(_ path: String) -> Bool {
        let clean = normalised(path)
        var st = stat()
        guard lstat(clean, &st) == 0 else { return false }
        if isDirectory(st.st_mode) {
            let fd = open(clean, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            guard fd >= 0 else { return false }
            defer { close(fd) }
            return faccessat(fd, ".", W_OK, 0) == 0
        }
        return access(clean, W_OK) == 0
    }

    static func exists(_ path: String) -> Bool {
        let clean = normalised(path)
        var st = stat()
        if lstat(clean, &st) == 0 { return true }
        let fd = open(clean, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { return false }
        close(fd)
        return true
    }

    static func list(_ path: String) -> [Entry] {
        let clean = normalised(path)
        let fd = open(clean, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { return [] }
        guard let dir = fdopendir(fd) else {
            close(fd)
            return []
        }
        defer { closedir(dir) }

        let handle = dirfd(dir)
        var entries: [Entry] = []
        while let raw = readdir(dir) {
            // Copy the field once: taking a pointer to the tuple while also
            // reading its size trips exclusivity.
            let name = withUnsafeBytes(of: raw.pointee.d_name) { buffer -> String in
                String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
            }
            guard !name.isEmpty, name != ".", name != ".." else { continue }

            var st = stat()
            let hasStat = name.withCString { fstatat(handle, $0, &st, AT_SYMLINK_NOFOLLOW) } == 0
            let full = (clean as NSString).appendingPathComponent(name)
            entries.append(
                Entry(
                    name: name,
                    path: full,
                    isDirectory: hasStat && isDirectory(st.st_mode),
                    size: hasStat ? Int(st.st_size) : 0
                )
            )
        }
        return entries.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func read(_ path: String, limit: Int = 1 << 20) -> Data? {
        let clean = normalised(path)
        let fd = open(clean, O_RDONLY | O_CLOEXEC)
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

    @discardableResult
    /// Copy-on-write copy on APFS. The backup must never pay a byte copy of
    /// a large game file on the first apply.
    static func clone(from source: String, to destination: String) -> Bool {
        let src = normalised(source)
        let dst = normalised(destination)
        guard !src.isEmpty, !dst.isEmpty else { return false }
        return clonefile(src, dst, 0) == 0
    }

    static func write(_ data: Data, to path: String) -> Bool {
        let clean = normalised(path)
        let parent = (clean as NSString).deletingLastPathComponent
        guard createDirectory(parent) else { return false }

        // The caller already holds a grant for the container. Asking again on
        // every write was one containermanagerd round-trip per file; only a
        // refused open, which means the token does not cover this parent, has
        // to pay for one.
        var fd = open(clean, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0o644)
        if fd < 0, errno == EACCES {
            let handle = SandboxAccess.grant(parent)
            if handle >= 0 { SandboxAccess.release(handle) }
            fd = open(clean, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0o644)
        }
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

    /// Same write shape as TryStore's `atomicWrite`: a staging file next to
    /// the target, the original's permissions and data-protection class
    /// carried over, one synchronise, then `rename`. The live file is never
    /// truncated, and the rename is atomic on APFS. A refused open or rename
    /// means the token does not cover this parent, so it is granted once and
    /// the step is retried.
    static func replace(_ data: Data, at path: String) -> Bool {
        let clean = normalised(path)
        let parent = (clean as NSString).deletingLastPathComponent
        guard createDirectory(parent) else { return false }

        func attempt(granted: Bool) -> Bool {
            if granted {
                let handle = SandboxAccess.grant(parent)
                if handle >= 0 { SandboxAccess.release(handle) }
            }
            let staging = parent + "/.matrix-patch-" + UUID().uuidString
            var mode: mode_t = 0o644
            var info = stat()
            if lstat(clean, &info) == 0 {
                mode = info.st_mode & 0o7777
            }

            let fd = open(staging, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, mode)
            guard fd >= 0 else { return false }

            let ok: Bool = data.withUnsafeBytes { raw in
                guard let base = raw.baseAddress else { return data.isEmpty }
                var offset = 0
                while offset < raw.count {
                    let wrote = Darwin.write(fd, base.advanced(by: offset), raw.count - offset)
                    if wrote <= 0 { return false }
                    offset += wrote
                }
                return true
            }
            guard ok else {
                close(fd)
                _ = remove(staging)
                return false
            }
            _ = fsync(fd)
            close(fd)

            guard rename(staging, clean) == 0 else {
                _ = remove(staging)
                return false
            }
            return true
        }

        if attempt(granted: false) { return true }
        return attempt(granted: true)
    }

    /// Creates the exact path first, then falls back to the mkdirat walk only
    /// when the extension does not cover a parent.
    @discardableResult
    static func createDirectory(_ path: String) -> Bool {
        let clean = normalised(path)
        guard clean != "/", !clean.isEmpty else { return true }

        var st = stat()
        if lstat(clean, &st) == 0 { return isDirectory(st.st_mode) }

        // A container extension covers the target path; walking from `/`
        // re-opens components the extension does not cover and is what made
        // 26.5 return "no se pudo crear la carpeta" on folders that already
        // exist. Try the exact path first and treat EEXIST as success.
        if mkdir(clean, 0o755) == 0 { return true }
        if errno == EEXIST {
            return lstat(clean, &st) == 0 ? isDirectory(st.st_mode) : true
        }

        let parent = (clean as NSString).deletingLastPathComponent
        if parent != clean, !parent.isEmpty, createDirectory(parent) {
            if mkdir(clean, 0o755) == 0 { return true }
            if errno == EEXIST { return true }
        }

        // Last resort: the mkdirat walk, for the cases where the grant only
        // covers `/` traversal.
        var fd = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { return false }
        for part in clean.split(separator: "/").map(String.init) {
            var child = part.withCString {
                openat(fd, $0, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
            }
            if child < 0 {
                let made = part.withCString { mkdirat(fd, $0, 0o755) }
                if made != 0 && errno != EEXIST {
                    close(fd)
                    return false
                }
                child = part.withCString {
                    openat(fd, $0, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
                }
            }
            close(fd)
            guard child >= 0 else { return false }
            fd = child
        }
        close(fd)
        return true
    }


    @discardableResult
    static func remove(_ path: String) -> Bool {
        let clean = normalised(path)
        let parent = (clean as NSString).deletingLastPathComponent
        _ = SandboxAccess.grant(parent)
        if unlink(clean) == 0 { return true }
        return rmdir(clean) == 0
    }

    private static func isDirectory(_ mode: mode_t) -> Bool {
        (mode & mode_t(S_IFMT)) == mode_t(S_IFDIR)
    }

    private static func normalised(_ path: String) -> String {
        var clean = (path as NSString).standardizingPath
        if clean.hasSuffix("/") && clean.count > 1 {
            clean.removeLast()
        }
        return clean
    }
}
