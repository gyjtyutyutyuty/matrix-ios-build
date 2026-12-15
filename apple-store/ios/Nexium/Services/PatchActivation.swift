import Foundation
import CryptoKit
import SwiftUI
import UIKit

/// SHA-256 check against the catalogue. The worker already serves only known
/// bytes; this catches a truncated download or a swapped file between the
/// HTTP layer and the loader.
enum PatchDigest {
    static func matches(_ url: URL, expected: String) -> Bool {
        let wanted = expected.lowercased()
        guard wanted.count == 64 else { return false }
        guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]) else { return false }
        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        return digest == wanted
    }
}

/// Structural checks for a `.NEXIUM` container.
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

    /// Envelope-only check: password protection and the wrapping scheme are
    /// plain plist keys, so the note about a sealed package costs one parse.
    /// Decoding the whole payload for it meant every apply decrypted and
    /// parsed the package twice.
    static func isSealed(_ url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]), data.count > 10 else {
            return true
        }
        let body = data.dropFirst(10)
        guard
            let object = try? PropertyListSerialization.propertyList(
                from: Data(body),
                options: [],
                format: nil
            ),
            let dictionary = object as? [String: Any]
        else {
            return true
        }
        if let flag = dictionary["isPasswordProtected"] as? Bool, flag { return true }
        if let number = dictionary["isPasswordProtected"] as? NSNumber, number.boolValue { return true }
        if let scheme = dictionary["wrappingScheme"] as? String, !scheme.isEmpty { return true }
        guard let key = dictionary["publicContentKey"] as? Data, key.count == 32 else { return true }
        return false
    }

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
    case privatePayload
    case decrypt
    case digestMismatch
    case invalidProject

    var errorDescription: String? {
        switch self {
        case .truncated: return "Paquete incompleto."
        case .magic: return "No es un paquete 3105."
        case .plist: return "Cabecera del paquete dañada."
        case .schema(let value): return "Esquema \(value) no soportado."
        case .payload: return "El paquete no contiene carga."
        case .privatePayload: return "Al paquete le falta la clave de contenido; ábrelo con el cargador."
        case .decrypt: return "No se pudo descifrar la carga del paquete."
        case .digestMismatch: return "La carga no coincide con sus digests."
        case .invalidProject: return "El proyecto del paquete tiene rutas o ids inválidos."
        }
    }
}

enum PatchActivationState: Equatable {
    case idle
    case verified
    case applied(String)
    case installed(String)
    case delivered(String)
    case active(String)
    case failed(String)

    var title: String {
        switch self {
        case .idle: return "SIN VERIFICAR"
        case .verified: return "VERIFICADO"
        case .applied: return "APLICADO"
        case .installed: return "INSTALADO"
        case .delivered: return "ENTREGADO"
        case .active: return "ACTIVO"
        case .failed: return "ERROR"
        }
    }

    var detail: String? {
        switch self {
        case .applied(let path), .installed(let path), .delivered(let path), .active(let path):
            return (path as NSString).lastPathComponent
        case .failed(let message):
            return message
        default:
            return nil
        }
    }

    var isReady: Bool {
        switch self {
        case .applied, .installed, .delivered, .active: return true
        default: return false
        }
    }

    /// Only a delivered package can be audited; a verified-but-unwritten one
    /// has nothing on disk to look for.
    var canAudit: Bool {
        switch self {
        case .installed, .delivered: return true
        default: return false
        }
    }

    var evidencePath: String? {
        switch self {
        case .applied(let path), .installed(let path), .delivered(let path), .active(let path): return path
        default: return nil
        }
    }

    var encoded: String {
        switch self {
        case .idle: return "idle"
        case .verified: return "verified"
        case .applied(let path): return "applied|\(path)"
        case .installed(let path): return "installed|\(path)"
        case .delivered(let path): return "delivered|\(path)"
        case .active(let path): return "active|\(path)"
        case .failed(let message): return "failed|\(message)"
        }
    }

