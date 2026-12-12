import Foundation

/// Downloads TryStore `.TRYSTORE` packages through the edge.
///
/// The binary is authenticated twice: the request carries the usual HMAC
/// envelope, and the response must hash to the `sha256` pinned in the feed.
/// A tampered package never reaches the share sheet.
final class PatchService {
    static let shared = PatchService()

    private let client = APIClient.shared
    private let lock = NSLock()

    private var folderURL: URL? {
        let manager = FileManager.default
        guard let base = manager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = base.appendingPathComponent("NexiumPatches", isDirectory: true)
        if !manager.fileExists(atPath: folder.path) {
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    private func cachedFile(for patch: AimPatch) -> URL? {
        guard let folderURL else { return nil }
        let url = folderURL.appendingPathComponent(patch.file)
        guard
            FileManager.default.fileExists(atPath: url.path),
            let digest = CryptoBox.sha256Hex(fileAt: url),
            digest == patch.sha256
        else {
            return nil
        }
        return url
    }

    /// Cached or freshly downloaded package, verified against the feed hash.
    func package(for patch: AimPatch, licenseKey: String) async throws -> URL {
        if let cached = cachedFile(for: patch) {
            return cached
        }
        guard !licenseKey.isEmpty else {
            throw APIError.envelope("Activa una key para descargar parches.")
        }
        guard !patch.sha256.isEmpty else {
            throw APIError.envelope("Parche sin hash de verificación.")
        }

        let path = "\(S.patchPath)/\(patch.id)"
        let data = try await client.signedData(path: path, licenseKey: licenseKey)
        guard CryptoBox.sha256Hex(data) == patch.sha256 else {
            throw APIError.signature
        }
        guard let folderURL else {
            throw APIError.transport("Sin almacenamiento para parches.")
        }

        let url = folderURL.appendingPathComponent(patch.file)
        lock.lock()
        defer { lock.unlock() }
        try data.write(to: url, options: .atomic)
        return url
    }
}
