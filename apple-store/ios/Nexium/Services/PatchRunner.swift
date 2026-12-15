import Foundation

/// One activation path for every surface: the pill grid, the HOLO card, a
/// deep link and the Atajos intent all call this so the state, the log and the
/// package handling cannot drift apart.
@MainActor
enum PatchRunner {
    struct Outcome {
        let state: PatchActivationState
        let message: String
        let success: Bool
        let share: URL?
    }

    static func run(_ patch: AimPatch, licenseKey: String) async -> Outcome {
        // The caller's key is a hint, never the proof: the grant is re-derived
        // here from the signed token, so a patched screen that skips its own
        // check still lands in a runner that refuses.
        let grant = Entitlement.evaluate()
        guard case .granted(let token) = grant else {
            let reason = grant.reason.isEmpty ? "Activa una key para descargar parches." : grant.reason
            Diagnostics.log(.patch, "\(patch.name) bloqueado: \(reason)")
            return Outcome(state: .failed(reason), message: reason, success: false, share: nil)
        }
        let verifiedKey = token.key

        let environment = RuntimeEnvironment.probe()

        do {
            let started = DispatchTime.now().uptimeNanoseconds
            let url = try await PatchService.shared.package(for: patch, licenseKey: verifiedKey)
            Diagnostics.log(.patch, "\(patch.name) paquete listo · \(elapsed(started)) ms")
            let delivered = await PatchActivationStore.activate(patch, packageURL: url, environment: environment)
            Diagnostics.log(.patch, "\(patch.name) pipeline · \(elapsed(started)) ms")
            let state = PatchActivationStore.state(for: delivered)

            var stored = PatchActivationStore.load()
            stored[PatchActivationStore.slot(patch)] = state
            PatchActivationStore.save(stored)

            let message: String
            var share: URL?
            var success = false

            switch delivered {
            case .share(let url, let note):
                share = url
                let reason = note ?? "Sin acceso directo al contenedor."
                message = "\(patch.name) listo. \(reason) Elige el cargador para importarlo."
                Diagnostics.log(.patch, "\(patch.name): listo para el cargador · \(reason)")
            case .applied(let report):
                success = true
                message = "\(patch.name) aplicado en \(report.bundleID)."
                Diagnostics.log(.patch, "\(patch.name) aplicado · \(report.files.count) archivo(s) · \(report.bundleID)")
                PatchFeedback.apply()
                VoiceFeedback.announce("Parche aplicado.")
            case .installed:
                success = true
                message = "\(patch.name) instalado en el contenedor del cargador."
                Diagnostics.log(.patch, "\(patch.name) instalado en el contenedor del cargador.")
                PatchFeedback.apply()
                VoiceFeedback.announce("Parche aplicado.")
            case .delivered:
                success = true
                message = "\(patch.name) entregado al cargador."
                Diagnostics.log(.patch, "\(patch.name) entregado al cargador.")
                PatchFeedback.apply()
                VoiceFeedback.announce("Parche aplicado.")
            case .failed(let detail):
                message = detail
                Diagnostics.log(.patch, "\(patch.name) falló: \(detail)")
                VoiceFeedback.announce("No se pudo aplicar el parche.")
            }

            return Outcome(state: state, message: message, success: success, share: share)
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "No se pudo descargar el parche."
            Diagnostics.log(.patch, "\(patch.name) descarga falló: \(message)")
            return Outcome(state: .failed(message), message: message, success: false, share: nil)
        }
    }

    private static func elapsed(_ start: UInt64) -> Int {
        Int((DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
    }

    static func audit(_ patch: AimPatch) async -> String {
        let path = PatchActivationStore.load()[PatchActivationStore.slot(patch)]?.evidencePath ?? ""
        let result = await Task.detached(priority: .userInitiated) {
            _ = SandboxAccess.isReady || SandboxAccess.activate()
            return ActivationAudit.audit(packageID: patch.packageID, deliveredPath: path)
        }.value

        if case .applied(let evidence) = result.verdict {
            var stored = PatchActivationStore.load()
            stored[PatchActivationStore.slot(patch)] = .active(evidence)
            PatchActivationStore.save(stored)
            Haptics.success()
            return "\(patch.name) activo: el cargador registró el paquete."
        }
        Haptics.tap()
        return result.summary
    }

    /// Puts the game's original bytes back from the apply-time backup and
    /// clears the slot so the card returns to LISTO.
    static func restore(_ patch: AimPatch) async -> Outcome {
        await Task.detached(priority: .userInitiated) {
            SandboxAccess.activate()
        }.value

        let result = await Task.detached(priority: .userInitiated) {
            PatchInstaller.restore(packageID: patch.packageID)
        }.value

        switch result {
        case .success(let count):
            var stored = PatchActivationStore.load()
            stored.removeValue(forKey: PatchActivationStore.slot(patch))
            PatchActivationStore.save(stored)
            let message = "\(patch.name) restaurado · \(count) archivo(s) originales."
            Diagnostics.log(.patch, message)
            PatchFeedback.restore()
            VoiceFeedback.announce("Parche restaurado.")
            return Outcome(state: .idle, message: message, success: true, share: nil)
        case .failure(let error):
            let message = error.errorDescription ?? "No se pudo restaurar el parche."
            Diagnostics.log(.patch, "\(patch.name) restaurar falló: \(message)")
            VoiceFeedback.announce("No se pudo restaurar el parche.")
            return Outcome(state: .failed(message), message: message, success: false, share: nil)
        }
    }
}

/// Deep links and the Atajos intent park their request here so the app can pick
/// it up after launch or foregrounding, without a global UI reference.
enum PendingPatchStore {
    private static let key = "nexium.patch.pending"
    static let changed = Notification.Name("nexium.patch.pending")

    static func enqueue(_ id: String) {
        UserDefaults.standard.set(id, forKey: key)
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func take() -> String? {
        guard let value = UserDefaults.standard.string(forKey: key), !value.isEmpty else {
            return nil
        }
        UserDefaults.standard.removeObject(forKey: key)
        return value
    }

    static func peek() -> String? {
        UserDefaults.standard.string(forKey: key)
    }
}
