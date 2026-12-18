import Foundation
import UIKit
import Darwin
import MachO

/// Jailbreak and runtime-tamper detection.
///
/// Layered rather than exhaustive: filesystem artefacts, dynamic linker state,
/// sandbox escapes, URL scheme handlers and injection markers. Each hit is
/// weighted; a single soft hit does not lock the app, two independent hits do.
enum JailbreakDetector {
    struct Signal {
        let code: String
        let weight: Int
        let detail: String
    }

    static func signals() -> [Signal] {
        var found: [Signal] = []

        if let hit = firstForbiddenPath() {
            found.append(Signal(code: "jb.path", weight: 40, detail: hit))
        }
        if injectedImage() != nil {
            found.append(Signal(code: "jb.image", weight: 55, detail: injectedImage() ?? ""))
        }
        if canEscapeSandbox() {
            found.append(Signal(code: "jb.sandbox", weight: 35, detail: "sandbox write outside container"))
        }
        if canFork() {
            found.append(Signal(code: "jb.fork", weight: 30, detail: "fork() succeeded"))
        }
        if handlesJailbreakScheme() {
            found.append(Signal(code: "jb.scheme", weight: 25, detail: "package manager scheme installed"))
        }
        if hasOverlayWritableSystemPath() {
            found.append(Signal(code: "jb.overlay", weight: 30, detail: "writable system path"))
        }
        return found
    }

    // MARK: - Filesystem

    private static var forbiddenPaths: [String] {
        [
            S.jbCydia, S.jbSileo, S.jbSubstrate, S.jbSubstrateDir, S.jbBash, S.jbSh,
            S.jbSshd, S.jbSsh, S.jbApt, S.jbAptList, S.jbDpkg, S.jbCydiaLauncher,
            S.jbHooker, S.jbHookerJb, S.jbSubstitute, S.jbEllekit, S.jbTweakLoader,
            S.jbFrida, S.jbFridaAlt, S.jbCycript, S.jbRootless,
        ]
    }

    private static func firstForbiddenPath() -> String? {
        let manager = FileManager.default
        for path in forbiddenPaths where manager.fileExists(atPath: path) {
            return "artefact: \(path)"
        }
        return nil
    }

    private static func hasOverlayWritableSystemPath() -> Bool {
        let probes = [S.overlayJb, S.overlayLib]
        for probe in probes {
            let test = probe + "/.nexium-\(UUID().uuidString.prefix(8))"
            if (try? "x".write(toFile: test, atomically: true, encoding: .utf8)) != nil {
                try? FileManager.default.removeItem(atPath: test)
                return true
            }
        }
        return false
    }

    // MARK: - Dynamic linker

    private static var injectionNeedles: [String] {
        [
            S.dylSubstrate, S.dylSubstrateLoader, S.dylSubstitute, S.dylHooker,
            S.dylEllekit, S.dylFrida, S.dylCycript, S.dylTweakInject, S.dylRocket,
            S.dylSSLKill, S.dylChoicy, S.dylLiberty, S.dylShadow, S.dylXcon,
        ]
    }

    /// The kernel chain is refused when the process already carries a
    /// jailbreak/hooking injection. In that environment a success verdict is
    /// not attributable to the chain and a failure can destabilize a process
    /// whose state is already patched by something else.
    static func refusesKernelChainInInjectedProcess() -> Bool {
        guard let image = injectedImage() else { return false }
        Diagnostics.log(.sandbox, "kernel: proceso con inyección \(image); no se lanza la cadena")
        return true
    }

    private static func injectedImage() -> String? {
        let count = _dyld_image_count()
        guard count > 0 else { return nil }
        for index in 0..<count {
            guard let raw = _dyld_get_image_name(index) else { continue }
            let path = String(cString: raw).lowercased()
            for needle in injectionNeedles where path.contains(needle.lowercased()) {
                return "image: \(path)"
            }
        }
        return nil
    }

    // MARK: - Runtime capability probes

    private static func canEscapeSandbox() -> Bool {
        // /private/jailbreak.txt is root-owned on every modern layout, so even
        // a jailbroken app normally fails that write. Probe the one directory
        // a sandbox-escaped mobile process can actually reach.
        SandboxBridge.canWriteOutsideContainer()
    }

    private static func canFork() -> Bool {
        let rtldDefault = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(rtldDefault, "fork") else { return false }
        typealias ForkFn = @convention(c) () -> pid_t
        let call = unsafeBitCast(symbol, to: ForkFn.self)
        let pid = call()
        if pid == 0 {
            // Child: exit immediately, never run app code twice.
            _exit(0)
        }
        return pid > 0
    }

    private static func handlesJailbreakScheme() -> Bool {
        let schemes = [S.schemeCydia, S.schemeSileo, S.schemeZbra, S.schemeFilza]
        for scheme in schemes {
            guard let url = URL(string: "\(scheme)://") else { continue }
            if UIApplication.shared.canOpenURL(url) { return true }
        }
        return false
    }

    // MARK: - Frida port sweep

    /// Frida's default agent listens on 27042/27043. A very short, non-blocking
    /// connect tells us whether the daemon is up on this device.
    static func fridaDaemonListening() -> Bool {
        let ports: [UInt16] = [27042, 27043]
        for port in ports where isPortOpen(port: port) { return true }
        return false
    }

    private static func isPortOpen(port: UInt16) -> Bool {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }

        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)

        let result = withUnsafePointer(to: &address) { pointer -> Int32 in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { rebound in
                connect(descriptor, rebound, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }
}
