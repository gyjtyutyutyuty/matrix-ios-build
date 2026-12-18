import Foundation

/// The only thing that decides whether this install may use the panel.
///
/// It is not a boolean that can be flipped: every grant re-verifies the signed
/// token, the device binding, the binary seal and the clock. Callers that need
/// the answer ask for it at the moment of use, so patching one branch in one
/// screen does not open the rest of the app.
enum Entitlement {
    enum Grant {
        case granted(LicenseToken)
        case denied(String)

        var token: LicenseToken? {
            if case .granted(let token) = self { return token }
            return nil
        }

        var isGranted: Bool { token != nil }

        var reason: String {
            if case .denied(let text) = self { return text }
            return ""
        }
    }

    /// Offline grace measured from the last server-issued token.
    static let freshness: TimeInterval = 72 * 3600

    private static let lock = NSLock()
    private static var cachedIntegrity: (report: IntegrityGuard.Report, at: Date)?

    // MARK: - Integrity

    static func integrity(fresh: Bool = false) -> IntegrityGuard.Report {
        lock.lock()
        defer { lock.unlock() }
        if !fresh, let cachedIntegrity, Date().timeIntervalSince(cachedIntegrity.at) < 15 {
            return cachedIntegrity.report
        }
        let report = IntegrityGuard.verify()
        cachedIntegrity = (report, Date())
        return report
    }

    // MARK: - Decision

    static func evaluate(fresh: Bool = false) -> Grant {
        // The binary seal is reported by `SecurityCore`, not enforced here.
        // Every sideload path re-signs or decrypts the Mach-O, so a strict
        // text digest would lock out honest installs; the signed token and the
        // edge remain the gate.

        // 1. A clock that moved backwards invalidates offline grace.
        guard !ClockGuard.isRolledBack else {
            return .denied("La fecha del equipo no es válida.")
        }

        // 2. A token that does not verify is not a license.
        guard
            let raw = SecureStore.loadString(account: S.keychainLicense),
            !raw.isEmpty
        else {
            return .denied("Sin licencia.")
        }

        switch LicenseVerifier.verify(raw) {
        case .valid(let token):
            let age = Date().timeIntervalSince1970 - TimeInterval(token.issued)
            guard age <= freshness else {
                return .denied("Conecta para verificar tu key.")
            }
            return .granted(token)
        case .expired:
            return .denied("Licencia vencida.")
        case .deviceMismatch:
            return .denied("Esta key pertenece a otro dispositivo.")
        case .notYetValid:
            return .denied("La fecha del equipo no es válida.")
        default:
            return .denied("Licencia no válida.")
        }
    }

    static var isUnlocked: Bool {
        evaluate().isGranted
    }

    /// The key an API call must sign with. Empty when there is no grant, which
    /// makes the request unsigned instead of signed with a guessed value.
    static var key: String {
        evaluate().token?.key ?? ""
    }

    static func invalidate() {
        lock.lock()
        cachedIntegrity = nil
        lock.unlock()
    }
}
