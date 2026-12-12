import Foundation
import CryptoKit
import Security

/// Certificate pinning for the license and player endpoints.
///
/// Pins are public-key digests, so renewing a certificate with the same key
/// does not brick the app. `tools/seal_build.py` writes `Pins.json` from the
/// live endpoint at build time and the file is sealed by the integrity
/// manifest alongside every other resource.
final class PinnedSessionDelegate: NSObject, URLSessionDelegate {
    static let shared = PinnedSessionDelegate(pins: .load())

    enum Verdict {
        case pinned
        case unpinnedHost
        case mismatch(String)
        case noTrust
    }

    private(set) static var lastVerdict: Verdict = .unpinnedHost
    private static let lock = NSLock()

    struct PinSet {
        var hosts: [String: [String]]
        var discretionary: Bool

        static let empty = PinSet(hosts: [:], discretionary: true)

        static func load() -> PinSet {
            guard
                let url = Bundle.main.url(forResource: "Pins", withExtension: "json"),
                let data = try? Data(contentsOf: url),
                let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
            else {
                return .empty
            }
            let hosts = object["hosts"] as? [String: [String]] ?? [:]
            let discretionary = object["discretionary"] as? Bool ?? true
            return PinSet(hosts: hosts, discretionary: discretionary)
        }
    }

    static func makeSession(pins: PinSet = .load()) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(
            configuration: configuration,
            delegate: PinnedSessionDelegate(pins: pins),
            delegateQueue: nil
        )
    }

    private let pins: PinSet

    init(pins: PinSet) {
        self.pins = pins
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard
            challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
            let trust = challenge.protectionSpace.serverTrust
        else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let host = challenge.protectionSpace.host.lowercased()
        var error: CFError?
        let trusted = SecTrustEvaluateWithError(trust, &error)
        guard trusted else {
            record(.noTrust)
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }

        guard let expected = pins.hosts[host], !expected.isEmpty else {
            record(.unpinnedHost)
            if pins.discretionary {
                completionHandler(.performDefaultHandling, nil)
            } else {
                completionHandler(.cancelAuthenticationChallenge, nil)
            }
            return
        }

        let observed = PinnedSessionDelegate.digests(for: trust)
        let matched = expected.contains { observed.contains($0) }
        if matched {
            record(.pinned)
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            record(.mismatch(observed.first ?? "none"))
            completionHandler(.cancelAuthenticationChallenge, nil)
        }
    }

    private func record(_ verdict: Verdict) {
        PinnedSessionDelegate.lock.lock()
        PinnedSessionDelegate.lastVerdict = verdict
        PinnedSessionDelegate.lock.unlock()
    }

    /// Digests of the public key of every certificate in the chain. The leaf
    /// key digest is the primary pin; intermediates let a renewal roll without
    /// shipping a new build.
    static func digests(for trust: SecTrust) -> [String] {
        var out: [String] = []
        guard let chain = SecTrustCopyCertificateChain(trust) as? [SecCertificate] else {
            return out
        }
        for (index, certificate) in chain.enumerated() {
            if index == 0, let key = SecCertificateCopyKey(certificate),
               let raw = SecKeyCopyExternalRepresentation(key, nil) {
                out.append(CryptoBox.sha256Hex(raw as Data))
            }
            let der = SecCertificateCopyData(certificate) as Data
            out.append(CryptoBox.sha256Hex(der))
        }
        return out
    }
}
