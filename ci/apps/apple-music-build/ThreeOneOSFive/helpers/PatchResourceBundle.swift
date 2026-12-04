import CryptoKit
import Foundation
import UIKit

struct PatchFeedCredentials: Sendable {
    let licenseKey: String
    let deviceID: String
}

enum PatchFeedError: Error {
    case configuration
    case unavailable
    case invalidManifest
    case invalidPackage(String)
}

enum PatchResourceBundle {
    enum BundleError: Error {
        case invalidKey
    }

    struct LoadResult {
        let resources: [String: Data]
        let failures: [String]
    }

    static let assets: [(resourceName: String, assetName: String)] = [
        ("HSPESSCOSO.APPLE", "APPLE_PATCH_A"),
        ("HS SLA PECHO.APPLE", "APPLE_PATCH_B"),
        ("PIRUNECKFFMAX.APPLE", "APPLE_PATCH_C"),
        ("PIRU_XITHOLOGRAMAARMAZ.APPLE", "APPLE_PATCH_D"),
    ]

    /// Feed-only packages. They have no copy inside the IPA, so the app
    /// downloads them after activation and verifies the manifest digest.
    static let feedOnlyAssets: [(resourceName: String, assetName: String)] = [
        ("HOLOGRAMAEXCLUSIVO.APPLE", "APPLE_PATCH_F"),
    ]

    static var feedAssets: [(resourceName: String, assetName: String)] {
        assets + feedOnlyAssets
    }

    private static let expectedHost = "trystore-patch-feed.burgoajustin.workers.dev"
    private static let maximumPackageSize = 8 * 1024 * 1024

    static func load(using keyData: Data, bundle: Bundle = .main) throws -> LoadResult {
        guard keyData.count == 32 else { throw BundleError.invalidKey }
        let key = SymmetricKey(data: keyData)
        var resources: [String: Data] = [:]
        var failures: [String] = []
        resources.reserveCapacity(assets.count)

        for entry in assets {
            guard let encrypted = NSDataAsset(name: entry.assetName, bundle: bundle)?.data else {
                failures.append("\(entry.assetName): missing from asset catalog")
                log("patch: encrypted asset missing from catalog: \(entry.assetName)")
                continue
            }
            guard let sealedBox = try? AES.GCM.SealedBox(combined: encrypted) else {
                failures.append("\(entry.assetName): invalid encrypted data")
                log("patch: encrypted asset has invalid format: \(entry.assetName)")
                continue
            }
            do {
                resources[entry.resourceName] = try AES.GCM.open(sealedBox, using: key)
            } catch {
                failures.append("\(entry.assetName): decryption/authentication failed; patch bundle key may not match")
                log("patch: encrypted asset authentication failed: \(entry.assetName)")
            }
        }
        return LoadResult(resources: resources, failures: failures)
    }

    private struct Manifest: Decodable {
        let project: String
        let patches: [Entry]
    }

    private struct Entry: Decodable {
        let file: String
        let name: String
        let url: URL
        let sha256: String
        let size: Int
    }

