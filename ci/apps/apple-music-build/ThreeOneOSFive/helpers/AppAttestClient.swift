import CryptoKit
import DeviceCheck
import Foundation
import Security

enum AppAttestError: Error, Equatable {
    case unavailable
    case configuration
    case rejected
    case storage
}

/// Client side of Apple App Attest for the licence worker.
///
/// A sideloaded or re-signed build cannot always attest, so every caller
/// treats a failure as "fall back to the licence-bound release" rather than a
/// dead licence. When App Attest works, the device key never leaves the Secure
/// Enclave and the worker verifies the assertion with Apple's attestation root.
enum AppAttestClient {
    struct Challenge {
        let challengeId: String
        let challenge: String
        let mode: String
    }

    private static let service = "com.apple.mobile.MobileHouseArrest.appattest"
    private static let keyAccount = "key-id-v1"
    private static let challengePath = "/api/v1/app-attest/challenge"
    private static let registerPath = "/api/v1/app-attest/register"
    static let assertionPath = "/api/v1/keys/patch-bundle-key"

    static var isSupported: Bool {
        DCAppAttestService.shared.isSupported
    }

    /// Returns the fields `patch-bundle-key` needs to verify a fresh assertion,
    /// registering the App Attest key first when the worker says so.
    static func assertionPayload(
        licenseKey: String,
        deviceID: String,
        projectID: String,
        baseURL: URL
    ) async throws -> [String: String] {
        guard isSupported else { throw AppAttestError.unavailable }

        var keyID = readKeyID()
        var challenge = try await requestChallenge(
            baseURL: baseURL,
            licenseKey: licenseKey,
            deviceID: deviceID,
            projectID: projectID,
            keyID: keyID
        )

        if challenge.mode == "attest" {
            let attestedKeyID = try await generateKey()
            keyID = attestedKeyID
            let challengeBytes = try decodeChallenge(challenge.challenge)
            let clientDataHash = Data(SHA256.hash(data: challengeBytes))
            let attestation = try await attest(keyID: attestedKeyID, clientDataHash: clientDataHash)
            try await register(
                baseURL: baseURL,
                licenseKey: licenseKey,
                deviceID: deviceID,
                projectID: projectID,
                challenge: challenge,
                keyID: attestedKeyID,
                attestation: attestation
            )
            try storeKeyID(attestedKeyID)
            challenge = try await requestChallenge(
                baseURL: baseURL,
                licenseKey: licenseKey,
                deviceID: deviceID,
                projectID: projectID,
                keyID: attestedKeyID
            )
        }

        guard challenge.mode == "assertion", let keyID else {
            throw AppAttestError.rejected
        }

        let clientData = assertionClientData(
            challengeID: challenge.challengeId,
            challenge: challenge.challenge,
            deviceID: deviceID
        )
        let clientDataHash = Data(SHA256.hash(data: clientData))
        let assertion = try await generateAssertion(keyID: keyID, clientDataHash: clientDataHash)

        return [
            "keyId": keyID,
            "challengeID": challenge.challengeId,
            "challenge": challenge.challenge,
            "assertion": assertion.base64EncodedString()
        ]
    }

    /// Must match `challengeClientData` in the worker byte for byte.
    static func assertionClientData(
        challengeID: String,
        challenge: String,
        deviceID: String
    ) -> Data {
        Data([
            "3105 App Attest v1",
            challengeID,
            challenge,
            "POST",
            assertionPath,
            deviceID
        ].joined(separator: "\n").utf8)
    }

    // MARK: - Worker calls

    private static func requestChallenge(
        baseURL: URL,
        licenseKey: String,
        deviceID: String,
        projectID: String,
        keyID: String?
    ) async throws -> Challenge {
        var body: [String: Any] = [
            "key": licenseKey,
            "deviceId": deviceID,
            "projectId": projectID
        ]
        if let keyID, !keyID.isEmpty { body["keyId"] = keyID }
        let data = try await postJSON(baseURL: baseURL, path: challengePath, body: body)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let challengeId = object["challengeId"] as? String,
              let challenge = object["challenge"] as? String,
              let mode = object["mode"] as? String else {
            throw AppAttestError.rejected
        }
        return Challenge(challengeId: challengeId, challenge: challenge, mode: mode)
    }

    private static func register(
        baseURL: URL,
        licenseKey: String,
        deviceID: String,
        projectID: String,
        challenge: Challenge,
        keyID: String,
        attestation: Data
    ) async throws {
        let body: [String: Any] = [
            "key": licenseKey,
            "deviceId": deviceID,
            "projectId": projectID,
            "challengeID": challenge.challengeId,
            "challenge": challenge.challenge,
            "keyId": keyID,
            "attestation": attestation.base64EncodedString()
        ]
        _ = try await postJSON(baseURL: baseURL, path: registerPath, body: body)
    }

    private static func postJSON(
        baseURL: URL,
        path: String,
        body: [String: Any]
    ) async throws -> Data {
        guard let url = URL(string: path, relativeTo: baseURL) else {
            throw AppAttestError.configuration
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AppAttestError.rejected
        }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AppAttestError.rejected
        }
        return data
    }

    // MARK: - DeviceCheck

    private static func generateKey() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DCAppAttestService.shared.generateKey { keyID, error in
                if let keyID {
                    continuation.resume(returning: keyID)
                } else {
                    continuation.resume(throwing: map(error))
                }
            }
        }
    }

    private static func attest(keyID: String, clientDataHash: Data) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DCAppAttestService.shared.attestKey(keyID, clientDataHash: clientDataHash) { attestation, error in
                if let attestation {
                    continuation.resume(returning: attestation)
                } else {
                    continuation.resume(throwing: map(error))
                }
            }
        }
    }

    private static func generateAssertion(keyID: String, clientDataHash: Data) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            DCAppAttestService.shared.generateAssertion(keyID, clientDataHash: clientDataHash) { assertion, error in
                if let assertion {
                    continuation.resume(returning: assertion)
                } else {
                    continuation.resume(throwing: map(error))
                }
            }
        }
    }

    private static func map(_ error: Error?) -> AppAttestError {
        guard let error = error else { return .rejected }
        if let deviceCheck = error as? DCError, deviceCheck.code == .invalidKey {
            // A stale key identifier after a reinstall or a server reset.
            deleteKeyID()
        }
        return .rejected
    }

    private static func decodeChallenge(_ value: String) throws -> Data {
        let normalized = value
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        guard let data = Data(base64Encoded: normalized, options: [.ignoreUnknownCharacters]),
              data.count == 32 else {
            throw AppAttestError.rejected
        }
        return data
    }

    // MARK: - Key identifier storage

    private static func readKeyID() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: keyAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data,
              let value = String(data: data, encoding: .utf8),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    private static func storeKeyID(_ value: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: keyAccount
        ]
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw AppAttestError.storage }
        var insert = query
        attributes.forEach { insert[$0.key] = $0.value }
        guard SecItemAdd(insert as CFDictionary, nil) == errSecSuccess else {
            throw AppAttestError.storage
        }
    }

    private static func deleteKeyID() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: keyAccount
        ]
        _ = SecItemDelete(query as CFDictionary)
    }
}
