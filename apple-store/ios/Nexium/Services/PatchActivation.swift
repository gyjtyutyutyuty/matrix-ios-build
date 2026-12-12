import Foundation
import SwiftUI
import UIKit

/// Structural checks for a `.TRYSTORE` container.
///
/// Magic is `3105PATCH\0`, then a binary plist with `schemaVersion`,
/// `packageID` and an AES-wrapped payload. Nexium verifies structure and hash;
/// it never decrypts the payload — the loader holds the bundle-bound key.
struct PatchPackage {
    let schema: Int
    let packageID: String
    let encrypted: Bool
    let byteCount: Int
    let payloadBytes: Int

    static func inspect(_ url: URL) throws -> PatchPackage {
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        guard data.count > 16 else { throw PatchPackageError.truncated }

        let magic = String(decoding: data.prefix(10), as: UTF8.self)
        guard magic == "3105PATCH\u{0}" else { throw PatchPackageError.magic }

        let body = data.subdata(in: 10..<data.count)
        guard
            let object = try? PropertyListSerialization.propertyList(from: body, options: [], format: nil),
            let dictionary = object as? [String: Any]
        else {
            throw PatchPackageError.plist
        }

        // Head/neck/drag/pecho ship schema 2; the 3105 variants still ship
        // schema 1. Both are valid 3105 containers.
        let schema = dictionary["schemaVersion"] as? Int ?? 0
        guard schema >= 1 else { throw PatchPackageError.schema(schema) }

        guard let payload = dictionary["encryptedPayload"] as? Data, !payload.isEmpty else {
            throw PatchPackageError.payload
        }

        return PatchPackage(
            schema: schema,
            packageID: dictionary["packageID"] as? String ?? "—",
            encrypted: dictionary["isPasswordProtected"] as? Bool ?? false,
            byteCount: data.count,
            payloadBytes: payload.count
        )
    }
}

enum PatchPackageError: LocalizedError {
    case truncated
    case magic
    case plist
    case schema(Int)
    case payload

    var errorDescription: String? {
        switch self {
        case .truncated: return "Paquete incompleto."
        case .magic: return "No es un paquete 3105."
        case .plist: return "Cabecera del paquete dañada."
        case .schema(let value): return "Esquema \(value) no soportado."
        case .payload: return "El paquete no contiene carga."
        }
    }
}

enum PatchActivationState: Equatable {
    case idle
    case verified
    case installed(String)
    case delivered(String)
    case failed(String)

    var title: String {
        switch self {
        case .idle: return "SIN VERIFICAR"
        case .verified: return "VERIFICADO"
        case .installed: return "INSTALADO"
        case .delivered: return "ENTREGADO"
        case .failed: return "ERROR"
        }
    }

    var detail: String? {
        switch self {
        case .installed(let path), .delivered(let path):
            return (path as NSString).lastPathComponent
        case .failed(let message):
            return message
        default:
            return nil
        }
    }

    var isReady: Bool {
        switch self {
        case .installed, .delivered: return true
        default: return false
        }
    }

    var encoded: String {
        switch self {
        case .idle: return "idle"
        case .verified: return "verified"
        case .installed(let path): return "installed|\(path)"
        case .delivered(let path): return "delivered|\(path)"
        case .failed(let message): return "failed|\(message)"
        }
    }

    init(encoded: String) {
        let parts = encoded.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let head = String(parts.first ?? "idle")
        let tail = parts.count > 1 ? String(parts[1]) : ""
        switch head {
        case "verified": self = .verified
        case "installed": self = .installed(tail)
        case "delivered": self = .delivered(tail)
        case "failed": self = .failed(tail)
        default: self = .idle
        }
    }
}

/// Delivery pipeline for verified packages.
///
/// "Entregado" means the loader was asked to import the file. Nexium cannot
/// confirm the loader applied it, so it never shows "ACTIVO" on its own.
enum PatchActivationStore {
    enum Outcome {
        case share(URL)
        case installed(URL)
        case delivered(URL)
        case failed(String)
    }

    private static let storageKey = "nexium.patch.activation.v1"

    static func slot(_ patch: AimPatch) -> String {
        "\(patch.id)#\(patch.sha256.prefix(12))"
    }

    static func load() -> [String: PatchActivationState] {
        guard let raw = UserDefaults.standard.dictionary(forKey: storageKey) as? [String: String] else {
            return [:]
        }
        return raw.mapValues(PatchActivationState.init(encoded:))
    }

    static func save(_ states: [String: PatchActivationState]) {
        UserDefaults.standard.set(states.mapValues(\.encoded), forKey: storageKey)
    }

    /// Verifies structure, then either installs into a reachable loader
    /// container or hands the file back for the share sheet.
    @MainActor
    static func activate(
        _ patch: AimPatch,
        packageURL: URL,
        environment: RuntimeEnvironment
    ) -> Outcome {
        guard packageURL.pathExtension.uppercased() == "TRYSTORE" else {
            return .failed("El archivo no es un paquete .TRYSTORE.")
        }

        do {
            _ = try PatchPackage.inspect(packageURL)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "No se pudo verificar el paquete."
            return .failed(message)
        }

        // A verified package still reaches the user when the container copy is
        // refused: the share sheet is the fallback, not an error.
        if environment.sandboxWritable,
           let container = SandboxBridge.loaderContainer(),
           SandboxBridge.extend(container.path),
           let installed = try? SandboxBridge.install(package: packageURL, into: container) {
            if let scheme = LoaderBridge.handoffScheme(),
               LoaderBridge.openImport(file: installed, scheme: scheme) {
                return .delivered(installed)
            }
            return .installed(installed)
        }

        return .share(packageURL)
    }

    static func state(for outcome: Outcome) -> PatchActivationState {
        switch outcome {
        case .share: return .verified
        case .installed(let url): return .installed(url.path)
        case .delivered(let url): return .delivered(url.path)
        case .failed(let message): return .failed(message)
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
