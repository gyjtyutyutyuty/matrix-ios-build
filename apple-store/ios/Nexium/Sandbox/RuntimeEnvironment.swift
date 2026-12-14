import Foundation
import UIKit

/// Host capabilities, measured once at runtime.
///
/// Nothing here is assumed from the OS number: a flag is only true when a probe
/// actually succeeded. On a stock phone every sandbox flag stays false and the
/// patch pipeline falls back to the share sheet.
struct RuntimeEnvironment {
    enum Installer: String {
        case trollStore = "TrollStore"
        case sideload = "Sideload"
        case appStore = "App Store"
        case unknown = "Desconocido"
    }

    let osVersion: String
    let major: Int
    let minor: Int
    let installer: Installer
    let jailbroken: Bool
    let rootless: Bool
    let sandboxWritable: Bool
    let loaderScheme: String?
    let note: String
    var escape: EscapeCapability = .none

    var isIOS27OrNewer: Bool { major >= 27 }

    var sandboxLabel: String {
        sandboxWritable ? "Escritura extendida" : "Contenedor cerrado"
    }

    /// The sandbox route Nexium can actually use, independent of kernel.
    var escapeLabel: String {
        escape.isAvailable ? escape.label : "sin ruta"
    }

    var loaderLabel: String {
        loaderScheme.map { "\($0)://" } ?? "Share Sheet"
    }

    // Capabilities do not change between two taps: measure once per launch.
    @MainActor private static var cachedProbe: RuntimeEnvironment?

    /// Cheap probes only: no fork, no frida sweep, no network.
    @MainActor
    static func probe() -> RuntimeEnvironment {
        if let cachedProbe { return cachedProbe }
        let measured = measure()
        cachedProbe = measured
        return measured
    }

    @MainActor
    private static func measure() -> RuntimeEnvironment {
        let version = ProcessInfo.processInfo.operatingSystemVersion

        let rootless = FileManager.default.fileExists(atPath: "/var/jb")
        let artefacts = [
            "/var/jb",
            "/Applications/Sileo.app",
            "/usr/bin/apt",
            "/usr/lib/libsubstrate.dylib",
            "/usr/lib/libellekit.dylib",
        ]
        let artefactHit = artefacts.contains { FileManager.default.fileExists(atPath: $0) }

        let schemeHit = ["cydia", "sileo", "zbra"].contains { scheme in
            guard let url = URL(string: "\(scheme)://") else { return false }
            return UIApplication.shared.canOpenURL(url)
        }

        let sandboxWritable = SandboxBridge.canWriteOutsideContainer()
        let loaderScheme = LoaderBridge.detectedScheme()
        let trollStore = LoaderBridge.isInstalled("apple-magnifier")
        let jailbroken = rootless || artefactHit || schemeHit || sandboxWritable

        let installer: Installer
        if trollStore {
            installer = .trollStore
        } else if jailbroken {
            installer = .sideload
        } else {
            installer = .unknown
        }

        let major = version.majorVersion
        let escape = EscapeCapability.forVersion(
            major: major,
            minor: version.minorVersion,
            patch: version.patchVersion
        )

        let note: String
        if sandboxWritable {
            note = "Sandbox extendido activo: el parche se copia al contenedor del cargador."
        } else if escape.isAvailable {
            note = "Ruta \(escape.label): el parche se escribe en el contenedor alcanzado y se confirma por SHA-256."
        } else if loaderScheme != nil {
            note = "Cargador detectado: el paquete se entrega por URL y se confirma en la app destino."
        } else {
            note = "Sin escape de sandbox: el paquete se entrega por Share Sheet."
        }

        return RuntimeEnvironment(
            osVersion: "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)",
            major: major,
            minor: version.minorVersion,
            installer: installer,
            jailbroken: jailbroken,
            rootless: rootless,
            sandboxWritable: sandboxWritable,
            loaderScheme: loaderScheme,
            note: note,
            escape: escape
        )
    }
}
