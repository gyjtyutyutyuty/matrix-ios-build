import Foundation
import Darwin
import Security

/// Keychain wrapper used for every secret the app owns.
///
/// Items are device-bound (`...ThisDeviceOnly`), never synchronised through
/// iCloud Keychain, and never readable while the device is locked. A restored
/// backup therefore does not carry a usable license to another phone.
enum SecureStore {
    enum Failure: Error {
        case status(OSStatus)
        case encoding
    }

    private static var service: String { S.keychainService }

    private static func query(account: String, extra: [CFString: Any] = [:]) -> [CFString: Any] {
        var base: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecAttrSynchronizable: kCFBooleanFalse as Any,
        ]
        base.merge(extra) { _, new in new }
        return base
    }

    @discardableResult
    static func save(_ data: Data, account: String) throws -> OSStatus {
        let attributes: [CFString: Any] = [
            kSecValueData: data,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]

        let updateStatus = SecItemUpdate(
            query(account: account) as CFDictionary,
            attributes as CFDictionary
        )

        if updateStatus == errSecSuccess {
            return errSecSuccess
        }

        var insert = query(account: account)
        insert.merge(attributes) { _, new in new }
        let insertStatus = SecItemAdd(insert as CFDictionary, nil)
        guard insertStatus == errSecSuccess else {
            throw Failure.status(insertStatus)
        }
        return insertStatus
    }

    static func load(account: String) -> Data? {
        var request = query(account: account, extra: [
            kSecReturnData: kCFBooleanTrue as Any,
            kSecMatchLimit: kSecMatchLimitOne,
        ])
        request[kSecAttrSynchronizable] = kCFBooleanFalse as Any

        var result: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }

    static func loadString(account: String) -> String? {
        guard let data = load(account: account) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func saveString(_ value: String, account: String) -> Bool {
        guard let data = value.data(using: .utf8) else { return false }
        return (try? save(data, account: account)) != nil
    }

    @discardableResult
    static func remove(account: String) -> Bool {
        let status = SecItemDelete(query(account: account) as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    /// Best-effort scrub of a byte buffer. Swift may still have copied it, but
    /// this removes the long-lived copy we control.
    static func scrub(_ buffer: inout Data) {
        guard !buffer.isEmpty else { return }
        buffer.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            memset_s(base, raw.count, 0, raw.count)
        }
        buffer.removeAll(keepingCapacity: false)
    }

    static func scrub(_ text: inout String) {
        guard !text.isEmpty else { return }
        var data = Data(text.utf8)
        scrub(&data)
        text = ""
    }
}
