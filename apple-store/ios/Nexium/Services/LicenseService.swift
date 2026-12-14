import Foundation

/// Activation, verification and the offline grace window.
///
/// The cached license is a signed token, not a boolean. Grace is granted only
/// for a token that still verifies and was refreshed within 72 hours, so
/// editing a plist buys nothing.
final class LicenseService {
    static let shared = LicenseService()

    private let client = APIClient.shared
    private let cacheLock = NSLock()

    private(set) var lastToken: LicenseToken?
    private(set) var lastVerifiedAt: Date?

    // MARK: - Public flows

    func activate(key: String, udid: String, threat: ThreatReport) async throws -> LicenseSnapshot {
        guard !threat.isBlocking else { throw APIError.blocked }

        let normalized = normalize(key)
        let body = try JSONSerialization.data(withJSONObject: [
            "action": "activate",
            "key": normalized,
            "device": DeviceIdentity.fingerprint,
            "udid": DeviceIdentity.normalizeUDID(udid),
            "model": DeviceIdentity.model,
            "build": BuildInfo.version,
            "attestation": threat.encoded,
        ])

        let payload: LicensePayload = try await client.request(
            path: S.licensePath,
            method: "POST",
            body: body,
            licenseKey: normalized
        )

        return try persist(payload: payload, requestedKey: normalized)
    }

    func release(key: String, udid: String) async throws -> LicenseSnapshot {
        let body = try JSONSerialization.data(withJSONObject: [
            "action": "release",
            "key": normalize(key),
            "device": DeviceIdentity.fingerprint,
            "udid": DeviceIdentity.normalizeUDID(udid),
        ])
        let payload: LicensePayload = try await client.request(
            path: S.licensePath,
            method: "POST",
            body: body,
            licenseKey: normalize(key)
        )
        SecureStore.remove(account: S.keychainLicense)
        lastToken = nil
        return snapshot(from: payload, fallbackKey: normalize(key))
    }

    func renew(key: String, udid: String) async throws -> LicenseSnapshot {
        let body = try JSONSerialization.data(withJSONObject: [
            "action": "renew",
            "key": normalize(key),
            "device": DeviceIdentity.fingerprint,
            "udid": DeviceIdentity.normalizeUDID(udid),
            "build": BuildInfo.version,
        ])
        let payload: LicensePayload = try await client.request(
            path: S.licensePath,
            method: "POST",
            body: body,
            licenseKey: normalize(key)
        )
        return try persist(payload: payload, requestedKey: normalize(key))
    }

    func verify(key: String, udid: String) async throws -> LicenseSnapshot {
        let body = try JSONSerialization.data(withJSONObject: [
            "action": "verify",
            "key": normalize(key),
            "device": DeviceIdentity.fingerprint,
            "udid": DeviceIdentity.normalizeUDID(udid),
        ])
        let payload: LicensePayload = try await client.request(
            path: S.licensePath,
            method: "POST",
            body: body,
            licenseKey: normalize(key)
        )
        return try persist(payload: payload, requestedKey: normalize(key))
    }

    // MARK: - Offline

    /// Rehydrates a cached token, enforcing signature, device binding and the
    /// 72 hour freshness window.
    func restoreCached(fallbackKey: String) -> LicenseSnapshot? {
        cacheLock.lock()
        defer { cacheLock.unlock() }

        guard let stored = SecureStore.loadString(account: S.keychainLicense), !stored.isEmpty else {
            return nil
        }
        guard case .valid(let token) = LicenseVerifier.verify(stored) else {
            SecureStore.remove(account: S.keychainLicense)
            return nil
        }

        let issuedAt = Date(timeIntervalSince1970: TimeInterval(token.issued))
        guard Date().timeIntervalSince(issuedAt) <= 72 * 3600 else {
            return snapshot(state: .offline, token: token, verifiedAt: issuedAt)
        }

        lastToken = token
        lastVerifiedAt = issuedAt
        return snapshot(state: .active, token: token, verifiedAt: issuedAt)
    }

    func currentKey(fallback: String) -> String {
        lastToken?.key ?? fallback
    }

    // MARK: - Helpers

