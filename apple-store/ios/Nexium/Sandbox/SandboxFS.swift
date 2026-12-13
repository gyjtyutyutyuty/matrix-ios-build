import Darwin
import Foundation

/// Filesystem access after a grant from whichever backend is active.
///
/// POSIX, not FileHandle: a sandbox extension token covers the descriptor
/// returned by `open`, while Foundation's higher layers are the first thing a
/// container extension refuses. `Data.write(.atomic)` is avoided for the same
/// reason — its rename lands outside the token.
enum SandboxFS {
    struct Entry {
        let name: String
        let path: String
        let isDirectory: Bool
        let size: Int
    }

    static func isWritable(_ path: String) -> Bool {
        access(normalised(path), W_OK) == 0
    }

    static func exists(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: normalised(path), isDirectory: &isDirectory)
    }

    static func list(_ path: String) -> [Entry] {
        let clean = normalised(path)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: clean) else {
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

    @discardableResult
    static func write(_ data: Data, to path: String) -> Bool {
        let clean = normalised(path)
        let parent = (clean as NSString).deletingLastPathComponent
        if !parent.isEmpty {
            _ = SandboxAccess.grant(parent)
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

    @discardableResult
    static func remove(_ path: String) -> Bool {
        let clean = normalised(path)
        let parent = (clean as NSString).deletingLastPathComponent
        if !parent.isEmpty {
            _ = SandboxAccess.grant(parent)
        }
        do {
            try FileManager.default.removeItem(atPath: clean)
            return true
        } catch {
            return false
        }
    }

    private static func normalised(_ path: String) -> String {
        var clean = (path as NSString).standardizingPath
        if clean.hasSuffix("/") && clean.count > 1 {
            clean.removeLast()
        }
        return clean
    }
}
