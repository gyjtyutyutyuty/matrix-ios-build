import Foundation
import UIKit
import CryptoKit

/// Stable, device-bound identity.
///
/// A random identifier is minted on first launch and kept in the Keychain so
/// it survives app reinstalls on the same phone. It is combined with the
/// hardware model and bundle id, then hashed. The server stores only the hash.
enum DeviceIdentity {
    private static let lock = NSLock()
    private static var cached: String?

    static var raw: String {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }

        if let stored = SecureStore.loadString(account: S.keychainDevice), !stored.isEmpty {
            cached = stored
            return stored
        }

        let minted = UUID().uuidString.lowercased()
        SecureStore.saveString(minted, account: S.keychainDevice)
        cached = minted
        return minted
    }

    static var model: String {
        var info = utsname()
        uname(&info)
        let mirror = Mirror(reflecting: info.machine)
        let bytes = mirror.children.compactMap { value -> UInt8? in
            guard let raw = value.value as? Int8, raw != 0 else { return nil }
            return UInt8(bitPattern: raw)
        }
        let name = String(decoding: bytes, as: UTF8.self)
        return name.isEmpty ? "unknown" : name
    }

    static var fingerprint: String {
        let bundle = Bundle.main.bundleIdentifier ?? "com.nexium.external"
        let material = "\(raw)|\(model)|\(bundle)|v2"
        let digest = SHA256.hash(data: Data(material.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - UDID

    /// The binding value the user sees as "UDID".
    ///
    /// iOS does not expose the hardware UDID to App Store apps. The default is
    /// `identifierForVendor`, kept in the Keychain so it survives a reinstall;
    /// the activation screen accepts a pasted UDID (25 or 40 hex, or a UUID)
    /// and that value wins from then on.
    static var udid: String {
        if let stored = SecureStore.loadString(account: S.keychainUDID), isValidUDID(stored) {
            return stored
        }
        let vendor = UIDevice.current.identifierForVendor?.uuidString.uppercased()
        let value = normalizeUDID(vendor ?? raw.uppercased())
        SecureStore.saveString(value, account: S.keychainUDID)
        return value
    }

    @discardableResult
    static func setUDID(_ value: String) -> Bool {
        let clean = normalizeUDID(value)
        guard isValidUDID(clean) else { return false }
        SecureStore.saveString(clean, account: S.keychainUDID)
        return true
    }

    static func normalizeUDID(_ value: String) -> String {
        let upper = value.uppercased()
        let filtered = upper.filter { $0.isLetter || $0.isNumber || $0 == "-" }
        return String(filtered.prefix(64))
    }

    static func isValidUDID(_ value: String) -> Bool {
        value.range(of: "^[A-Z0-9-]{8,64}$", options: .regularExpression) != nil
    }

    static var short: String {
        String(fingerprint.prefix(12))
    }

    /// Install marker lets us distinguish a reinstall from a same-install
    /// relaunch without keeping anything in UserDefaults (which is easy to
    /// edit from a jailbroken shell).
    static func markInstallOnce() {
        guard SecureStore.loadString(account: S.keychainInstall) == nil else { return }
        let stamp = "\(Int(Date().timeIntervalSince1970))|\(UUID().uuidString)"
        SecureStore.saveString(stamp, account: S.keychainInstall)
    }
}
