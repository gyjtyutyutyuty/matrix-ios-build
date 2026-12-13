import CryptoKit
import Foundation

/// Applies a decoded `.NEXIUM` project to the destination container.
///
/// TryStore's own model is `bundleID + relativePath -> replacement bytes`; the
/// package already carries the digests, so every write is verified by reading
/// the file back before the patch is called applied.
enum PatchInstaller {
    struct Report {
        let project: String
        let container: String
        let bundleID: String
        let files: [String]
        let directories: [String]
    }

    enum Failure: LocalizedError {
        case noContainer(String)
        case noGrant(String)
        case write(String, String)
        case verify(String)

        var errorDescription: String? {
            switch self {
            case .noContainer(let bundle):
                return "No encontré el contenedor de \(bundle). ¿Free Fire MAX instalado?"
            case .noGrant(let path):
                return "worse_query no dio acceso a \(path)."
            case .write(let path, let detail):
                return "No se pudo escribir \(path): \(detail)"
            case .verify(let path):
                return "La copia en \(path) no coincide con el paquete."
            }
        }
    }

    // MARK: - Container

    /// Bundle identifier → data container, through worse_query's map first and
    /// the metadata plist second. Returns nil when the app is not installed.
    static func container(for bundleID: String) -> String? {
        let mapped = WorseQueryEscape.identifierPaths()
        if let path = mapped[bundleID], usableContainer(path) {
            return path
        }
        let reverse = WorseQueryEscape.pathIdentifiers()
            .filter { $0.value == bundleID }
            .map(\.key)
            .sorted()
        for path in reverse where usableContainer(path) {
            return path
        }
        return scanContainers(for: bundleID)
    }

    private static let applicationRoot = "/private/var/mobile/Containers/Data/Application"

    private static func scanContainers(for bundleID: String) -> String? {
        _ = WorseQueryEscape.grant(applicationRoot)
        for entry in WorseQueryEscape.list(applicationRoot) where entry.isDirectory {
            let metadata = entry.path + "/" + ContainerMetadata.fileName
            guard
                let data = WorseQueryEscape.read(metadata, limit: 64 * 1024),
                let identifier = ContainerMetadata.identifier(from: data),
                identifier == bundleID
            else {
                continue
            }
            return entry.path
        }
        return nil
    }

    private static func usableContainer(_ path: String) -> Bool {
        _ = WorseQueryEscape.grant(path)
        return WorseQueryEscape.exists(path + "/Documents") || WorseQueryEscape.isWritable(path)
    }

    // MARK: - Install

    /// Deletes nothing: rules overwrite their target and directories are
    /// created. A path that escapes the container is refused by the caller's
    /// decoder before we get here.
    static func install(packageURL: URL, preferredBundles: [String]) -> Result<Report, Failure> {
        let decoded: PatchPayload.Decoded
        do {
            decoded = try PatchPayload.decode(packageURL)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            return .failure(.write(packageURL.lastPathComponent, message))
        }

        let project = decoded.project
        let wanted = preferredBundles + project.allBundleIdentifiers
        var resolved: [(String, String)] = []
        for bundle in wanted {
            guard let path = container(for: bundle) else { continue }
            if !resolved.contains(where: { $0.0 == path }) {
                resolved.append((path, bundle))
            }
        }

        guard let primary = resolved.first else {
            return .failure(.noContainer(preferredBundles.first ?? project.allBundleIdentifiers.first ?? "Free Fire MAX"))
        }

        let root = primary.0
        guard WorseQueryEscape.grant(root) >= 0 else {
            return .failure(.noGrant(root))
        }

        var createdDirectories: [String] = []
        for directory in project.directories {
            guard let base = resolved.first(where: { $0.1 == directory.bundleID })?.0 ?? resolved.first?.0 else {
                continue
            }
            let target = (base as NSString).appendingPathComponent(directory.relativePath)
            let parent = (target as NSString).deletingLastPathComponent
            _ = WorseQueryEscape.grant(parent)
            do {
                try FileManager.default.createDirectory(atPath: target, withIntermediateDirectories: true)
                createdDirectories.append(target)
            } catch {
                return .failure(.write(target, error.localizedDescription))
            }
        }

        var written: [String] = []
        for rule in project.rules {
            guard let base = resolved.first(where: { $0.1 == rule.bundleID })?.0 ?? resolved.first?.0 else {
                continue
            }
            let target = (base as NSString).appendingPathComponent(rule.relativePath)
            let parent = (target as NSString).deletingLastPathComponent
            _ = WorseQueryEscape.grant(parent)

            do {
                try FileManager.default.createDirectory(atPath: parent, withIntermediateDirectories: true)
            } catch {
                return .failure(.write(parent, error.localizedDescription))
            }

            guard WorseQueryEscape.write(rule.replacementData, to: target) else {
                return .failure(.write(target, "escritura rechazada"))
            }

            guard
                let check = WorseQueryEscape.read(target, limit: max(1, rule.replacementData.count + 1)),
                Data(SHA256.hash(data: check)) == Data(SHA256.hash(data: rule.replacementData))
            else {
                return .failure(.verify(target))
            }
            written.append(target)
        }

        return .success(
            Report(
                project: project.name,
                container: root,
                bundleID: primary.1,
                files: written,
                directories: createdDirectories
            )
        )
    }
}
