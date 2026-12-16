import Darwin
import Foundation

/// iOS 26 container resolver, ported from 3105's `ContainerStore`.
///
/// The structure is kept deliberately close to the original because that is
/// the code verified across 26.0-26.6: ask the container manager for the
/// bundle, and when it declines, enumerate the app-data root once and read
/// each container's identity plist directly. The escape is already active
/// when this runs, so the raw reads succeed without a per-container query.
enum ThreeOneOSContainerStore {
    /// 3105 uses the `/var` spelling for both the grant and the reads.
    static let appDataRoot = "/var/mobile/Containers/Data/Application"

    /// 3105's `resolveAppContainerPath`.
    static func resolve(bundleID: String) -> String? {
        guard isValidBundleIdentifier(bundleID) else { return nil }

        var error: NSString?
        if let path = MCMActivateContainerPath(2, bundleID, false, &error),
           isApplicationContainerPath(path) {
            return canonical(path)
        }
        return metadataScan(bundleID: bundleID)
    }

    /// 3105's `resolveAppContainerPathByMetadataScan`: enumerate the root,
    /// then read each container's identity. The preference file and the saved
    /// application state are the same fallback 3105's `inferredApp` uses when
    /// the metadata plist is gone.
    static func metadataScan(bundleID: String) -> String? {
        let directories = enumerateDirectories(path: appDataRoot)
        guard !directories.isEmpty else { return nil }

        for directory in directories {
            let leaf = (directory as NSString).lastPathComponent
            guard UUID(uuidString: leaf) != nil else { continue }

            if let identifier = readMetadata(containerPath: directory),
               identifier == bundleID {
                return directory
            }
            if FileManager.default.fileExists(
                atPath: directory + "/Library/Preferences/" + bundleID + ".plist"
            ) {
                return directory
            }
            if FileManager.default.fileExists(
                atPath: directory + "/Library/Saved Application State/" + bundleID + ".savedState"
            ) {
                return directory
            }
        }
        return nil
    }

    /// 3105's `enumerateDirectories`: a plain listing under one traversal
    /// grant, then the inode walk when the listing is refused.
    static func enumerateDirectories(path: String, maxInode: Int64 = 16_000_000) -> [String] {
        let clean = path.hasSuffix("/") ? String(path.dropLast()) : path
        guard clean.hasPrefix("/") else { return [] }

        let handle = SandboxAccess.grant(clean)
        defer {
            if handle >= 0 { SandboxAccess.release(handle) }
        }

        if let names = try? FileManager.default.contentsOfDirectory(atPath: clean),
           !names.isEmpty {
            return names.map { (clean as NSString).appendingPathComponent($0) }
        }

        let ceiling = Pathleak.dynamicMaxInode(directory: clean, ceiling: UInt64(maxInode))
        return Pathleak.list(directory: clean, maxInode: ceiling).map { leaked -> String in
            let leaf = (leaked as NSString).lastPathComponent
            return (clean as NSString).appendingPathComponent(leaf)
        }
    }

    /// 3105's `readContainerMetadata`.
    static func readMetadata(containerPath: String) -> String? {
        let path = (containerPath as NSString)
            .appendingPathComponent(ContainerMetadata.fileName)
        guard let data = SandboxFS.read(path, limit: 64 * 1024) else { return nil }
        return ContainerMetadata.identifier(from: data)
    }

    // MARK: - 3105 shape checks

    static func isApplicationContainerPath(_ path: String) -> Bool {
        let canonical = canonical(path)
        let root = canonical(appDataRoot)
        guard canonical.hasPrefix(root + "/") else { return false }
        return UUID(uuidString: (canonical as NSString).lastPathComponent) != nil
    }

    static func canonical(_ path: String) -> String {
        if path == "/var" || path.hasPrefix("/var/") {
            return "/private" + path
        }
        return path
    }

    /// 3105's `PatchPathValidator.canonicalBundleIdentifier`.
    static func isValidBundleIdentifier(_ value: String) -> Bool {
        guard !value.isEmpty, value.count <= 255 else { return false }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")
        return value.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}