    /// Fetches the same `.APPLE` packages the feed serves to TryStore.
    /// The feed is authenticated, so a signed-in app never depends on the
    /// contents of the IPA to receive a patch update.
    static func loadRemote(
        credentials: PatchFeedCredentials,
        expected: [(resourceName: String, assetName: String)] = PatchResourceBundle.feedAssets
    ) async throws -> LoadResult {
        guard let configured = Bundle.main.object(forInfoDictionaryKey: "TRYSTORE_PATCH_FEED_URL") as? String,
              let baseURL = URL(string: configured),
              baseURL.scheme?.lowercased() == "https",
              baseURL.host?.lowercased() == expectedHost,
              baseURL.path.isEmpty || baseURL.path == "/",
              baseURL.user == nil, baseURL.password == nil, baseURL.query == nil else {
            throw PatchFeedError.configuration
        }

        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 120
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let manifestURL = baseURL.appendingPathComponent("api/patches/apple-music/manifest.json")
        var manifestData: Data?
        var lastManifestError: Error = PatchFeedError.unavailable
        for attempt in 0..<3 {
            do {
                let (data, response) = try await session.data(
                    for: authenticatedRequest(url: manifestURL, credentials: credentials)
                )
                guard let http = response as? HTTPURLResponse,
                      http.statusCode == 200,
                      http.url?.host?.lowercased() == expectedHost else {
                    throw PatchFeedError.unavailable
                }
                manifestData = data
                break
            } catch {
                lastManifestError = error
                if attempt < 2 {
                    try? await Task.sleep(nanoseconds: UInt64(400_000_000) << attempt)
                }
            }
        }
        guard let manifestData else { throw lastManifestError }
        let manifest: Manifest
        do {
            manifest = try JSONDecoder().decode(Manifest.self, from: manifestData)
        } catch {
            throw PatchFeedError.invalidManifest
        }
        guard manifest.project == "apple-music" else { throw PatchFeedError.invalidManifest }

        var resources: [String: Data] = [:]
        var failures: [String] = []
        resources.reserveCapacity(expected.count)
        for item in expected {
            let matches = manifest.patches.filter {
                $0.file.caseInsensitiveCompare(item.resourceName) == .orderedSame
            }
            guard matches.count == 1, let entry = matches.first,
                  entry.size > 0, entry.size <= maximumPackageSize,
                  entry.sha256.count == 64,
                  entry.sha256.unicodeScalars.allSatisfy({
                      CharacterSet(charactersIn: "0123456789abcdefABCDEF").contains($0)
                  }),
                  isTrustedPackageURL(entry.url, filename: item.resourceName, digest: entry.sha256) else {
                failures.append("\(item.resourceName): manifest entry is invalid")
                log("patch: feed manifest rejected \(item.resourceName)")
                continue
            }

            var fetched: Data?
            var lastError: Error = PatchFeedError.unavailable
            for attempt in 0..<3 {
                do {
                    let (data, response) = try await session.data(
                        for: authenticatedRequest(url: entry.url, credentials: credentials)
                    )
                    guard let http = response as? HTTPURLResponse,
                          http.statusCode == 200,
                          http.url?.host?.lowercased() == expectedHost,
                          data.count == entry.size,
                          data.count <= maximumPackageSize else {
                        throw PatchFeedError.unavailable
                    }
                    let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                    guard digest.caseInsensitiveCompare(entry.sha256) == .orderedSame else {
                        throw PatchFeedError.invalidPackage(item.resourceName)
                    }
                    fetched = data
                    break
                } catch {
                    lastError = error
                    if attempt < 2 {
                        try? await Task.sleep(nanoseconds: UInt64(400_000_000) << attempt)
                    }
                }
            }
            if let fetched {
                resources[item.resourceName] = fetched
            } else {
                failures.append("\(item.resourceName): \(lastError.localizedDescription)")
                log("patch: feed download failed \(item.resourceName): \(lastError)")
            }
        }

        return LoadResult(resources: resources, failures: failures)
    }

    private static func authenticatedRequest(
        url: URL,
        credentials: PatchFeedCredentials
    ) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 25
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("Bearer \(credentials.licenseKey)", forHTTPHeaderField: "Authorization")
        request.setValue(credentials.deviceID, forHTTPHeaderField: "X-TryStore-Device-ID")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        request.setValue("application/octet-stream, application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private static func isTrustedPackageURL(_ url: URL, filename: String, digest: String) -> Bool {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              components.host?.lowercased() == expectedHost,
              components.user == nil, components.password == nil,
              components.path.hasPrefix("/patches/apple-music/"),
              components.path.hasSuffix("/\(filename)"),
              components.queryItems?.count == 1,
              components.queryItems?.first?.name == "v",
              components.queryItems?.first?.value?.caseInsensitiveCompare(digest) == .orderedSame else {
            return false
        }
        return true
    }
}
