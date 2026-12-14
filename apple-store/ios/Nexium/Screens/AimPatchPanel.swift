import SwiftUI

/// Patch activation, now hosted on Inicio.
///
/// The four loadout patches are the ones people actually pick; each one is a
/// single button that verifies, hands the package to the loader (or the share
/// sheet) and remembers the outcome. `Comprobar` only appears once a loader
/// record is plausible, because only the loader can prove an apply.
struct AimPatchPanel: View {
    @EnvironmentObject private var state: AppState

    @State private var busyID: String?
    @State private var patchError: String?
    @State private var activation: [String: PatchActivationState] = [:]
    @State private var environment: RuntimeEnvironment?
    @State private var share: SharePayload?
    @State private var checkingID: String?

    private struct SharePayload: Identifiable {
        let id = UUID()
        let url: URL
    }

    private var patches: [AimPatch] {
        let loadout = state.aimPatches.filter(\.isLoadout)
        return loadout.isEmpty ? state.aimPatches : loadout
    }

    /// The 3105 and mixed packages keep their own button too: tapping one
    /// selects it, so DESACTIVAR in the control card restores that exact
    /// package.
    private var variants: [AimPatch] {
        state.aimPatches.filter { !$0.isLoadout && $0.group != "holo" && $0.id != "holo-blue" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                spacing: 8
            ) {
                ForEach(patches) { patch in
                    patchPill(patch)
                }
            }

            if !variants.isEmpty {
                HStack(spacing: 6) {
                    Text("VARIANTES")
                        .font(Theme.body(9, weight: .heavy))
                        .tracking(1.6)
                        .foregroundStyle(Theme.textMuted)
                    Rectangle()
                        .fill(Theme.stroke)
                        .frame(height: 1)
                }

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                    spacing: 8
                ) {
                    ForEach(variants) { patch in
                        patchPill(patch)
                    }
                }
            }

            if let environment {
                Text(environment.note)
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let patchError {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.danger)
                    Text(patchError)
                        .font(Theme.body(10))
                        .foregroundStyle(Theme.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }

            if let patch = patches.first(where: { activation[PatchActivationStore.slot($0)]?.canAudit == true }) {
                Button {
                    verify(patch)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.seal")
                            .font(.system(size: 11, weight: .semibold))
                        Text(checkingID == nil ? "Comprobar entrega" : "Comprobando…")
                            .font(Theme.body(10, weight: .heavy))
                            .tracking(0.4)
                    }
                    .foregroundStyle(Theme.ice)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Theme.surface)
                            .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                    )
                }
                .buttonStyle(PressStyle())
                .disabled(checkingID != nil || busyID != nil)
            }
        }
        .nxCard(padding: 14)
        .onAppear {
            activation = PatchActivationStore.load()
            if environment == nil {
                environment = RuntimeEnvironment.probe()
            }
            if let id = state.pendingPatchID {
                state.pendingPatchID = nil
                if let patch = state.aimPatches.first(where: { $0.id == id }) {
                    download(patch)
                }
            }
        }
        .onChange(of: state.pendingPatchID) { _, id in
            guard let id else { return }
            state.pendingPatchID = nil
            guard let patch = state.aimPatches.first(where: { $0.id == id }) else { return }
            download(patch)
        }
        .onReceive(NotificationCenter.default.publisher(for: PatchActivationStore.changed)) { _ in
            activation = PatchActivationStore.load()
        }
        .sheet(item: $share) { payload in
            ShareSheet(items: [payload.url])
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PARCHES AIM")
                    .font(Theme.body(9, weight: .heavy))
                    .tracking(1.8)
                    .foregroundStyle(Theme.textMuted)
                Text("Un toque, un paquete.")
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textFaint)
            }
            Spacer(minLength: 8)
            Pill(text: state.license.isActive ? "FF MAX" : "KEY", tint: state.license.isActive ? Theme.ice : Theme.textMuted)
        }
    }

    private func patchPill(_ patch: AimPatch) -> some View {
        let slot = PatchActivationStore.slot(patch)
        let current = activation[slot]
        let ready = current?.isReady == true
        let busy = busyID == patch.id

        return Button {
            download(patch)
        } label: {
            HStack(spacing: 7) {
                Image(systemName: busy ? "arrow.down.circle" : (ready ? "checkmark" : patchIcon(patch)))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(ready ? Theme.base : Theme.ice)

                Text(patch.name)
                    .font(Theme.mono(10, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(ready ? Theme.base : Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer(minLength: 0)

                if busy {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(Theme.base)
                } else if ready {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.base.opacity(0.75))
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .black))
                        .foregroundStyle(Theme.textFaint)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .background(
                Capsule(style: .continuous)
                    .fill(ready ? AnyShapeStyle(Theme.chromeGradient) : AnyShapeStyle(Theme.surface))
                    .overlay(
                        Capsule(style: .continuous)
                            .stroke(ready ? .clear : Theme.stroke, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PressStyle())
        .disabled(busyID != nil || !state.license.isActive)
        .opacity(!state.license.isActive ? 0.5 : 1)
        .accessibilityLabel("Activar parche \(patch.name)")
    }

    private func patchIcon(_ patch: AimPatch) -> String {
        switch patch.id {
        case "head": return "viewfinder"
        case "neck": return "scope"
        case "drag", "cuello-drag": return "arrow.up.right.and.arrow.down.left"
        case "pecho", "pecho3105": return "scope"
        default: return "shippingbox"
        }
    }

    @MainActor
    private func verify(_ patch: AimPatch) {
        guard checkingID == nil, busyID == nil else { return }
        guard activation[PatchActivationStore.slot(patch)]?.evidencePath != nil else { return }

        checkingID = patch.id
        Task {
            let message = await PatchRunner.audit(patch)
            activation = PatchActivationStore.load()
            state.show(Toast(text: message, kind: .info))
            checkingID = nil
        }
    }

    private func download(_ patch: AimPatch) {
        guard busyID == nil else { return }
        state.selectedPatchID = patch.id
        guard state.license.isActive else {
            patchError = "Activa una key para descargar parches."
            return
        }
        busyID = patch.id
        patchError = nil
        Task {
            let result = await PatchRunner.run(patch, licenseKey: state.license.key)
            activation = PatchActivationStore.load()
            environment = RuntimeEnvironment.probe()

            if let url = result.share {
                share = SharePayload(url: url)
            }
            if result.success {
                Haptics.success()
                state.show(Toast(text: result.message, kind: .success))
            } else if result.share == nil {
                patchError = result.message
                Haptics.error()
            } else {
                state.show(Toast(text: result.message, kind: .info))
            }
            busyID = nil
        }
    }
}
