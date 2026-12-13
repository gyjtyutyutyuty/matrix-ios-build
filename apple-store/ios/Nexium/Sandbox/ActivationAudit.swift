import Foundation

/// Looks for proof that a loader actually registered a delivered package.
///
/// Nexium cannot decrypt a `.NEXIUM` payload: `wrappedContentKey` is a
/// 60-byte sealed box and the private key belongs to the loader. So the only
/// honest upgrade from "entregado" to "activo" is a record the loader itself
/// wrote after applying it. This scans a bounded set of loader files for the
/// package UUID and never reads more than 256 KB from one file.
enum ActivationAudit {
    enum Verdict {
        case applied(String)
        case consumed
        case pending
        case unreachable(String)
    }

    struct Result {
        let verdict: Verdict
        let evidence: [String]

        var isApplied: Bool {
            if case .applied = verdict { return true }
            return false
        }

        var summary: String {
            switch verdict {
            case .applied(let path):
                return "Registro del cargador: \((path as NSString).lastPathComponent)"
            case .consumed:
                return "El cargador retiró el paquete, sin registro legible."
            case .pending:
                return "El paquete sigue en la bandeja; el cargador no lo ha tomado."
            case .unreachable(let detail):
                return detail
            }
        }
    }

    static let roots = [
        "Documents",
        "Library/Preferences",
        "Library/Application Support",
    ]
    static let maxDepth = 3
    static let maxFiles = 300
    static let maxBytes = 256 * 1024

    /// Runs on a background task: every read goes through the active escape
    /// (worse_query first, hotd0g second).
    static func audit(packageID: String, deliveredPath: String) -> Result {
        let loader = AppContainerLocator.locateContaining(["trystore", "3105"])
        guard let loader else {
            return Result(
                verdict: .unreachable("Sin contenedor de TryStore: la aplicación la confirma el cargador."),
                evidence: []
            )
        }

        let useWorseQuery = WorseQueryEscape.available
        if useWorseQuery {
            let handle = WorseQueryEscape.grant(loader.path)
            guard handle >= 0 else {
                return Result(
                    verdict: .unreachable("worse_query no dio token sobre el cargador."),
                    evidence: []
                )
            }
        } else {
            let grant = Hotd0gEscape.grant(loader.path)
            guard grant.ok else {
                return Result(
                    verdict: .unreachable("Sin token sobre el cargador: \(grant.detail)"),
                    evidence: []
                )
            }
        }

        var visited = 0
        var evidence: [String] = []

        for root in roots {
            guard visited < maxFiles else { break }
            let base = loader.path + "/" + root
            search(
                directory: base,
                depth: 0,
                packageID: packageID,
                visited: &visited,
                evidence: &evidence
            )
            if let hit = evidence.first {
                return Result(verdict: .applied(hit), evidence: evidence)
            }
        }

        let stillThere = FileManager.default.fileExists(atPath: deliveredPath)
        return Result(verdict: stillThere ? .pending : .consumed, evidence: evidence)
    }

    private static func search(
        directory: String,
        depth: Int,
        packageID: String,
        visited: inout Int,
        evidence: inout [String]
    ) {
        guard depth <= maxDepth, visited < maxFiles else { return }
        let useWorseQuery = WorseQueryEscape.available
        let entries: [(name: String, path: String, isDirectory: Bool, size: Int)]
        if useWorseQuery {
            entries = WorseQueryEscape.list(directory).map { ($0.name, $0.path, $0.isDirectory, $0.size) }
        } else {
            entries = Hotd0gEscape.list(directory).map { ($0.name, $0.path, $0.isDirectory, $0.size) }
        }
        guard !entries.isEmpty else { return }

        for entry in entries {
            if evidence.count > 0 { return }
            guard visited < maxFiles else { return }
            visited += 1

            if entry.isDirectory {
                search(
                    directory: entry.path,
                    depth: depth + 1,
                    packageID: packageID,
                    visited: &visited,
                    evidence: &evidence
                )
                continue
            }
            guard AuditScan.isCandidate(name: entry.name, size: entry.size) else { continue }
            let data = WorseQueryEscape.available
                ? WorseQueryEscape.read(entry.path, limit: maxBytes)
                : Hotd0gEscape.read(entry.path, limit: maxBytes)
            guard let data else { continue }
            if AuditScan.contains(packageID, in: data) {
                evidence.append(entry.path)
            }
        }
    }
}

/// Pure matching rules, testable without a device.
enum AuditScan {
    static func isCandidate(name: String, size: Int) -> Bool {
        let lower = name.lowercased()
        if lower.hasSuffix(".nexium") || lower.hasSuffix(".trystore") { return false }
        if lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".mp4") {
            return false
        }
        return size <= ActivationAudit.maxBytes
    }

    /// Binary plists store ASCII strings as UTF-8, but keyed archives can emit
    /// UTF-16BE. Check both, plus both cases.
    static func contains(_ needle: String, in data: Data) -> Bool {
        guard !needle.isEmpty else { return false }
        for variant in [needle, needle.lowercased(), needle.uppercased()] {
            if data.range(of: Data(variant.utf8)) != nil { return true }
            if data.range(of: utf16BigEndian(variant)) != nil { return true }
        }
        return false
    }

    static func utf16BigEndian(_ value: String) -> Data {
        var out = Data(capacity: value.utf16.count * 2)
        for unit in value.utf16 {
            out.append(UInt8(unit >> 8))
            out.append(UInt8(unit & 0xFF))
        }
        return out
    }
}
