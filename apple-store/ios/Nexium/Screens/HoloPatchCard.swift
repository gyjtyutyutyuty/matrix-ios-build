import SwiftUI
import UIKit

/// The HOLO skin card from Inicio: real gun photo, manual activation and the
/// Atajos hand-off. It shares `PatchRunner` with the AIM pills, so the same
/// package never takes two different paths.
struct HoloPatchCard: View {
    @EnvironmentObject private var state: AppState

    @State private var busy = false
    @State private var error: String?
    @State private var share: URL?
    @State private var activation: [String: PatchActivationState] = [:]
    @State private var showingShortcutHelp = false
    @State private var showingRestore = false

    private var patch: AimPatch? {
        state.aimPatches.first { $0.group == "holo" || $0.id == "holo-blue" }
    }

    private var applied: Bool {
        guard let patch else { return false }
        return activation[PatchActivationStore.slot(patch)]?.isReady == true
    }

    /// A backup on disk is enough to offer restore: the saved slot can be lost
    /// to a reinstall while the original bytes are still waiting to come back.
    private var canRestore: Bool {
        guard let patch else { return false }
        return applied || PatchInstaller.hasBackup(packageID: patch.packageID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                image
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Text("HOLO BLUE")
                            .font(Theme.display(17))
                            .foregroundStyle(Theme.text)
                        statusBadge
                    }
                    Text("NORMAL · VELOCIDAD 1.0× · INTENSIDAD 1.0×")
                        .font(Theme.mono(9, weight: .regular))
                        .foregroundStyle(Theme.textFaint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 8) {
                action("ACTIVAR", symbol: "play.fill", primary: true) {
                    activate()
                }
                .disabled(busy || !state.license.isActive)

                action("ATAJOS", symbol: "sparkles", primary: false) {
                    Haptics.tap()
                    showingShortcutHelp = true
                }
            }

            if canRestore {
                Button {
                    Haptics.tap()
                    showingRestore = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 9, weight: .bold))
                        Text("RESTAURAR ORIGINAL")
                            .font(Theme.body(9, weight: .heavy))
                            .tracking(0.8)
                    }
                    .foregroundStyle(Theme.textMuted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        Capsule(style: .continuous)
                            .fill(Theme.surface.opacity(0.6))
                            .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
                    )
                }
                .buttonStyle(PressStyle())
                .disabled(busy)
            }

            if let error {
                Text(error)
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.danger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .hudPanel(padding: 12)
        .onAppear { activation = PatchActivationStore.load() }
        .onReceive(NotificationCenter.default.publisher(for: PatchActivationStore.changed)) { _ in
            activation = PatchActivationStore.load()
        }
        .sheet(item: Binding(
            get: { share.map { ShareBox(url: $0) } },
            set: { share = $0?.url }
        )) { box in
            ShareSheet(items: [box.url])
        }
        .confirmationDialog(
            "Restaurar el shader original",
            isPresented: $showingRestore,
            titleVisibility: .visible
        ) {
            Button("Restaurar original", role: .destructive) {
                restore()
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Vuelve a dejar el archivo del juego como estaba antes de aplicar HOLO BLUE.")
        }
        .confirmationDialog(
            "Activar desde Atajos",
            isPresented: $showingShortcutHelp,
            titleVisibility: .visible
        ) {
            Button("Abrir Atajos") {
                openShortcuts()
            }
            Button("Copiar enlace nexium://") {
                UIPasteboard.general.string = "nexium://patch/holo-blue"
                Haptics.success()
                state.show(Toast(text: "Enlace nexium://patch/holo-blue copiado.", kind: .info))
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("En Atajos busca MATRIX IOS y elige «Activar parche NEXIUM»: el parche se aplica al abrir la app. También puedes usar «Abrir URL» con nexium://patch/holo-blue.")
        }
    }

    // MARK: - Pieces

    private var image: some View {
        Image("HoloBlue")
            .resizable()
            .scaledToFit()
            .frame(width: 96, height: 62)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.black.opacity(0.45))
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }

    private var statusBadge: some View {
        let ready = patch.map { activation[PatchActivationStore.slot($0)]?.isReady == true } ?? false
        return Text(ready ? "ACTIVO" : "LISTO")
            .font(Theme.body(7, weight: .heavy))
            .tracking(1)
            .foregroundStyle(ready ? Theme.base : Theme.textMuted)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(ready ? AnyShapeStyle(Theme.chromeGradient) : AnyShapeStyle(Theme.surface))
            )
            .overlay(Capsule().stroke(ready ? .clear : Theme.stroke, lineWidth: 1))
    }

    private func action(_ title: String, symbol: String, primary: Bool, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: 6) {
                if busy {
                    ProgressView().controlSize(.mini).tint(primary ? Theme.base : Theme.ice)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .bold))
                }
                Text(busy ? "..." : title)
                    .font(Theme.body(9, weight: .heavy))
                    .tracking(0.8)
            }
            .foregroundStyle(primary ? Theme.base : Theme.text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(
                Capsule(style: .continuous)
                    .fill(primary ? AnyShapeStyle(Theme.chromeGradient) : AnyShapeStyle(Theme.surface))
                    .overlay(Capsule(style: .continuous).stroke(primary ? .clear : Theme.stroke, lineWidth: 1))
            )
        }
        .buttonStyle(PressStyle())
    }

    private struct ShareBox: Identifiable {
        let url: URL
        var id: String { url.absoluteString }
    }

    // MARK: - Actions

    private func activate() {
        guard let patch, !busy else { return }
        guard state.license.isActive else {
            error = "Activa una key para descargar parches."
            return
        }
        busy = true
        error = nil
        Task {
            let result = await PatchRunner.run(patch, licenseKey: state.license.key)
            activation = PatchActivationStore.load()
            share = result.share
            if result.success {
                Haptics.success()
                state.show(Toast(text: result.message, kind: .success))
            } else if result.share == nil {
                error = result.message
                Haptics.error()
            } else {
                state.show(Toast(text: result.message, kind: .info))
            }
            busy = false
        }
    }

    private func restore() {
        guard let patch, !busy else { return }
        busy = true
        error = nil
        Task {
            let result = await PatchRunner.restore(patch)
            activation = PatchActivationStore.load()
            if result.success {
                Haptics.success()
                state.show(Toast(text: result.message, kind: .success))
            } else {
                error = result.message
                Haptics.error()
            }
            busy = false
        }
    }

    private func openShortcuts() {
        guard let url = URL(string: "shortcuts://") else { return }
        UIApplication.shared.open(url) { opened in
            if !opened {
                state.show(Toast(text: "Abre Atajos y busca MATRIX IOS.", kind: .info))
            }
        }
    }
}
