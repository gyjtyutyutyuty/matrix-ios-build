import SwiftUI

struct AgresivosView: View {
    @EnvironmentObject private var state: AppState
    @State private var preset: Preset = .equilibrado
    @State private var copied = false
    @State private var files: [String: URL] = [:]
    @State private var busyID: String?
    @State private var patchError: String?
    @State private var activation: [String: PatchActivationState] = [:]
    @State private var environment: RuntimeEnvironment?
    @State private var share: SharePayload?
    @State private var checkingID: String?
    @State private var restoringID: String?
    @State private var transactions: [String: TryStoreTransactionReceipt] = [:]

    private struct SharePayload: Identifiable {
        let id = UUID()
        let url: URL
    }

    enum Preset: String, CaseIterable, Identifiable {
        case equilibrado = "Equilibrado"
        case agresivo = "Agresivo"
        case pro = "Pro"

        var id: String { rawValue }

        var values: [(String, Int)] {
            switch self {
            case .equilibrado:
                return [("General", 88), ("Punto rojo", 92), ("Mira 2x", 84), ("Mira 4x", 78), ("AWM", 62), ("Giro libre", 70)]
            case .agresivo:
                return [("General", 100), ("Punto rojo", 100), ("Mira 2x", 96), ("Mira 4x", 90), ("AWM", 74), ("Giro libre", 85)]
            case .pro:
                return [("General", 96), ("Punto rojo", 98), ("Mira 2x", 92), ("Mira 4x", 86), ("AWM", 68), ("Giro libre", 79)]
            }
        }

        var caption: String {
            switch self {
            case .equilibrado: return "Control de retroceso y seguimiento estable."
            case .agresivo: return "Cabeza primero. Requiere muñeca entrenada."
            case .pro: return "El punto medio que usan los rangos altos."
            }
        }
    }

    var body: some View {
        ScreenScroll(topPadding: 6) {
            ScreenHeader(
                eyebrow: "Configuración",
                title: "Agresivos",
                subtitle: "Parches de puntería Nexium y sensibilidad lista para pegar."
            )

            patchSection
            if let patchError {
                patchErrorCard(patchError)
            }

            SectionHeader(title: "Sensibilidad")
            presetPicker
            valuesCard
            PrimaryButton(title: copied ? "Copiado" : "Copiar configuración", systemImage: copied ? "checkmark" : "doc.on.doc") {
                UIPasteboard.general.string = payload
                copied = true
                Haptics.success()
                state.show(Toast(text: "Configuración copiada.", kind: .success))
            }
            notes
        }
        .onChange(of: preset) { _, _ in
            copied = false
            Haptics.select()
        }
        .onAppear {
            activation = PatchActivationStore.load()
            transactions = TryStoreTransactionBridge.loadReceipts()
            if environment == nil {
                environment = RuntimeEnvironment.probe()
            }
        }
        .sheet(item: $share) { payload in
            ShareSheet(items: [payload.url])
        }
    }

    // MARK: - Patches

