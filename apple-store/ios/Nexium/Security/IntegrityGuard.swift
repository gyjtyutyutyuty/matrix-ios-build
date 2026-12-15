import Foundation
import MachO
import CryptoKit
import UIKit

/// Binary and bundle integrity.
///
/// Two independent proofs:
///   1. A build-time manifest listing SHA-256 digests of the `__TEXT,__text`
///      section and every resource, signed with the release Ed25519 key.
///   2. A live hash of `__TEXT,__text` recomputed from the loaded Mach-O and
///      compared against the manifest.
///
/// The manifest also carries the license verification key, so the key that
/// decides whether a token is genuine is only ever as trustworthy as the
/// build. Patching a check to accept a forged token changes the text section,
/// which the same manifest records.
enum IntegrityGuard {
    struct Report {
        let sealed: Bool
        let manifestVerified: Bool
        let textDigest: String?
        let textMatches: Bool
        let resourceFailures: [String]
        let cryptid: UInt32?

        var failures: [String] {
            var list: [String] = []
            guard sealed else { return list }
            if !manifestVerified { list.append("manifest ausente o firma inválida") }
            if !textMatches { list.append("text section digest mismatch") }
            list.append(contentsOf: resourceFailures.map { "resource drift: \($0)" })
            return list
        }

        var valid: Bool { failures.isEmpty }
    }

    static let manifestName = "IntegrityManifest.json"
    static let signatureName = "IntegrityManifest.sig"

    // MARK: - Manifest

    private static let manifestLock = NSLock()
    private static var manifestCache: (signed: Bool, body: [String: Any]?)?

    /// Parses the manifest once and keeps it only after its Ed25519 signature
    /// verifies against the bootstrap key. Callers get `nil` for anything that
    /// is missing, malformed or unsigned.
    static func signedManifest() -> [String: Any]? {
        manifestLock.lock()
        defer { manifestLock.unlock() }
        if let cache = manifestCache { return cache.body }

        let result = loadSignedManifest()
        manifestCache = result
        return result.body
    }

    /// Public keys embedded by the sealer. `nil` when the manifest is absent
    /// or its signature does not verify.
    static func manifestKeys() -> (license: Data, integrity: Data)? {
        guard
            let body = signedManifest(),
            let keys = body["keys"] as? [String: Any],
            let licenseText = keys["license"] as? String,
            let integrityText = keys["integrity"] as? String,
            let license = Data(base64Encoded: licenseText),
            let integrity = Data(base64Encoded: integrityText),
            license.count == 32,
            integrity.count == 32
        else {
            return nil
        }
        // A manifest signed by the key we compile in cannot claim a different
        // one; if it does, something swapped bodies.
        guard integrity == KeyRegistry.integrity else { return nil }
        return (license, integrity)
    }

    private static func loadSignedManifest() -> (signed: Bool, body: [String: Any]?) {
        let bundle = Bundle.main
        let base = bundle.bundleURL

        guard
            let manifestURL = locate(manifestName, base: base),
            let signatureURL = locate(signatureName, base: base),
            let manifestData = try? Data(contentsOf: manifestURL),
            let signatureText = try? String(contentsOf: signatureURL, encoding: .utf8).trimmed(),
            let signature = Data(base64Encoded: signatureText)
        else {
            return (false, nil)
        }

        guard CryptoBox.verifyEd25519(
            signature: signature,
            message: manifestData,
            publicKey: KeyRegistry.integrity
        ) else {
            return (true, nil)
        }

        guard let body = (try? JSONSerialization.jsonObject(with: manifestData)) as? [String: Any] else {
            return (true, nil)
        }
        return (true, body)
    }

    static func verify() -> Report {
        let requiresSeal = KeyRegistry.requiresSeal
        guard let body = signedManifest() else {
            // Unsealed builds (simulator, local dev) have no proof to check.
            // A sealed build without one is exactly what a repack looks like.
            return Report(
                sealed: requiresSeal,
                manifestVerified: false,
                textDigest: textSectionDigest(),
                textMatches: !requiresSeal,
                resourceFailures: [],
                cryptid: cryptid()
            )
        }

        let base = Bundle.main.bundleURL
        let expectedText = body["text"] as? String
        let resources = body["resources"] as? [String: String] ?? [:]
        let recordedCryptid = (body["cryptid"] as? NSNumber)?.uint32Value ?? 0
        let recordedBundle = body["bundle"] as? String

        let liveCryptid = cryptid() ?? 0
        let live = textSectionDigest()

        // This product ships without FairPlay, so `cryptid` is always 0. The
        // old rule said "cryptid 1 means the text is encrypted, skip the
        // digest" - one byte a patcher flips before editing code. A live or a
        // recorded 1 is now a failure by itself.
        var failures: [String] = []
        if recordedCryptid != 0 || liveCryptid != 0 {
            failures.append("cryptid \(recordedCryptid)/\(liveCryptid)")
        }
        var textMatches = expectedText != nil && expectedText == live
        for (relative, expected) in resources {
            let url = base.appendingPathComponent(relative)
            guard let actual = CryptoBox.sha256Hex(fileAt: url) else {
                failures.append("\(relative) (missing)")
                continue
            }
            if actual != expected {
                failures.append(relative)
            }
        }

        // A repack that keeps the manifest but swaps the bundle identifier is
        // still a different product.
        if let recordedBundle, recordedBundle != Bundle.main.bundleIdentifier {
            failures.append("bundle id")
        }
        // Version and build number replace the Info.plist digest: the plist is
        // the one file every installer rewrites, so its bytes cannot be
        // trusted, but the values a repack needs are pinned here.
        let info = Bundle.main.infoDictionary
        if let recordedShort = body["short"] as? String,
           recordedShort != (info?["CFBundleShortVersionString"] as? String ?? "") {
            failures.append("version")
        }
        if let recordedNumber = body["number"] as? String,
           recordedNumber != (info?["CFBundleVersion"] as? String ?? "") {
            failures.append("build")
        }
        if manifestKeys() == nil {
            failures.append("keys")
            textMatches = false
        }

        return Report(
            sealed: true,
            manifestVerified: true,
            textDigest: live,
            textMatches: textMatches,
            resourceFailures: failures,
            cryptid: cryptid()
        )
    }

