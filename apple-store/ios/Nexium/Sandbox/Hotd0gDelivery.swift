import Foundation
import CryptoKit

/// Writes a verified package into a reachable loader inbox through hotd0g.
///
/// The token is consumed once; every write below is ordinary POSIX against a
/// path the sandbox now allows. Nexium re-reads the destination and compares
/// SHA-256 before it claims delivery.
enum Hotd0gDelivery {
    struct Delivery {
        let url: URL
        let route: Hotd0gEscape.Route
        let tokenClass: String
        let target: AppContainerMatch?
        let loader: AppContainerMatch?
    }

    enum Failure: LocalizedError {
        case daemon(String)
        case refused(String)
        case write(String)

        var errorDescription: String? {
            switch self {
            case .daemon(let detail):
                return "hotd0g no conectó: \(detail)"
            case .refused(let detail):
                return "El escape no dio escritura: \(detail)"
            case .write(let detail):
                return "No se pudo escribir el paquete: \(detail)"
            }
        }
    }

    private static let knownBundles = [
        "com.dts.freefiremax",
        "com.dts.freefireth",
    ]

    static func deliver(package: URL, bundles: [String]) -> Result<Delivery, Failure> {
        let connection = Hotd0gEscape.connect()
        guard connection else {
            let log = Hotd0gEscape.recentLog.suffix(3).joined(separator: " | ")
            return .failure(.daemon(log.isEmpty ? "sin respuesta" : log))
        }

        let loader = AppContainerLocator.locateContaining(["trystore", "3105"])
        let wanted = bundles + knownBundles
        let target = AppContainerLocator.locate(bundles: wanted)

        guard let source = try? Data(contentsOf: package, options: [.mappedIfSafe]) else {
            return .failure(.write("el paquete descargado no se puede leer"))
        }
        let digest = SHA256.hash(data: source)

        let destinations = DeliveryPlan.candidates(
            tryStoreContainer: loader?.path,
            targetContainer: target?.path
        )

        var lastError = "sin destino"
        for destination in destinations {
            let folder = URL(fileURLWithPath: destination, isDirectory: true)
            let parent = folder.deletingLastPathComponent()
            let grant = Hotd0gEscape.grant(parent.path)
            if !grant.ok {
                lastError = grant.detail
                continue
            }

            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let file = folder.appendingPathComponent(package.lastPathComponent)
                try? FileManager.default.removeItem(at: file)
                try source.write(to: file, options: .atomic)

                guard
                    let written = try? Data(contentsOf: file, options: [.mappedIfSafe]),
                    SHA256.hash(data: written) == digest
                else {
                    lastError = "la copia no coincide en \(destination)"
                    continue
                }

                return .success(
                    Delivery(
                        url: file,
                        route: grant.route,
                        tokenClass: grant.tokenClass,
                        target: target,
                        loader: loader
                    )
                )
            } catch {
                lastError = error.localizedDescription
            }
        }

        return .failure(.refused(lastError))
    }
}
