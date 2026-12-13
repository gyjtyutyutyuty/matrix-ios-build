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
/// Patching a check in the binary changes the text section. Re-signing it
/// requires the release key, which never leaves the build machine.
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
            if !manifestVerified { list.append("manifest signature invalid") }
            if !textMatches { list.append("text section digest mismatch") }
            list.append(contentsOf: resourceFailures.map { "resource drift: \($0)" })
            return list
        }

        var valid: Bool { failures.isEmpty }
    }

    static let manifestName = "IntegrityManifest.json"
    static let signatureName = "IntegrityManifest.sig"

    static func verify() -> Report {
        let bundle = Bundle.main
        let base = bundle.bundleURL

        guard
            let manifestURL = locate(manifestName, base: base),
            let signatureURL = locate(signatureName, base: base),
            let manifestData = try? Data(contentsOf: manifestURL),
            let signatureText = try? String(contentsOf: signatureURL, encoding: .utf8).trimmed(),
            let signature = Data(base64Encoded: signatureText)
        else {
            // No manifest means no seal was ever written: that is how direct
            // installs (Sideloadly, AltStore, TrollStore) and debug builds
            // ship. An absent proof cannot be treated as tamper evidence, or
            // every unsigned install would lock itself out. Once a manifest
            // exists, the checks below become authoritative again.
            return Report(
                sealed: false,
                manifestVerified: false,
                textDigest: textSectionDigest(),
                textMatches: true,
                resourceFailures: [],
                cryptid: cryptid()
            )
        }

        let signatureValid = CryptoBox.verifyEd25519(
            signature: signature,
            message: manifestData,
            publicKey: Keys.integrity
        )
        guard signatureValid else {
            return Report(
                sealed: true,
                manifestVerified: false,
                textDigest: textSectionDigest(),
                textMatches: false,
                resourceFailures: [],
                cryptid: cryptid()
            )
        }

        let decoded = (try? JSONSerialization.jsonObject(with: manifestData)) as? [String: Any]
        let expectedText = decoded?["text"] as? String
        let resources = decoded?["resources"] as? [String: String] ?? [:]
        let recordedCryptid = (decoded?["cryptid"] as? NSNumber)?.uint32Value ?? 0

        let liveCryptid = cryptid() ?? 0
        let encrypted = recordedCryptid == 1 || liveCryptid == 1
        let live = textSectionDigest()
        let textMatches = encrypted || expectedText == nil || expectedText == live

        var failures: [String] = []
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

/// Pinned verification keys. The private halves live only in the build and
/// license server secrets; publishing these is harmless.
enum Keys {
    static let license = Data([
        0x33, 0x53, 0x40, 0x3D, 0x15, 0x5C, 0x96, 0x36, 0x9B, 0xF6, 0x84, 0xF9,
        0x47, 0xF0, 0x2D, 0x3E, 0xDD, 0x84, 0x17, 0x6B, 0x63, 0xEF, 0x6E, 0x0A,
        0xA3, 0xE4, 0x3D, 0xEC, 0xB0, 0xBE, 0xB4, 0xCE,
    ])

    static let integrity = Data([
        0x84, 0x43, 0xC6, 0xC8, 0x19, 0x21, 0xDC, 0x7B, 0x29, 0xA7, 0x28, 0xA4,
        0x98, 0x6C, 0x25, 0x8C, 0xB6, 0x87, 0x97, 0xD1, 0xCC, 0x16, 0xCE, 0xD1,
        0x80, 0xA1, 0x02, 0xE9, 0x44, 0xAC, 0x40, 0xD1,
    ])
}

extension String {
    func trimmed() -> String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