    private static func locate(_ name: String, base: URL) -> URL? {
        let direct = base.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: direct.path) { return direct }
        if let resource = Bundle.main.url(forResource: name, withExtension: nil) { return resource }
        return nil
    }

    // MARK: - Mach-O

    /// SHA-256 over `__TEXT,__text` of the main executable, read from memory.
    static func textSectionDigest() -> String? {
        guard let header = _dyld_get_image_header(0) else { return nil }
        return textSectionDigest(header: header)
    }

    private static func textSectionDigest(header: UnsafePointer<mach_header>) -> String? {
        let magic = header.pointee.magic
        guard magic == 0xFEED_FACF || magic == 0xFEED_FACE else { return nil }

        let is64 = magic == 0xFEED_FACF
        let base = UnsafeRawPointer(header)
        let headerSize = is64
            ? MemoryLayout<mach_header_64>.size
            : MemoryLayout<mach_header>.size
        let commandCount = Int(header.pointee.ncmds)

        var cursor = base.advanced(by: headerSize)
        let segmentSize = is64
            ? MemoryLayout<segment_command_64>.size
            : MemoryLayout<segment_command>.size
        let sectionSize = is64
            ? MemoryLayout<section_64>.size
            : MemoryLayout<section>.size
        let segmentCommand: UInt32 = is64 ? UInt32(LC_SEGMENT_64) : UInt32(LC_SEGMENT)
        // The image is PIE: section.addr is the unslid vmaddr.
        let slide = UInt64(max(0, _dyld_get_image_vmaddr_slide(0)))

        for _ in 0..<commandCount {
            let command = cursor.loadUnaligned(as: load_command.self)
            if command.cmd == segmentCommand && command.cmdsize >= UInt32(segmentSize) {
                let segmentName = is64
                    ? sectionName(from: cursor.loadUnaligned(as: segment_command_64.self).segname)
                    : sectionName(from: cursor.loadUnaligned(as: segment_command.self).segname)

                if segmentName == "__TEXT" {
                    var sectionCursor = cursor.advanced(by: segmentSize)
                    for _ in 0..<sectionCount(cursor: cursor, is64: is64) {
                        let name = is64
                            ? sectionName(from: sectionCursor.loadUnaligned(as: section_64.self).sectname)
                            : sectionName(from: sectionCursor.loadUnaligned(as: section.self).sectname)
                        let address: UInt64 = is64
                            ? sectionCursor.loadUnaligned(as: section_64.self).addr
                            : UInt64(sectionCursor.loadUnaligned(as: section.self).addr)
                        let size: UInt64 = is64
                            ? sectionCursor.loadUnaligned(as: section_64.self).size
                            : UInt64(sectionCursor.loadUnaligned(as: section.self).size)

                        if name == "__text", size > 0,
                           let pointer = UnsafeRawPointer(bitPattern: Int(address &+ slide)) {
                            let data = Data(bytes: pointer, count: Int(size))
                            return CryptoBox.sha256Hex(data)
                        }
                        sectionCursor = sectionCursor.advanced(by: sectionSize)
                    }
                }
            }
            cursor = cursor.advanced(by: Int(command.cmdsize))
        }
        return nil
    }

    private static func sectionCount(cursor: UnsafeRawPointer, is64: Bool) -> Int {
        is64
            ? Int(cursor.loadUnaligned(as: segment_command_64.self).nsects)
            : Int(cursor.loadUnaligned(as: segment_command.self).nsects)
    }

    private static func sectionName<T>(from tuple: T) -> String {
        withUnsafeBytes(of: tuple) { raw in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }

    // MARK: - FairPlay

    /// `LC_ENCRYPTION_INFO_64.cryptid` is 1 for a store-encrypted binary and 0
    /// for a decrypted dump. Only meaningful on a physical release build.
    static func cryptid() -> UInt32? {
        #if targetEnvironment(simulator)
        return nil
        #else
        guard let header = _dyld_get_image_header(0) else { return nil }
        let is64 = header.pointee.magic == 0xFEED_FACF
        let base = UnsafeRawPointer(header)
        let headerSize = is64
            ? MemoryLayout<mach_header_64>.size
            : MemoryLayout<mach_header>.size
        var cursor = base.advanced(by: headerSize)
        let encryptionCommand: UInt32 = is64 ? UInt32(LC_ENCRYPTION_INFO_64) : UInt32(LC_ENCRYPTION_INFO)

        for _ in 0..<Int(header.pointee.ncmds) {
            let command = cursor.loadUnaligned(as: load_command.self)
            if command.cmd == encryptionCommand {
                return cursor.loadUnaligned(fromByteOffset: 16, as: UInt32.self)
            }
            cursor = cursor.advanced(by: Int(command.cmdsize))
        }
        return nil
        #endif
    }
}

extension String {
    func trimmed() -> String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
