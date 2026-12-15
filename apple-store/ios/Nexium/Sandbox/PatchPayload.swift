import CryptoKit
import Foundation

/// `.NEXIUM` decoding for packages whose content key travels in the envelope.
///
/// This is the same container TryStore writes: `3105PATCH\0`, a binary plist
/// envelope, and an AES-GCM payload holding the project rules. Password and
/// bundle-wrapped packages are refused here on purpose — Nexium only applies
/// what it can verify end to end without a secret it does not own.
enum PatchPayload {
    static let magic = Data("3105PATCH\0".utf8)
    static let minimumSchema = 1

    struct Rule: Codable {
        let id: UUID
        let bundleID: String
        let relativePath: String
        let replacementFilename: String
        let replacementData: Data
    }

    struct Directory: Codable {
        let id: UUID
        let bundleID: String
        let relativePath: String
    }

    struct Project: Codable {
        let id: UUID
        let name: String
        let createdAt: Date
        let updatedAt: Date
        let bundleIdentifiers: [String]
        let directories: [Directory]
        let rules: [Rule]

        private enum CodingKeys: String, CodingKey {
            case id, name, createdAt, updatedAt, bundleIdentifiers, directories, rules
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(UUID.self, forKey: .id)
            name = try container.decode(String.self, forKey: .name)
            createdAt = try container.decode(Date.self, forKey: .createdAt)
            updatedAt = try container.decode(Date.self, forKey: .updatedAt)
            bundleIdentifiers = try container.decodeIfPresent([String].self, forKey: .bundleIdentifiers) ?? []
            directories = try container.decodeIfPresent([Directory].self, forKey: .directories) ?? []
            rules = try container.decode([Rule].self, forKey: .rules)
        }

        var allBundleIdentifiers: [String] {
            var seen = Set<String>()
            return (bundleIdentifiers + directories.map(\.bundleID) + rules.map(\.bundleID))
                .filter { seen.insert($0).inserted }
        }
    }

    struct Decoded {
        let packageID: UUID
        let schema: Int
        let project: Project
        let digests: [String: Data]
    }


    private struct Payload: Codable {
        let project: Project
        let replacementDigests: [String: Data]
    }

    // MARK: - Decode

    /// A decoded package is held for the life of the launch, keyed by the
    /// catalogue hash. Re-applying the same patch skipped the decrypt and the
    /// plist pass; the entry is only trusted while the file on disk still has
    /// the size and modification date seen at decode time, so a replaced or
    /// re-downloaded package misses the cache instead of being applied stale.
    private struct Cached {
        let decoded: Decoded
        let size: Int64
        let modified: TimeInterval
    }

    private static let cacheLock = NSLock()
    private static var cache: [String: Cached] = [:]
    private static let cacheLimit = 6

    static func forget(_ key: String) {
        guard !key.isEmpty else { return }
        cacheLock.lock()
        cache.removeValue(forKey: key)
        cacheLock.unlock()
    }

    static func decode(_ url: URL, expectedSHA: String? = nil) throws -> Decoded {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? -1
        let modified = (attributes?[.modificationDate] as? Date)?.timeIntervalSince1970 ?? -1
        let key = (expectedSHA ?? "").lowercased()
        let cacheable = key.count == 64 && size > 0 && modified > 0

        if cacheable {
            cacheLock.lock()
            let hit = cache[key]
            cacheLock.unlock()
            if let hit, hit.size == size, hit.modified == modified {
                Diagnostics.log(.patch, "paquete \(url.lastPathComponent) reutilizado · cache")
                return hit.decoded
            }
        }

        let decoded = try decodeUncached(url)

        if cacheable {
            cacheLock.lock()
            if cache.count >= cacheLimit { cache.removeAll(keepingCapacity: true) }
            cache[key] = Cached(decoded: decoded, size: size, modified: modified)
            cacheLock.unlock()
        }
        return decoded
    }

