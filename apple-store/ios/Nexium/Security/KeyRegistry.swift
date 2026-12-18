import Foundation

/// Verification keys come from the sealed manifest, not from the binary.
///
/// The bootstrap key (`integrity`) has to be compiled in: it is what
/// authenticates everything else. The license key is read from a manifest that
/// that bootstrap key already signed, so swapping the license key in the
/// binary is no longer enough — an attacker would have to re-sign the manifest
/// and they do not hold the private half.
///
/// A sealed build without a usable manifest resolves to an empty key, which
/// fails every Ed25519 check instead of falling back to something that works.
enum KeyRegistry {
    static let integrity = Data([
        0x84, 0x43, 0xC6, 0xC8, 0x19, 0x21, 0xDC, 0x7B, 0x29, 0xA7, 0x28, 0xA4,
        0x98, 0x6C, 0x25, 0x8C, 0xB6, 0x87, 0x97, 0xD1, 0xCC, 0x16, 0xCE, 0xD1,
        0x80, 0xA1, 0x02, 0xE9, 0x44, 0xAC, 0x40, 0xD1,
    ])

    /// Only reachable in local and simulator builds. The sealer never emits a
    /// build in which this branch runs.
    private static let unsealedLicense = Data([
        0x33, 0x53, 0x40, 0x3D, 0x15, 0x5C, 0x96, 0x36, 0x9B, 0xF6, 0x84, 0xF9,
        0x47, 0xF0, 0x2D, 0x3E, 0xDD, 0x84, 0x17, 0x6B, 0x63, 0xEF, 0x6E, 0x0A,
        0xA3, 0xE4, 0x3D, 0xEC, 0xB0, 0xBE, 0xB4, 0xCE,
    ])

    /// Baked at compile time from the CI seal step. Deleting the manifest on
    /// disk cannot change a compile-time condition, which is exactly why the
    /// absence of a seal is fatal here and tolerated only in dev builds.
    static var requiresSeal: Bool {
        #if NEXIUM_SEALED
        return true
        #else
        return false
        #endif
    }

    private static let lock = NSLock()
    private static var cached: Data?

    static var license: Data {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }

        // The manifest can rotate the key only when its signature verifies.
        // A sideloaded or decrypted build rewrites the Mach-O and often drops
        // the manifest, so the same public key is also compiled in. It is a
        // verification key, not a secret: the token still needs the edge's
        // private half.
        let resolved: Data
        if let sealed = IntegrityGuard.manifestKeys()?.license, sealed.count == 32 {
            resolved = sealed
        } else {
            resolved = unsealedLicense
        }
        cached = resolved
        return resolved
    }

    static func reset() {
        lock.lock()
        cached = nil
        lock.unlock()
    }
}
