import Foundation

/// Fetches the signed content feed and keeps a verified copy on disk.
///
/// The cache stores the raw body and its detached signature. Nothing is
/// decoded before the signature checks out, so a file written by hand on a
/// compromised device cannot inject content.
final class FeedService {
    static let shared = FeedService()

    private let client = APIClient.shared
    private let lock = NSLock()

    private var folderURL: URL? {
        let manager = FileManager.default
        guard let base = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = base.appendingPathComponent("Nexium", isDirectory: true)
        if !manager.fileExists(atPath: folder.path) {
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder
    }

    private var cacheURL: URL? { folderURL?.appendingPathComponent("feed.json") }
    private var signatureURL: URL? { folderURL?.appendingPathComponent("feed.sig") }

    /// Verified feed from disk, if any.
    func cached() -> RemoteFeed? {
        guard
            let cacheURL,
            let signatureURL,
            let data = try? Data(contentsOf: cacheURL),
            let signatureText = try? String(contentsOf: signatureURL, encoding: .utf8),
            let signature = CryptoBox.base64urlDecode(signatureText.trimmingCharacters(in: .whitespacesAndNewlines)),
            CryptoBox.verifyEd25519(signature: signature, message: data, publicKey: KeyRegistry.license),
            let decoded = try? JSONDecoder().decode(RemoteFeed.self, from: data)
        else {
            return nil
        }
        return decoded
    }

    /// Pulls a fresh feed. Returns nil when the signature is missing or wrong.
    func refresh() async -> RemoteFeed? {
        do {
            let (data, response) = try await client.raw(path: S.feedPath)
            guard
                let header = response.value(forHTTPHeaderField: S.feedSigHeader),
                let signature = CryptoBox.base64urlDecode(header),
                CryptoBox.verifyEd25519(signature: signature, message: data, publicKey: KeyRegistry.license)
            else {
                Diagnostics.log(.feed, "Feed sin firma vÃ¡lida; se usa la copia local.")
                return cached()
            }

            let decoded: RemoteFeed
            do {
                decoded = try JSONDecoder().decode(RemoteFeed.self, from: data)
            } catch {
                Diagnostics.log(.feed, "Feed no decodifica: \(error.localizedDescription)")
                return cached()
            }
            if let existing = cached(), decoded.revision < existing.revision {
                return existing
            }
            persist(data: data, signature: header)
            return decoded
        } catch {
            Diagnostics.log(.feed, "Feed no responde: \(error.localizedDescription)")
            return cached()
        }
    }

    private func persist(data: Data, signature: String) {
        lock.lock()
        defer { lock.unlock() }
        guard let cacheURL, let signatureURL else { return }
        try? data.write(to: cacheURL, options: .atomic)
        try? signature.write(to: signatureURL, atomically: true, encoding: .utf8)
    }
}
