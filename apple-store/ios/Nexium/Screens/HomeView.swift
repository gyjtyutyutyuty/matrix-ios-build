import SwiftUI

/// Inicio mirrors the web panel one to one: stage, HOLO card, control card,
/// note and wardrobe row. Player data lives in Panel and Stats.
struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var prefs: Prefs
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var voice = VoiceCommand.shared
    @State private var busyPatch: String?
    @State private var activation: [String: PatchActivationState] = [:]

    private var selectedAIM: String {
        state.aimPatches.first(where: { $0.id == state.selectedPatchID })?.name ?? "DRAG"
    }

    /// The control card used to print a fixed date. It now reports the last
    /// line the runner actually wrote, so a stale build is visible.
    private var lastAction: String {
        guard let entry = Diagnostics.entries(.patch).first else {
            return "Sin cambios registrados"
        }
        return entry.message
    }

    private var readyCount: Int {
        activation.values.filter(\.isReady).count
    }

    private var holoPatch: AimPatch? {
        state.aimPatches.first { $0.group == "holo" || $0.id == "holo-blue" }
    }

    private var holoActive: Bool {
        guard let holoPatch else { return false }
        return activation[PatchActivationStore.slot(holoPatch)]?.isReady == true
    }

    private var wardrobeLabel: String {
        let count = state.playerIntel?.items.count ?? 0
        return count > 0 ? "ROPA EQUIPADA · \(count) PIEZAS · 3D" : "JUGADOR · BUSCAR UID"
    }

    var body: some View {
        ScreenScroll(topPadding: 6) {
            HomeHeroStage(
                busyPatch: busyPatch,
                onPatch: { run($0) },
                onAvatar: { state.screen = .panel },
                onKey: { state.screen = .settings },
                outfitURL: state.playerIntel?.profile.outfitURL,
                avatarURL: state.playerIntel?.profile.avatarURL,
                outfitNickname: state.playerIntel?.profile.nickname,
                reduceMotion: prefs.reduceMotion,
                isActive: scenePhase == .active
            )

            HoloPatchCard()

            HomeControlCard(
                active: holoActive,
                selectedAIM: selectedAIM,
                listening: voice.listening,
                status: lastAction,
                readyCount: readyCount,
                onLog: { state.screen = .settings },
                onAim: { run(state.selectedPatchID) },
                onDeactivate: { deactivate() },
                onVoice: { toggleVoice() },
                onHolo: {
                    Haptics.tap()
                    state.show(Toast(text: "HOLO se activa desde su tarjeta.", kind: .info))
                }
            )

            noteRow
            wardrobeRow
        }
        .task {
            activation = PatchActivationStore.load()
            consumePendingPatch()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await state.watchPlayerIntel()
        }
        .task(id: state.license.key) {
            consumePendingPatch()
        }
        .onChange(of: state.pendingPatchID) { _, _ in
            consumePendingPatch()
        }
        .onChange(of: busyPatch) { _, value in
            if value == nil { consumePendingPatch() }
        }
        .onReceive(NotificationCenter.default.publisher(for: PatchActivationStore.changed)) { _ in
            activation = PatchActivationStore.load()
        }
        .refreshable { activation = PatchActivationStore.load() }
        .onDisappear { voice.stop() }
    }

    // MARK: - Rows

    private var noteRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 10))
                .padding(.top, 1)
            Text("El punto de mira se arrastra de lado a lado, como el aim drag del juego.")
                .font(Theme.body(10.5))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Circle()
                .fill(.white.opacity(0.7))
                .frame(width: 5, height: 5)
                .padding(.top, 4)
        }
        .foregroundStyle(Theme.textFaint)
        .padding(.horizontal, 2)
    }

    private var wardrobeRow: some View {
        Button {
            Haptics.tap()
            state.screen = .intel
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "tshirt.fill")
                    .font(.system(size: 12, weight: .semibold))
                Text(wardrobeLabel)
                    .font(Theme.mono(9, weight: .semibold))
                    .tracking(1)
                Spacer()
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textFaint)
            }
            .foregroundStyle(Theme.text.opacity(0.9))
            .padding(.horizontal, 14)
            .frame(height: 46)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.045), .white.opacity(0.015)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(.white.opacity(0.09), lineWidth: 0.8)
                    )
            )
        }
        .buttonStyle(PressStyle())
    }

    // MARK: - Actions

    private func toggleVoice() {
        Haptics.tap()
        if voice.listening {
            voice.stop()
            return
        }
        voice.listen {
            let id = state.selectedPatchID
            let name = state.aimPatches.first(where: { $0.id == id })?.name ?? "PARCHE"
            state.show(Toast(text: "«activar» · \(name)", kind: .success))
            run(id)
        } onError: { message in
            state.show(Toast(text: message, kind: .info))
        }
    }

    private func run(_ id: String) {
        guard let patch = state.aimPatches.first(where: { $0.id == id }) else { return }
        state.selectedPatchID = patch.id
        guard !state.license.key.isEmpty else {
            state.show(Toast(text: "Activa una key para descargar parches.", kind: .info))
            return
        }
        guard busyPatch == nil else { return }

        busyPatch = id
        Task {
            let outcome = await PatchRunner.run(patch, licenseKey: state.license.key)
            activation = PatchActivationStore.load()
            if outcome.success {
                Haptics.success()
                state.show(Toast(text: outcome.message, kind: .success))
            } else {
                Haptics.error()
                state.show(Toast(text: outcome.message, kind: .info))
            }
            busyPatch = nil
        }
    }

    /// A shortcut or a `nexium://patch/<id>` link parks the id. The action only
    /// runs once the cached license is available, so a cold launch does not
    /// race the boot restore.
    private func consumePendingPatch() {
        guard let raw = state.pendingPatchID else { return }
        guard !state.license.key.isEmpty else { return }
        guard busyPatch == nil else { return }
        state.pendingPatchID = nil

        if raw.hasPrefix("restore:") {
            let id = String(raw.dropFirst("restore:".count))
            guard let patch = state.aimPatches.first(where: { $0.id == id }) else {
                state.show(Toast(text: "Ese parche no está en este build.", kind: .info))
                return
            }
            restore(patch)
        } else {
            run(raw)
        }
    }

    /// DESACTIVAR on the control card: put the originals back for the patch
    /// the AIM pill currently points at.
    private func deactivate() {
        guard let patch = state.aimPatches.first(where: { $0.id == state.selectedPatchID }) else {
            state.show(Toast(text: "Elige un parche primero.", kind: .info))
            return
        }
        restore(patch)
    }

    private func restore(_ patch: AimPatch) {        guard busyPatch == nil else { return }
        busyPatch = patch.id
        Task {
            let outcome = await PatchRunner.restore(patch)
            activation = PatchActivationStore.load()
            if outcome.success {
                Haptics.success()
                state.show(Toast(text: outcome.message, kind: .success))
            } else {
                Haptics.error()
                state.show(Toast(text: outcome.message, kind: .info))
            }
            busyPatch = nil
        }
    }
}
