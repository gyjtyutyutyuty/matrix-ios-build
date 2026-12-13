import AppIntents

/// Patch picker shown in Atajos. The intent does not try to run the download
/// itself: it parks the id and opens the app, where the same `PatchRunner`
/// that the manual buttons use performs the activation with a live license.
enum PatchChoice: String, AppEnum {
    case head
    case neck
    case drag
    case pecho
    case holoBlue = "holo-blue"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Parche NEXIUM"

    static var caseDisplayRepresentations: [PatchChoice: DisplayRepresentation] = [
        .head: "CABEZA",
        .neck: "CUELLO",
        .drag: "DRAG",
        .pecho: "PECHO",
        .holoBlue: "HOLO BLUE",
    ]
}

struct ActivatePatchIntent: AppIntent {
    static var title: LocalizedStringResource = "Activar parche NEXIUM"
    static var description = IntentDescription("Abre NEXIUM y aplica el parche elegido.")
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
        return .result(dialog: "Abriendo NEXIUM para aplicar \(patch.rawValue).")
    }
}

struct NexiumShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ActivatePatchIntent(),
            phrases: [
                "Activar parche en \(.applicationName)",
                "Aplicar parche \(.applicationName)",
            ],
            shortTitle: "Activar parche",
            systemImageName: "bolt.shield.fill"
        )
    }
}
