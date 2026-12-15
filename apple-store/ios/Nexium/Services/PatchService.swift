import Foundation

/// Downloads TryStore `.NEXIUM` packages through the edge.
///
/// The binary is authenticated twice: the request carries the usual HMAC
/// envelope, and the response must hash to the `sha256` pinned in the feed.
/// A tampered package never reaches the share sheet.
final class PatchService {
    static let shared = PatchService()

    private let client = APIClient.shared
    private let lock = NSLock()
    // The boot prefetch and the first tap ask for the same package. Both used
    // to open a request and the tap waited for its own copy while the
    // prefetch held the connection. One task per patch id; the second caller
    // awaits the download already in flight.
    private var downloads: [String: Task<URL, Error>] = [:]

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

    /// The package ships inside the app, so activation never waits on a
    /// download. A bundled file is only used when it hashes to the catalogue.
    private func bundledFile(for patch: AimPatch) -> URL? {
        let stem = (patch.file as NSString).deletingPathExtension
        for ext in ["NEXIUM", "TRYSTORE"] {
            guard let url = Bundle.main.url(forResource: stem, withExtension: ext) else { continue }
            guard let digest = CryptoBox.sha256Hex(fileAt: url), digest == patch.sha256 else { continue }
            return url
        }
        return nil
    }

    /// Pulls the catalogue once the license is warm so the first tap finds
    /// every package in Caches instead of waiting on the edge. Failures stay
    /// silent: the tap retries and reports its own error.
    func prefetch(_ patches: [AimPatch], licenseKey: String) async {
        guard !licenseKey.isEmpty else { return }
        for patch in patches {
            if cachedFile(for: patch) != nil { continue }
            _ = try? await package(for: patch, licenseKey: licenseKey)
        }
    }

    /// Bundled, cached or freshly downloaded, always verified against the
    /// catalogue hash before it can be applied.
    func package(for patch: AimPatch, licenseKey: String) async throws -> URL {
        if let bundled = bundledFile(for: patch) {
            return bundled
        }
        if let cached = cachedFile(for: patch) {
            return cached
        }
        guard !licenseKey.isEmpty else {
            throw APIError.envelope("Activa una key para descargar parches.")
        }
        guard !patch.sha256.isEmpty else {
            throw APIError.envelope("Parche sin hash de verificación.")
        }

        lock.lock()
        if let running = downloads[patch.id] {
            lock.unlock()
            return try await running.value
        }
        let task = Task { try await self.download(patch, licenseKey: licenseKey) }
        downloads[patch.id] = task
        lock.unlock()

        defer {
            lock.lock()
            downloads[patch.id] = nil
            lock.unlock()
        }
        return try await task.value
    }

    private func download(_ patch: AimPatch, licenseKey: String) async throws -> URL {
        let started = DispatchTime.now().uptimeNanoseconds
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
        let ms = Int((DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
        Diagnostics.log(.patch, "descarga \(patch.id) · \(ms) ms · \(data.count) B")
        return url
    }
}