    private func persist(payload: LicensePayload, requestedKey: String) throws -> LicenseSnapshot {
        if let raw = payload.token, !raw.isEmpty {
            switch LicenseVerifier.verify(raw) {
            case .valid(let token):
                SecureStore.saveString(raw, account: S.keychainLicense)
                lastToken = token
                lastVerifiedAt = Date()
                return snapshot(state: .active, token: token, verifiedAt: Date())
            case .deviceMismatch:
                return snapshot(from: payload, fallbackKey: requestedKey, forcedState: .deviceMismatch)
            case .expired:
                return snapshot(from: payload, fallbackKey: requestedKey, forcedState: .expired)
            case .badSignature:
                throw APIError.signature
            case .malformed, .wrongPrefix, .notYetValid:
                return snapshot(from: payload, fallbackKey: requestedKey, forcedState: .invalid)
            }
        }
        return snapshot(from: payload, fallbackKey: requestedKey)
    }

    private func snapshot(from payload: LicensePayload, fallbackKey: String, forcedState: LicenseState? = nil) -> LicenseSnapshot {
        let state = forcedState ?? LicenseState(rawValue: payload.state) ?? .invalid
        let expires = payload.expires.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let daysLeft: Int
        if let expires {
            daysLeft = max(0, Int(expires.timeIntervalSinceNow / 86_400))
        } else {
            daysLeft = 0
        }
        return LicenseSnapshot(
            state: state,
            key: payload.key ?? fallbackKey,
            plan: payload.plan ?? "EXTERNAL",
            expiresAt: expires,
            daysLeft: daysLeft,
            features: payload.features ?? [],
            tokenID: "",
            verifiedAt: Date()
        )
    }

    private func snapshot(state: LicenseState, token: LicenseToken, verifiedAt: Date?) -> LicenseSnapshot {
        LicenseSnapshot(
            state: state,
            key: token.key,
            plan: token.plan,
            expiresAt: Date(timeIntervalSince1970: TimeInterval(token.expires)),
            daysLeft: token.daysLeft,
            features: token.features,
            tokenID: token.tokenID,
            verifiedAt: verifiedAt
        )
    }

    /// Pulls the key out of whatever the bot reply or clipboard actually
    /// contains. A message like "Key: nexm-ab12-cd34-ef56" used to normalize to
    /// a 25-character blob and fail the shape check, which read as "your key is
    /// wrong" even though it was fine. Help text pasted alongside the key also
    /// matches the shape (`NEXM-XXXX-XXXX-XXXX`), so placeholders never win.
    func normalize(_ raw: String) -> String {
        let upper = raw.uppercased()
        // Match inside the raw text: filtering first would glue the key to the
        // words after it and turn a valid key into a longer, invalid token.
        let pattern = "NEXM-[A-Z0-9]{4,6}-[A-Z0-9]{4,6}-[A-Z0-9]{4,6}(?![A-Z0-9])"
        var candidates: [String] = []
        var search = upper.startIndex..<upper.endIndex
        while let found = upper.range(of: pattern, options: .regularExpression, range: search) {
            candidates.append(String(upper[found]))
            search = found.upperBound..<upper.endIndex
        }
        if let real = candidates.first(where: { !isPlaceholder($0) }) {
            return real
        }
        if let first = candidates.first {
            return first
        }

        let cleaned = upper.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        guard cleaned.count <= 25 else { return String(cleaned.prefix(25)) }
        return cleaned
    }

    /// `NEXM-XXXX-XXXX-XXXX` and `NEXM-0000-0000-0000` are documentation, not
    /// credentials. A template is either every group made of one repeated
    /// character, or the same group written three times; a real key would need
    /// all of that to collide, which the minters do not produce.
    func isPlaceholder(_ key: String) -> Bool {
        let groups = key.split(separator: "-").dropFirst()
        guard !groups.isEmpty else { return false }
        if Set(groups).count == 1 { return true }
        return groups.allSatisfy { Set($0).count == 1 }
    }

    /// The worker and the Telegram bot mint `NEXM-XXXX-XXXX-XXXX`. Tolerating
    /// 4 to 6 characters per group keeps every key those tools ever produced
    /// usable while still refusing free text. Whether a well-formed key is
    /// actually registered is the server's call, not the field's.
    func isWellFormed(_ key: String) -> Bool {
        if isPlaceholder(key) { return false }
        let pattern = "^NEXM(-[A-Z0-9]{4,6}){3}$"
        return key.range(of: pattern, options: .regularExpression) != nil
    }
}
