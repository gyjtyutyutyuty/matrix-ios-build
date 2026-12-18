import AppIntents
import Foundation

/// Patch picker shown in Atajos. Every id matches `ContentData.aimPatches`
/// exactly, so the intent, the deep link and the in-app pills all resolve to
/// the same package.
enum PatchChoice: String, AppEnum, CaseIterable {
    case head
    case neck
    case drag
    case pecho
    case antenaBalas = "antena-balas"
    case antenaCuello = "antena-cuello"
    case antenaDrag = "antena-drag"
    case antenaPecho = "antena-pecho"
    case pecho3105
    case cuello3105
    case cuelloDrag = "cuello-drag"
    case holoBlue = "holo-blue"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Parche MATRIX"

    static var caseDisplayRepresentations: [PatchChoice: DisplayRepresentation] = [
        .head: "CABEZA",
        .neck: "CUELLO",
        .drag: "DRAG",
        .pecho: "PECHO",
        .antenaBalas: "ANTENA BALAS",
        .antenaCuello: "ANTENA CUELLO",
        .antenaDrag: "ANTENA DRAG",
        .antenaPecho: "ANTENA PECHO",
        .pecho3105: "PECHO 3105",
        .cuello3105: "CUELLO 3105",
        .cuelloDrag: "CUELLO + DRAG",
        .holoBlue: "HOLO BLUE",
    ]

    var patch: AimPatch? {
        ContentData.aimPatches.first { $0.id == rawValue }
    }

    var displayName: String {
        patch?.name ?? rawValue
    }
}

/// Queues the patch and opens the app. `HomeView` consumes the id once the
/// cached license is available and runs the same `PatchRunner` as the manual
/// button, so a shortcut ends with the package applied, not just the app open.
struct ActivatePatchIntent: AppIntent {
    static var title: LocalizedStringResource = "Activar parche MATRIX"
    static var description = IntentDescription("Abre MATRIX y aplica el parche elegido.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Parche")
    var patch: PatchChoice

    init() {}

    init(patch: PatchChoice) {
        self.patch = patch
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        PendingPatchStore.enqueue(patch.rawValue)
        return .result(dialog: "Aplicando \(patch.displayName) en MATRIX.")
    }
}

/// Puts the original bytes back for a patch that has a backup on disk.
struct RestorePatchIntent: AppIntent {
    static var title: LocalizedStringResource = "Restaurar parche MATRIX"
    static var description = IntentDescription("Abre MATRIX y restaura los archivos originales del parche.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Parche")
    var patch: PatchChoice

    init() {}

    init(patch: PatchChoice) {
        self.patch = patch
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard patch.patch != nil else {
            return .result(dialog: "Ese parche no está en este build.")
        }
        PendingPatchStore.enqueue("restore:" + patch.rawValue)
        return .result(dialog: "Restaurando \(patch.displayName) en MATRIX.")
    }
}

struct NexiumShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ActivatePatchIntent(),
            phrases: [
                "Activar \(\.$patch) en \(.applicationName)",
                "Aplicar \(\.$patch) en \(.applicationName)",
                "Activar parche en \(.applicationName)",
            ],
            shortTitle: "Activar parche",
            systemImageName: "bolt.shield.fill"
        )

        AppShortcut(
            intent: ActivatePatchIntent(patch: .antenaBalas),
            phrases: [
                "Activar antena balas en \(.applicationName)",
                "Aplicar antena balas en \(.applicationName)",
            ],
            shortTitle: "Antena balas",
            systemImageName: "antenna.radiowaves.left.and.right"
        )

        AppShortcut(
            intent: ActivatePatchIntent(patch: .antenaCuello),
            phrases: [
                "Activar antena cuello en \(.applicationName)",
                "Aplicar antena cuello en \(.applicationName)",
            ],
            shortTitle: "Antena cuello",
            systemImageName: "antenna.radiowaves.left.and.right"
        )

        AppShortcut(
            intent: ActivatePatchIntent(patch: .antenaDrag),
            phrases: [
                "Activar antena drag en \(.applicationName)",
                "Aplicar antena drag en \(.applicationName)",
            ],
            shortTitle: "Antena drag",
            systemImageName: "antenna.radiowaves.left.and.right"
        )

        AppShortcut(
            intent: ActivatePatchIntent(patch: .antenaPecho),
            phrases: [
                "Activar antena pecho en \(.applicationName)",
                "Aplicar antena pecho en \(.applicationName)",
            ],
            shortTitle: "Antena pecho",
            systemImageName: "antenna.radiowaves.left.and.right"
        )

        AppShortcut(
            intent: RestorePatchIntent(),
            phrases: [
                "Restaurar \(\.$patch) en \(.applicationName)",
                "Restaurar parche en \(.applicationName)",
            ],
            shortTitle: "Restaurar parche",
            systemImageName: "arrow.uturn.backward.circle.fill"
        )
    }
}
