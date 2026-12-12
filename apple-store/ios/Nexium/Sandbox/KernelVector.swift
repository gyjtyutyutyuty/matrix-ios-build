import Foundation
import Darwin

/// What the device can actually run right now.
///
/// Nexium ships no kernel exploit. A public iOS 27 primitive does not exist in
/// this build, so the catalog reports that plainly and the patch pipeline uses
/// a loader or the share sheet instead of pretending. An external vector can be
/// dropped into Documents/Vectors when one becomes available; it must export
/// `nexium_vector_ready` for the probe to accept it.
struct VectorReport: Identifiable {
    enum Status {
        case ready(String)
        case unavailable(String)
    }

    let id: String
    let title: String
    let status: Status

    var isReady: Bool {
        if case .ready = status { return true }
        return false
    }

    var label: String {
        switch status {
        case .ready(let detail): return detail
        case .unavailable(let detail): return detail
        }
    }
}

protocol KernelVectorProvider {
    var id: String { get }
    var title: String { get }
    func probe() -> VectorReport.Status
}

/// A companion primitive supplied out of band and dropped into the app's
/// Documents directory. The probe only reports ready when the dylib loads and
/// exports the expected marker.
struct CompanionVector: KernelVectorProvider {
    let id = "companion"
    let title = "Vector externo"

    func probe() -> VectorReport.Status {
        guard
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        else {
            return .unavailable("Sin Documents")
        }

        let folder = documents.appendingPathComponent("Vectors", isDirectory: true)
        guard
            let entries = try? FileManager.default.contentsOfDirectory(
                at: folder,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ),
            let vector = entries.first(where: { $0.pathExtension.lowercased() == "dylib" })
        else {
            return .unavailable("Coloca un vector en Documentos/Vectors")
        }

        guard let handle = dlopen(vector.path, RTLD_NOW | RTLD_LOCAL) else {
            return .unavailable("El vector no se pudo cargar")
        }
        defer { dlclose(handle) }

        guard dlsym(handle, "nexium_vector_ready") != nil else {
            return .unavailable("Vector sin símbolo nexium_vector_ready")
        }
        return .ready(vector.lastPathComponent)
    }
}

enum KernelVectorCatalog {
    /// Deliberately factual: no exploit names or version ranges are claimed
    /// without a probe behind them.
    @MainActor
    static func reports(for environment: RuntimeEnvironment) -> [VectorReport] {
        var reports: [VectorReport] = []

        reports.append(
            VectorReport(
                id: "sandbox",
                title: "Sandbox extendido",
                status: environment.sandboxWritable
                    ? .ready("Escritura fuera del contenedor")
                    : .unavailable("El contenedor rechaza escrituras")
            )
        )

        let loaderStatus: VectorReport.Status
        if let scheme = environment.loaderScheme {
            loaderStatus = .ready("\(scheme):// detectado")
        } else {
            loaderStatus = .unavailable("Sin cargador registrado")
        }
        reports.append(
            VectorReport(
                id: "loader",
                title: "Cargador de parches",
                status: loaderStatus
            )
        )

        reports.append(
            VectorReport(
                id: "companion",
                title: "Vector externo",
                status: CompanionVector().probe()
            )
        )

        reports.append(
            VectorReport(
                id: "hotd0g",
                title: "Escape hotd0g",
                status: environment.escape.isAvailable
                    ? .ready("\(environment.escape.label) · bookmark → fid → photos")
                    : .unavailable("Fuera de iOS 15 – 27.3")
            )
        )

        if environment.isIOS27OrNewer {
            reports.append(
                VectorReport(
                    id: "ios27",
                    title: "Kernel iOS \(environment.major)",
                    status: .unavailable("Sin vector público conocido")
                )
            )
        }

        return reports
    }
}