    private var patchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("PARCHES DE PUNTERÍA")
                    .font(Theme.body(11, weight: .heavy))
                    .tracking(1.6)
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 8)
                Pill(text: "\(state.aimPatches.count) NEXIUM", tint: Theme.ice)
            }
            Text("Paquetes Nexium para Free Fire MAX. Nexium verifica el hash y la firma antes de entregarlos al cargador.")
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            if let environment {
                environmentStrip(environment)
            }

            ForEach(state.aimPatches) { patch in
                patchCard(patch)
            }
        }
    }

    private func environmentStrip(_ env: RuntimeEnvironment) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("ENTORNO")
                    .font(Theme.body(9, weight: .heavy))
                    .tracking(1.6)
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 8)
                Pill(
                    text: env.installer.rawValue.uppercased(),
                    tint: (env.sandboxWritable || env.escape.isAvailable) ? Theme.success : Theme.ice
                )
            }
            HStack(spacing: 10) {
                microCell(label: "iOS", value: env.osVersion)
                microCell(label: "Carga", value: env.loaderLabel)
            }
            HStack(spacing: 10) {
                microCell(label: "Ruta", value: env.escapeLabel)
                microCell(
                    label: "Sandbox",
                    value: env.sandboxWritable ? "abierto" : (env.escape.isAvailable ? "hotd0g" : "cerrado")
                )
            }
            Text(env.note)
                .font(Theme.body(10))
                .foregroundStyle(Theme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.28))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    private func microCell(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(Theme.body(7, weight: .heavy))
                .tracking(1)
                .foregroundStyle(Theme.textFaint)
            Text(value)
                .font(Theme.mono(10, weight: .regular))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func patchCard(_ patch: AimPatch) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Theme.blue.opacity(patch.isLoadout ? 0.16 : 0.08))
                    Image(systemName: patchIcon(patch))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(patch.isLoadout ? Theme.ice : Theme.textMuted)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(patch.name)
                        .font(Theme.display(16))
                        .foregroundStyle(Theme.text)
                    Text(patch.subtitle)
                        .font(Theme.body(10))
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer(minLength: 6)
                Pill(text: patch.badge, tint: patch.isLoadout ? Theme.blue : Theme.textMuted)
            }

            Text(patch.detail)
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text("\(patch.sizeText) · \(patch.target)")
                    .font(Theme.mono(9, weight: .regular))
                    .foregroundStyle(Theme.textFaint)
                Spacer(minLength: 6)
                if let activationState = activation[PatchActivationStore.slot(patch)],
                   activationState != .idle {
                    Pill(text: activationState.title, tint: activationTint(activationState))
                }
            }

            if let detail = activation[PatchActivationStore.slot(patch)]?.detail, !detail.isEmpty {
                Text(detail)
                    .font(Theme.mono(9, weight: .regular))
                    .foregroundStyle(Theme.textFaint)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: 8) {
                if let url = files[patch.id] {
                    ShareLink(item: url) {
                        actionLabel(title: "Compartir", systemImage: "square.and.arrow.up", tint: Theme.ice)
                    }
                }
                Button {
                    download(patch)
                } label: {
                    let ready = activation[PatchActivationStore.slot(patch)]?.isReady == true
                    actionLabel(
                        title: busyID == patch.id ? "Verificando" : (ready ? "Reactivar" : "Activar"),
                        systemImage: busyID == patch.id ? "arrow.down.circle" : "bolt.shield.fill",
                        tint: Theme.text
                    )
                }
                .disabled(busyID != nil || !state.license.isActive)
                .opacity(!state.license.isActive ? 0.45 : 1)

                if activation[PatchActivationStore.slot(patch)]?.canAudit == true {
                    Button {
                        verify(patch)
                    } label: {
                        actionLabel(
                            title: checkingID == patch.id ? "Comprobando" : "Comprobar",
                            systemImage: "checkmark.seal",
                            tint: Theme.ice
                        )
                    }
                    .disabled(checkingID != nil || busyID != nil)
                }

                if transactions[patch.packageID] != nil {
                    Button {
                        restore(patch)
                    } label: {
                        actionLabel(
                            title: restoringID == patch.id ? "Solicitando" : "Restaurar",
                            systemImage: "arrow.uturn.backward.circle",
                            tint: Theme.danger
                        )
                    }
                    .disabled(
                        restoringID != nil ||
                        busyID != nil ||
                        !TryStoreTransactionBridge.restoreProtocolAvailable
                    )
                    .opacity(TryStoreTransactionBridge.restoreProtocolAvailable ? 1 : 0.45)
                }
            }
        }
        .nxCard(padding: 14)
    }

    private func activationTint(_ state: PatchActivationState) -> Color {
        switch state {
        case .failed: return Theme.danger
        case .installed, .delivered, .active: return Theme.success
        case .verified: return Theme.ice
        case .idle: return Theme.textMuted
        }
    }

    private func actionLabel(title: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
                .font(Theme.body(10, weight: .heavy))
                .tracking(0.4)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(
            Capsule(style: .continuous)
                .fill(Theme.surface)
                .overlay(Capsule(style: .continuous).stroke(Theme.stroke, lineWidth: 1))
        )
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

    private func patchErrorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.danger)
            Text(message)
                .font(Theme.body(11))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.danger.opacity(0.1))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.danger.opacity(0.3), lineWidth: 1)
                )
        )
    }

    @MainActor
    /// The loader owns the apply step. This asks it, literally: scan the
    /// loader container for a record that names this package UUID.
    private func verify(_ patch: AimPatch) {
        guard checkingID == nil, busyID == nil else { return }
        guard
            let current = activation[PatchActivationStore.slot(patch)],
            let path = current.evidencePath
        else {
            return
        }

        checkingID = patch.id
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                ActivationAudit.audit(packageID: patch.packageID, deliveredPath: path)
            }.value

            if case .applied(let evidence) = result.verdict {
                activation[PatchActivationStore.slot(patch)] = .active(evidence)
                PatchActivationStore.save(activation)
                Haptics.success()
                state.show(Toast(text: "\(patch.name) activo: el cargador registró el paquete.", kind: .success))
            } else {
                Haptics.tap()
                state.show(Toast(text: result.summary, kind: .info))
            }
            checkingID = nil
        }
    }

    private func download(_ patch: AimPatch) {
        guard busyID == nil else { return }
        guard state.license.isActive else {
            patchError = "Activa una key para descargar parches."
            return
        }
        busyID = patch.id
        patchError = nil
        Task {
            do {
                let url = try await PatchService.shared.package(for: patch, licenseKey: state.license.key)
                files[patch.id] = url

                let env = environment ?? RuntimeEnvironment.probe()
                environment = env
                let outcome = await PatchActivationStore.activate(patch, packageURL: url, environment: env)
                activation[PatchActivationStore.slot(patch)] = PatchActivationStore.state(for: outcome)
                PatchActivationStore.save(activation)

                switch outcome {
                case .share(let shared, let note):
                    share = SharePayload(url: shared)
                    let hint = note.map { " \($0)" } ?? ""
                    state.show(Toast(text: "\(patch.name) verificado.\(hint) Elige el cargador compatible para importarlo.", kind: .info))
                case .installed:
                    Haptics.success()
                    state.show(Toast(text: "\(patch.name) instalado en el contenedor del cargador.", kind: .success))
                case .delivered:
                    Haptics.success()
                    state.show(Toast(text: "\(patch.name) entregado al cargador.", kind: .success))
                case .failed(let message):
                    patchError = message
                    Haptics.error()
                }
            } catch {
                patchError = (error as? LocalizedError)?.errorDescription ?? "No se pudo descargar el parche."
                Haptics.error()
            }
            busyID = nil
        }
    }

    @MainActor
    private func restore(_ patch: AimPatch) {
        guard restoringID == nil else { return }
        restoringID = patch.id
        defer { restoringID = nil }

        do {
            let receipt = try TryStoreTransactionBridge.requestRestore(
                packageID: patch.packageID,
                packageHash: patch.sha256
            )
            transactions[patch.packageID] = receipt
            Haptics.tap()
            state.show(
                Toast(
                    text: "Solicitud de restauración enviada al cargador. Espera su confirmación.",
                    kind: .info
                )
            )
        } catch {
            patchError = (error as? LocalizedError)?.errorDescription
                ?? "El cargador no aceptó la restauración."
            Haptics.error()
        }
    }

    // MARK: - Sensitivity

    private var presetPicker: some View {
        HStack(spacing: 8) {
            ForEach(Preset.allCases) { item in
                Button {
                    preset = item
                } label: {
                    Text(item.rawValue.uppercased())
                        .font(Theme.body(10, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(preset == item ? Color.black : Theme.textMuted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(
                            Capsule(style: .continuous)
                                .fill(preset == item ? AnyShapeStyle(Theme.iceGradient) : AnyShapeStyle(Theme.surface))
                                .overlay(
                                    Capsule(style: .continuous)
                                        .stroke(preset == item ? .clear : Theme.stroke, lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    private var valuesCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(preset.rawValue.uppercased())
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(1.6)
                    .foregroundStyle(Theme.ice)
                Spacer()
                Pill(text: "DPI 400", tint: Theme.blue)
            }
            Text(preset.caption)
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)

            ForEach(preset.values.indices, id: \.self) { index in
                let item = preset.values[index]
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(item.0)
                            .font(Theme.body(11, weight: .medium))
                            .foregroundStyle(Theme.textMuted)
                        Spacer()
                        Text("\(item.1)")
                            .font(Theme.mono(11))
                            .foregroundStyle(Theme.text)
                    }
                    MeterBar(fraction: Double(item.1) / 100, tint: Theme.blue)
                }
            }
        }
        .nxCard()
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "Antes de aplicar")
            bullet("Cada paquete se valida contra el SHA-256 del feed y su firma antes de salir.")
            bullet("Con sandbox extendido el archivo entra al contenedor del cargador; si no, se abre el Share Sheet.")
            bullet("Sube la sensibilidad de 5 en 5 hasta encontrar tu techo.")
            bullet("Prueba 10 minutos en entrenamiento, no en ranked.")
        }
        .nxCard(padding: 16)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(Theme.blue)
                .frame(width: 4, height: 4)
                .padding(.top, 6)
            Text(text)
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var payload: String {
        var lines = ["NEXIUM · Sensibilidad \(preset.rawValue)"]
        for item in preset.values {
            lines.append("\(item.0): \(item.1)")
        }
        lines.append("DPI: 400 · Build \(BuildInfo.version)")
        return lines.joined(separator: "\n")
    }
}