    private static func decodeUncached(_ url: URL) throws -> Decoded {
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        guard data.count > magic.count, data.prefix(magic.count) == magic else {
            throw PatchPackageError.magic
        }
        let body = data.dropFirst(magic.count)

        // Parse the envelope as a plain dictionary. `PropertyListDecoder` and
        // the feed writers disagree on a few key types (`isPasswordProtected`
        // as a number, `packageID` as a string), and a mismatch there was
        // reported as a "sealed" package even though the key was in band.
        let object: Any
        do {
            object = try PropertyListSerialization.propertyList(
                from: Data(body),
                options: [],
                format: nil
            )
        } catch {
            throw PatchPackageError.plist
        }
        guard let dictionary = object as? [String: Any] else {
            throw PatchPackageError.plist
        }

        func integer(_ key: String) -> Int? {
            if let value = dictionary[key] as? Int { return value }
            if let value = dictionary[key] as? NSNumber { return value.intValue }
            return nil
        }

        func bytes(_ key: String) -> Data? {
            if let value = dictionary[key] as? Data { return value }
            if let value = dictionary[key] as? NSData { return value as Data }
            return nil
        }

        func flag(_ key: String) -> Bool {
            if let value = dictionary[key] as? Bool { return value }
            if let value = dictionary[key] as? NSNumber { return value.boolValue }
            return false
        }

        func uuid(_ key: String) -> UUID? {
            if let value = dictionary[key] as? UUID { return value }
            if let value = dictionary[key] as? String { return UUID(uuidString: value) }
            return nil
        }

        guard let schemaVersion = integer("schemaVersion") else {
            throw PatchPackageError.plist
        }
        guard schemaVersion >= minimumSchema else {
            throw PatchPackageError.schema(schemaVersion)
        }
        guard let packageID = uuid("packageID") else {
            throw PatchPackageError.plist
        }
        guard let encryptedPayload = bytes("encryptedPayload"), !encryptedPayload.isEmpty else {
            throw PatchPackageError.payload
        }
        let scheme = (dictionary["wrappingScheme"] as? String) ?? ""
        guard !flag("isPasswordProtected"), scheme.isEmpty else {
            throw PatchPackageError.privatePayload
        }
        guard let contentKey = bytes("publicContentKey"), contentKey.count == 32 else {
            throw PatchPackageError.privatePayload
        }

        let aad = payloadAAD(packageID: packageID, version: schemaVersion)
        let plaintext: Data
        do {
            plaintext = try open(encryptedPayload, key: contentKey, aad: aad)
        } catch {
            // A feed uploader wrote the UUID lowercased inside the AAD; the
            // loader accepts both, so Nexium must too.
            let legacy = Data(
                "3105PATCH/v\(schemaVersion)/payload/\(packageID.uuidString.lowercased())".utf8
            )
            guard legacy != aad else { throw PatchPackageError.decrypt }
            do {
                plaintext = try open(encryptedPayload, key: contentKey, aad: legacy)
            } catch {
                throw PatchPackageError.decrypt
            }
        }

        let payload: Payload
        do {
            payload = try PropertyListDecoder().decode(Payload.self, from: plaintext)
        } catch {
            throw PatchPackageError.payload
        }

        guard payload.project.id == packageID else {
            throw PatchPackageError.payload
        }
        try validate(payload.project)

        // Some uploaders wrote the digest table with lowercase UUID keys. The
        // loader compares case-insensitively, so Nexium must too, or a valid
        // package like cuello-drag is refused.
        var digests: [String: Data] = [:]
        digests.reserveCapacity(payload.replacementDigests.count)
        for (key, value) in payload.replacementDigests {
            let lowered = key.lowercased()
            guard digests[lowered] == nil else { throw PatchPackageError.digestMismatch }
            digests[lowered] = value
        }
        guard digests.count == payload.project.rules.count else {
            throw PatchPackageError.digestMismatch
        }
        for rule in payload.project.rules {
            let digest = Data(SHA256.hash(data: rule.replacementData))
            guard digests[rule.id.uuidString.lowercased()] == digest else {
                throw PatchPackageError.digestMismatch
            }
        }

        return Decoded(
            packageID: packageID,
            schema: schemaVersion,
            project: payload.project,
            digests: payload.replacementDigests
        )
    }

    // MARK: - Crypto

    private static func open(_ ciphertext: Data, key: Data, aad: Data) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: ciphertext)
        return try AES.GCM.open(box, using: SymmetricKey(data: key), authenticating: aad)
    }

    private static func payloadAAD(packageID: UUID, version: Int) -> Data {
        Data("3105PATCH/v\(version)/payload/\(packageID.uuidString)".utf8)
    }

    // MARK: - Validation

    /// Same rules the loader applies before it writes: canonical bundle id,
    /// a path that stays inside the container, unique ids. The package is
    /// authenticated, but a bad path must still never reach the filesystem.
    private static func validate(_ project: Project) throws {
        let bundles = project.allBundleIdentifiers
        guard !bundles.isEmpty else { throw PatchPackageError.invalidProject }
        for bundle in bundles where !isCanonicalBundle(bundle) {
            throw PatchPackageError.invalidProject
        }

        var ruleIDs = Set<UUID>()
        var targets = Set<String>()
        for rule in project.rules {
            guard
                bundles.contains(rule.bundleID),
                isCanonicalPath(rule.relativePath),
                !rule.replacementFilename.isEmpty,
                rule.replacementFilename.utf8.count <= 255,
                !rule.replacementFilename.contains("/"),
                !rule.replacementFilename.contains("\\"),
                ruleIDs.insert(rule.id).inserted,
                targets.insert(rule.bundleID + "\0" + rule.relativePath).inserted
            else {
                throw PatchPackageError.invalidProject
            }
        }

        var directoryIDs = Set<UUID>()
        var directoryTargets = Set<String>()
        for directory in project.directories {
            guard
                bundles.contains(directory.bundleID),
                isCanonicalPath(directory.relativePath),
                directoryIDs.insert(directory.id).inserted,
                directoryTargets.insert(directory.bundleID + "\0" + directory.relativePath).inserted
            else {
                throw PatchPackageError.invalidProject
            }
        }
        for rule in project.rules where directoryTargets.contains(rule.bundleID + "\0" + rule.relativePath) {
            throw PatchPackageError.invalidProject
        }
    }

    private static func isCanonicalBundle(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            value == raw,
            !value.isEmpty,
            value.utf8.count <= 255,
            !value.contains("/"),
            !value.contains("\\"),
            !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else {
            return false
        }
        let components = value.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count >= 2 else { return false }
        return components.allSatisfy { component in
            guard !component.isEmpty, component.first != "-", component.last != "-" else { return false }
            return component.unicodeScalars.allSatisfy { scalar in
                let code = scalar.value
                return (48...57).contains(code)
                    || (65...90).contains(code)
                    || (97...122).contains(code)
                    || code == 45
            }
        }
    }

    private static func isCanonicalPath(_ raw: String) -> Bool {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            value == raw,
            !value.isEmpty,
            value.utf8.count <= 1024,
            !value.hasPrefix("/"),
            !value.contains("\\"),
            !value.contains("//"),
            !value.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
        else {
            return false
        }
        return value.split(separator: "/", omittingEmptySubsequences: false)
            .allSatisfy { !$0.isEmpty && $0 != "." && $0 != ".." }
    }
}
