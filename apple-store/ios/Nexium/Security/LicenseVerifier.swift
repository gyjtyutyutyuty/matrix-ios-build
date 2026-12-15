import Foundation

/// A license token as issued by the license server.
///
/// Wire format: `<base64url(canonical JSON)>.<base64url(ed25519 signature)>`
/// verified against `KeyRegistry.license`. Anything that decodes but fails the
/// signature is treated as hostile input, not as "maybe valid".
struct LicenseToken: Equatable {
    let key: String
    let device: String
    let plan: String
    let issued: Int64
    let expires: Int64
    let tokenID: String
    let features: [String]

    var isExpired: Bool { expires <= Int64(Date().timeIntervalSince1970) }

    var daysLeft: Int {
        let delta = expires - Int64(Date().timeIntervalSince1970)
        guard delta > 0 else { return 0 }
        return Int(delta / 86_400)
    }
}

enum LicenseVerification {
    case valid(LicenseToken)
    case malformed
    case badSignature
    case deviceMismatch
    case expired
    case wrongPrefix
    case notYetValid

    var isSuccess: Bool {
        if case .valid = self { return true }
        return false
    }

    var token: LicenseToken? {
        if case .valid(let token) = self { return token }
        return nil
    }

    var message: String {
        switch self {
        case .valid: return "Licencia válida"
        case .malformed: return "Token ilegible."
        case .badSignature: return "Firma del token inválida."
        case .deviceMismatch: return "El token pertenece a otro dispositivo."
        case .expired: return "Licencia vencida."
        case .wrongPrefix: return "Formato de key desconocido."
        case .notYetValid: return "El token aún no es válido. Revisa la fecha del equipo."
        }
    }
}

enum LicenseVerifier {
    static let skew: Int64 = 120

    static func verify(_ raw: String, expectDevice: String = DeviceIdentity.fingerprint) -> LicenseVerification {
        let parts = raw.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return .malformed }

        guard
            let payloadData = CryptoBox.base64urlDecode(String(parts[0])),
            let signature = CryptoBox.base64urlDecode(String(parts[1]))
        else {
            return .malformed
        }

        guard CryptoBox.verifyEd25519(signature: signature, message: payloadData, publicKey: KeyRegistry.license) else {
            return .badSignature
        }

        guard
            let object = (try? JSONSerialization.jsonObject(with: payloadData)) as? [String: Any],
            let key = object["key"] as? String,
            let device = object["device"] as? String,
            let plan = object["plan"] as? String,
            let issues = object["iat"] as? NSNumber,
            let expiry = object["exp"] as? NSNumber,
            let tokenID = object["jti"] as? String
        else {
            return .malformed
        }

        let features = object["features"] as? [String] ?? []
        let udid = ((object["udid"] as? String) ?? "").uppercased()
        let now = Int64(Date().timeIntervalSince1970)
        let issued = issues.int64Value
        let expires = expiry.int64Value

        guard key.uppercased().hasPrefix(S.keyPrefix) || key.uppercased().hasPrefix(S.legacyPrefix) else {
            return .wrongPrefix
        }
        guard issued - skew <= now else { return .notYetValid }
        guard expires > now - skew else { return .expired }
        guard device == expectDevice else { return .deviceMismatch }
        // The server also checks this, but a token copied to a phone whose
        // fingerprint was spoofed still names the original UDID.
        if !udid.isEmpty, udid != DeviceIdentity.udid.uppercased() {
            return .deviceMismatch
        }

        return .valid(
            LicenseToken(
                key: key,
                device: device,
                plan: plan,
                issued: issued,
                expires: expires,
                tokenID: tokenID,
                features: features
            )
        )
    }
}

/// Monotonic wall-clock marker.
///
/// A offline crack usually starts by setting the device clock back so an
/// expired license looks live again. The highest timestamp ever observed is
/// kept in the Keychain; going backwards by more than a few minutes is a
/// tamper signal that also refuses to extend grace.
enum ClockGuard {
    private static let lock = NSLock()
    static let tolerance: Int64 = 300

    static var lastSeen: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return Int64(SecureStore.loadString(account: S.keychainClock) ?? "") ?? 0
    }

    /// Returns true when the clock looks rolled back.
    @discardableResult
    static func observe(_ now: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {        lock.lock()
        defer { lock.unlock() }
        let previous = Int64(SecureStore.loadString(account: S.keychainClock) ?? "") ?? 0
        if now + tolerance < previous {
            return true
        }
        if now > previous {
            SecureStore.saveString(String(now), account: S.keychainClock)
        }
        return false
    }

    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        SecureStore.remove(account: S.keychainClock)
    }

    /// Read-only view used by the entitlement check: it must not move the
    /// stored high-water mark while deciding.
    static var isRolledBack: Bool {
        lock.lock()
        defer { lock.unlock() }
        let previous = Int64(SecureStore.loadString(account: S.keychainClock) ?? "") ?? 0
        guard previous > 0 else { return false }
        return Int64(Date().timeIntervalSince1970) + tolerance < previous
    }
}