    init(encoded: String) {
        let parts = encoded.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let head = String(parts.first ?? "idle")
        let tail = parts.count > 1 ? String(parts[1]) : ""
        switch head {
        case "verified": self = .verified
        case "applied": self = .applied(tail)
        case "installed": self = .installed(tail)
        case "delivered": self = .delivered(tail)
        case "active": self = .active(tail)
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
        case share(URL, String?)
        case applied(PatchInstaller.Report)
        case installed(URL)
        case delivered(URL)
        case failed(String)
    }

    private static let storageKey = "nexium.patch.activation.v1"
    static let changed = Notification.Name("nexium.patch.activation.changed")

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
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// Verifies structure and hash, then either installs into a reachable
    /// loader container or hands the file back for the share sheet.
    @MainActor
    static func activate(
        _ patch: AimPatch,
        packageURL: URL,
        environment: RuntimeEnvironment
    ) async -> Outcome {
        let ext = packageURL.pathExtension.uppercased()
        guard ext == "NEXIUM" || ext == "TRYSTORE" else {
            return .failed("El archivo no es un paquete .NEXIUM.")
        }

        // The runner asks first, but this is the writer. A patched card that
        // calls straight into activation still meets a fresh token and a live
        // digest here.
        let proof = Entitlement.evaluate(fresh: true)
        guard proof.isGranted else {
            let reason = proof.reason.isEmpty ? "Activa una key para aplicar parches." : proof.reason
            Diagnostics.log(.patch, "\(patch.id) bloqueado en el escritor: \(reason)")
            return .failed(reason)
        }

        do {
            _ = try PatchPackage.inspect(packageURL)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "No se pudo verificar el paquete."
            return .failed(message)
        }

        guard PatchDigest.matches(packageURL, expected: patch.sha256) else {
            return .failed("El SHA-256 no coincide con el catálogo.")
        }

        // Only the wording depends on this probe: a package without an in-band
        // key cannot be written here, and the note says so. Every package that
        // does carry one runs the install path below, no exceptions.
        let sealed = PatchPackage.isSealed(packageURL)

        // The escape is the primary route: run the chain for this build, then
        // decode the package and write each rule into the real destination
        // inside the target container. This is the same payload shape TryStore
        // applies, so the loader sees exactly the files it wrote itself.
        // A package whose envelope carries no in-band key still gets the
        // install attempt: PatchInstaller decodes and verifies on its own and
        // reports the exact reason. Skipping here made every card fall back to
        // the loader with a "sealed" note the packages do not deserve.
        var escapeNote: String?
        let escapeStart = DispatchTime.now().uptimeNanoseconds
        if SandboxAccess.isSupported {
            // A failed whole-root grant is not the end of the road: the
            // container manager and LaunchServices hand out a token for the
            // one path the install needs. `PatchInstaller` resolves and
            // verifies that path itself, so attempt it every time and let the
            // install report the precise step that failed.
            // A grant from an earlier apply is still valid for this launch;
            // running the chain again only adds seconds.
            var ready = SandboxAccess.isReady
            // bad_query pays per container, not for the whole data root. The
            // global probe can take minutes on 26.5 and every install then
            // repeats the per-container grant anyway, so go straight there.
            if !ready, SandboxAccess.backend != .badQuery {
                ready = await Task.detached(priority: .userInitiated) {
                    SandboxAccess.activate()
                }.value
            }
            if !ready, SandboxAccess.backend != .badQuery {
                Diagnostics.log(
                    .sandbox,
                    "\(SandboxAccess.backend.title): sin token global; intentando ruta por contenedor"
                )
            }

            Diagnostics.log(
                .sandbox,
                "\(SandboxAccess.backend.title) activo en \(elapsed(escapeStart)) ms · ready=\(ready)"
            )
            let bundles = PatchTargets.bundles(for: patch)
            let installStart = DispatchTime.now().uptimeNanoseconds
            let digest = patch.sha256
            let installed = await Task.detached(priority: .userInitiated) {
                PatchInstaller.install(
                    packageURL: packageURL,
                    preferredBundles: bundles,
                    expectedSHA: digest
                )
            }.value
            Diagnostics.log(.sandbox, "install \(patch.id) · \(elapsed(installStart)) ms")

            switch installed {
            case .success(let report):
                Diagnostics.log(
                    .sandbox,
                    "\(SandboxAccess.backend.title) aplicó \(report.project): \(report.files.count) archivo(s) en \(report.bundleID)"
                )
                return .applied(report)
            case .failure(let error):
                // Name the chain in the note: on 26.x a refused bad_query
                // must not look like a missing container.
                let detail = error.errorDescription ?? "sin detalle"
                escapeNote = "\(SandboxAccess.backend.title): \(detail)"
                Diagnostics.log(
                    .sandbox,
                    "\(SandboxAccess.backend.title): sin escritura para \(patch.id) · \(error.errorDescription ?? "sin detalle")"
                )
            }
        } else {
            let v = SandboxAccess.version
            let build = ExploitSupportPolicy.osBuild
            escapeNote = "iOS \(v.major).\(v.minor).\(v.patch) (\(build)) no tiene ruta verificada."
        }

        // A jailbreak or a loader that already granted the process write
        // access needs no escape: copy straight into the loader container.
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

        // HOLO BLUE is a skin, not a loadout package: the share sheet's
        // save option only invited people to download a file they cannot
        // import by hand. A failure reports the reason instead.
        if patch.group == "holo" || patch.id == "holo-blue" {
            return .failed(escapeNote ?? "No se pudo escribir \(patch.name) en el contenedor.")
        }

        // A verified package still reaches the user when every write is
        // refused: the share sheet is the fallback, and the note carries the
        // precise step that failed instead of a generic "sealed" label.
        if sealed {
            return .share(packageURL, escapeNote ?? "El cargador importa este paquete.")
        }
        return .share(packageURL, escapeNote)
    }

    private static func elapsed(_ start: UInt64) -> Int {
        Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
    }

    static func state(for outcome: Outcome) -> PatchActivationState {
        switch outcome {
        case .share: return .verified
        case .applied(let report):
            return .applied(report.files.first ?? report.container)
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
