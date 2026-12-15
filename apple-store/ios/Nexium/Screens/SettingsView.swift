import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @EnvironmentObject private var prefs: Prefs

    @State private var uidDraft = ""
    @State private var regionDraft = ""
    @State private var confirmingRelease = false
    @State private var storage = "—"
    @State private var environment: RuntimeEnvironment?
    @State private var vectors: [VectorReport] = []
    @State private var escapeProbe: String?
    @State private var probingEscape = false
    @State private var showingLogs = false

    var body: some View {
        ScreenScroll(topPadding: 14) {
            ScreenHeader(
                eyebrow: "Sistema",
                title: "Ajustes",
                subtitle: "Licencia, cuenta y estado de seguridad."
            )
            HUDStrip(left: "Núcleo seguro", right: "SINC \(clock) · EDGE")
            licenseCard
            licenseActions
            diagnostics
            logsCard
            environmentCard
            compatibilityCard
            accountCard
            preferences
            dataCard
            securityCard
            footer
        }
        .onAppear {
            uidDraft = prefs.uid
            regionDraft = prefs.region
            storage = prefs.storageFootprint()
            if environment == nil {
                let probe = RuntimeEnvironment.probe()
                environment = probe
                vectors = KernelVectorCatalog.reports(for: probe)
            }
        }
        .confirmationDialog(
            "¿Liberar la key de este dispositivo?",
            isPresented: $confirmingRelease,
            titleVisibility: .visible
        ) {
            Button("Liberar key", role: .destructive) {
                Task { await state.release() }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("La key queda libre para activarse en otro equipo.")
        }
        .sheet(isPresented: $showingLogs) {
            LogsView()
                .presentationDetents([.large])
                .presentationBackground(Theme.base.opacity(0.98))
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - License

    private var licenseCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("LICENCIA")
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(2)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Pill(
                    text: state.license.state.title,
                    tint: state.license.isActive ? Theme.success : Theme.danger
                )
            }

            Button {
                state.copyKey()
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("KEY")
                            .font(Theme.body(8, weight: .heavy))
                            .tracking(1.4)
                            .foregroundStyle(Theme.textFaint)
                        Text(state.license.key.isEmpty ? "—" : state.license.key)
                            .font(Theme.mono(14))
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Spacer()
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.ice)
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.32))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Theme.stroke, lineWidth: 1)
                        )
                )
            }
            .buttonStyle(PressStyle())

            VStack(spacing: 9) {
                KeyRow(label: "Plan", value: state.license.plan.isEmpty ? "EXTERNAL" : state.license.plan)
                KeyRow(label: "Días restantes", value: "\(state.license.daysLeft)", valueColor: Theme.ice)
                KeyRow(label: "Vence", value: state.license.expiryText)
                KeyRow(label: "Dispositivo", value: DeviceIdentity.short, mono: true)
                KeyRow(
                    label: "Verificada",
                    value: state.license.verifiedAt.map { relative($0) } ?? "—"
                )
            }
        }
        .hudPanel(sweep: true)
    }

    private var licenseActions: some View {
        VStack(spacing: 10) {
            GhostButton(title: "Renovar 30 días", systemImage: "arrow.clockwise") {
                Task { await state.renew() }
            }
            HStack(spacing: 10) {
                GhostButton(title: "Cambiar key", systemImage: "key.fill") {
                    state.signOutLocal()
                }
                GhostButton(title: "Liberar", systemImage: "xmark.circle", tint: Theme.danger) {
                    confirmingRelease = true
                }
            }
        }
    }

    // MARK: - Diagnostics

    private var diagnostics: some View {
        VStack(alignment: .leading, spacing: 10) {
            HUDHead(title: "Diagnóstico", meta: "4 canales")
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                diagCell(
                    label: "Licencia",
                    value: state.license.state.title,
                    live: state.license.isActive
                )
                diagCell(
                    label: "Servidor",
                    value: state.license.isActive ? "En línea" : "Local",
                    live: state.license.isActive
                )
                diagCell(
                    label: "Firma",
                    value: state.threat?.integrity.sealed == true ? "Ed25519" : "Sin sello",
                    live: state.threat?.integrity.valid == true
                )
                diagCell(
                    label: "Almacén",
                    value: storage,
                    live: storage != "—"
                )
            }
        }
    }

    // MARK: - Logs

    private var logsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HUDHead(title: "Registro", meta: "\(Diagnostics.entries.count) eventos")

            let recent = Array(Diagnostics.entries.prefix(3))
            if recent.isEmpty {
                Text("Sin errores de feed ni de sandbox.")
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.textFaint)
            } else {
                VStack(spacing: 8) {
                    ForEach(recent) { entry in
                        HStack(alignment: .top, spacing: 8) {
                            Circle()
                                .fill(entry.kind == .feed || entry.kind == .sandbox ? Theme.danger : Theme.ice)
                                .frame(width: 4, height: 4)
                                .padding(.top, 5)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.kind.title.uppercased())
                                    .font(Theme.body(8, weight: .heavy))
                                    .tracking(1)
                                    .foregroundStyle(Theme.textFaint)
                                Text(entry.message)
                                    .font(Theme.mono(9, weight: .regular))
                                    .foregroundStyle(Theme.textMuted)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
            }

            HStack(spacing: 10) {
                GhostButton(title: "Abrir registro", systemImage: "doc.text.magnifyingglass") {
                    Haptics.tap()
                    showingLogs = true
                }
                GhostButton(title: "Copiar", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = Diagnostics.text
                    Haptics.success()
                }
                .disabled(Diagnostics.entries.isEmpty)
            }
        }
        .hudPanel()
    }

    // MARK: - Runtime environment

    private var environmentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HUDHead(title: "Entorno", meta: environment?.installer.rawValue ?? "—")

            if let environment {
                VStack(spacing: 8) {
                    KeyRow(label: "Sistema", value: environment.osVersion, mono: true)
                    KeyRow(
                        label: "Sandbox",
                        value: environment.sandboxLabel,
                        valueColor: environment.sandboxWritable ? Theme.success : Theme.textMuted
                    )
                    KeyRow(label: "Carga", value: environment.loaderLabel, mono: true)
                    KeyRow(
                        label: "Escape",
                        value: environment.escapeLabel,
                        mono: true,
                        valueColor: environment.escape.isAvailable ? Theme.ice : Theme.textMuted
                    )
                }

                escapeProbeRow(environment)

                DividerLine()

                VStack(spacing: 9) {
                    ForEach(vectors) { report in
                        HStack(spacing: 9) {
                            Circle()
                                .fill(report.isReady ? Theme.success : Theme.textFaint)
                                .frame(width: 4, height: 4)
                                .shadow(color: (report.isReady ? Theme.success : .clear).opacity(0.7), radius: 3)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(report.title)
                                    .font(Theme.body(11, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text(report.label)
                                    .font(Theme.mono(9, weight: .regular))
                                    .foregroundStyle(Theme.textFaint)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                            }
                            Spacer(minLength: 6)
                            Text(report.isReady ? "LISTO" : "NO")
                                .font(Theme.body(8, weight: .heavy))
                                .tracking(1)
                                .foregroundStyle(report.isReady ? Theme.success : Theme.textFaint)
                        }
                    }
                }

                Text(environment.note)
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .hudPanel()
    }

    private func escapeProbeRow(_ environment: RuntimeEnvironment) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GhostButton(
                title: probingEscape ? "Probando ruta…" : "Probar escape",
                systemImage: "bolt.horizontal.circle"
            ) {
                runEscapeProbe()
            }
            .disabled(probingEscape)

            if let escapeProbe {
                Text(escapeProbe)
                    .font(Theme.mono(9, weight: .regular))
                    .foregroundStyle(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            } else if environment.escape.isAvailable {
                Text("La prueba pide un token de escritura sobre el contenedor y lo reporta; la cadena la elige la versión de iOS.")
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func runEscapeProbe() {
        guard !probingEscape else { return }
        probingEscape = true
        escapeProbe = nil
        Task.detached(priority: .userInitiated) {
            var lines: [String] = []

            let active = SandboxAccess.activate()
            let report = SandboxAccess.probe()
            lines.append("\(report.backend.title) · \(report.detail)")
            lines.append("activación · \(active ? "confirmada" : "rechazada")")
            Diagnostics.log(.sandbox, "Prueba \(report.backend.title): \(report.detail)")

            let destination = PatchInstaller.probeDestination(bundleID: "com.dts.freefiremax")
            lines.append("destino FF MAX · \(destination.detail)")
            Diagnostics.log(.sandbox, "Prueba destino FF MAX: \(destination.detail)")

            await MainActor.run {
                escapeProbe = lines.joined(separator: "\n")
                probingEscape = false
            }
        }
    }

    private func diagCell(label: String, value: String, live: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Circle()
                    .fill(live ? Theme.ice : Theme.textFaint)
                    .frame(width: 3.5, height: 3.5)
                    .shadow(color: Theme.ice.opacity(live ? 0.7 : 0), radius: 3)
                Text(label.uppercased())
                    .font(Theme.body(7, weight: .heavy))
                    .tracking(1)
                    .foregroundStyle(Theme.textFaint)
            }
            Text(value)
                .font(Theme.mono(10, weight: .regular))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    private var clock: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date())
    }

    // MARK: - Account

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Cuenta vinculada")

            HStack(spacing: 10) {
                field(title: "UID", text: $uidDraft, keyboard: .numberPad)
                field(title: "Región", text: $regionDraft, keyboard: .asciiCapable)
                    .frame(width: 90)
            }

            HStack(spacing: 10) {
                GhostButton(title: "Guardar", systemImage: "checkmark") {
                    let uid = uidDraft.filter { $0.isNumber }
                    let region = regionDraft.uppercased().filter { $0.isLetter }
                    guard uid.count >= 6, region.count == 2 else {
                        state.show(Toast(text: "UID o región inválidos.", kind: .error))
                        Haptics.error()
                        return
                    }
                    state.savePlayerIdentity(uid: uid, region: region)
                    state.show(Toast(text: "Cuenta actualizada.", kind: .success))
                }
                GhostButton(title: "Recargar", systemImage: "arrow.triangle.2.circlepath") {
                    Task { await state.refreshPlayer(force: true) }
                }
            }

            if let nickname = state.player?.profile?.basic?.nickname {
                KeyRow(label: "Nick", value: nickname, valueColor: Theme.ice)
            }
        }
        .nxCard()
    }

    private func field(title: String, text: Binding<String>, keyboard: UIKeyboardType) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(Theme.body(8, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(Theme.textFaint)
            TextField(title, text: text)
                .font(Theme.mono(13))
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .textInputAutocapitalization(keyboard == .asciiCapable ? .characters : .never)
                .foregroundStyle(Theme.text)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.black.opacity(0.3))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    // MARK: - Preferences

    private var preferences: some View {
        VStack(spacing: 4) {
            toggleRow(
                title: "Reducir movimiento",
                detail: "Menos animación en el fondo",
                isOn: Binding(
                    get: { prefs.reduceMotion },
                    set: { prefs.reduceMotion = $0; Haptics.tap() }
                )
            )
            DividerLine().padding(.vertical, 2)
            toggleRow(
                title: "Respuesta háptica",
                detail: "Vibración en acciones",
                isOn: Binding(
                    get: { prefs.hapticsEnabled },
                    set: { prefs.hapticsEnabled = $0 }
                )
            )
            DividerLine().padding(.vertical, 2)
            toggleRow(
                title: "Contraste alto",
                detail: "Bordes y texto más marcados",
                isOn: Binding(
                    get: { prefs.highContrast },
                    set: { prefs.highContrast = $0; Haptics.tap() }
                )
            )
        }
        .nxCard(padding: 14)
    }

    private func toggleRow(title: String, detail: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(Theme.body(13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textMuted)
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(Theme.blue)
        }
        .padding(.vertical, 8)
    }

    // MARK: - Data

    private var dataCard: some View {
        VStack(spacing: 4) {
            rowAction(title: "Caché de imágenes", value: storage, action: "Limpiar") {
                prefs.clearContentCache()
                storage = prefs.storageFootprint()
                state.show(Toast(text: "Caché eliminada.", kind: .info))
            }
            DividerLine().padding(.vertical, 2)
            rowAction(title: "Servidor", value: APIClient.shared.host, action: nil, tint: Theme.ice, mono: true)
            DividerLine().padding(.vertical, 2)
            rowAction(title: "Conexión", value: state.license.isActive ? "Verificada" : "Local", action: nil)
        }
        .nxCard(padding: 14)
    }

    private func rowAction(
        title: String,
        value: String,
        action: String?,
        tint: Color = Theme.textMuted,
        mono: Bool = false,
        handler: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(Theme.body(12, weight: .medium))
                .foregroundStyle(Theme.text)
            Spacer()
            Text(value)
                .font(mono ? Theme.mono(10, weight: .regular) : Theme.body(11))
                .foregroundStyle(tint)
                .lineLimit(1)
                .truncationMode(.middle)
            if let action, let handler {
                Button(action) {
                    Haptics.tap()
                    handler()
                }
                .font(Theme.body(11, weight: .bold))
                .foregroundStyle(Theme.blue)
            }
        }
        .padding(.vertical, 8)
    }

    // MARK: - Security

    private var securityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("SEGURIDAD")
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(2)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                if let threat = state.threat {
                    Pill(text: threat.summary, tint: tint(for: threat.verdict))
                }
            }

            VStack(spacing: 8) {
                KeyRow(
                    label: "Integridad del binario",
                    value: state.threat?.integrity.sealed == true ? "Firmada" : "Sin sellar",
                    valueColor: state.threat?.integrity.valid == true ? Theme.success : Theme.textMuted
                )
                KeyRow(
                    label: "Firma de licencia",
                    value: "Ed25519",
                    mono: true
                )
                KeyRow(
                    label: "Pinning TLS",
                    value: pinningLabel,
                    valueColor: pinningColor
                )
                KeyRow(
                    label: "Señales",
                    value: "\(state.threat?.signals.count ?? 0)",
                    valueColor: (state.threat?.signals.isEmpty == false) ? Theme.danger : Theme.success
                )
                KeyRow(label: "Build", value: BuildInfo.version, mono: true)
            }

            if let signals = state.threat?.signals, !signals.isEmpty {
                DividerLine()
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(signals.prefix(6))) { signal in
                        Text("· \(signal.code)")
                            .font(Theme.mono(10, weight: .regular))
                            .foregroundStyle(Theme.textFaint)
                    }
                }
            }
        }
        .hudPanel()
    }

    private var pinningLabel: String {
        state.threat?.pinning ?? "sin datos"
    }

    private var pinningColor: Color {
        switch state.threat?.pinning {
        case "pinned": return Theme.success
        case "unpinned", "host-not-pinned": return Theme.textMuted
        default: return Theme.danger
        }
    }

    private func tint(for verdict: ThreatReport.Verdict) -> Color {
        switch verdict {
        case .clean: return Theme.success
        case .suspicious: return Theme.blue
        case .hostile: return Theme.danger
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Text("MATRIX · Build \(BuildInfo.version)")
                .font(Theme.mono(9, weight: .regular))
                .foregroundStyle(Theme.textFaint)
            Text("Key ligada al dispositivo. No compartas tu key.")
                .font(Theme.body(9))
                .foregroundStyle(Theme.textFaint)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 6)
    }

    // MARK: - Compatibility

    private struct CompatibilityEntry: Identifiable {
        let id: String
        let label: String
        let range: String
        let backend: String
        let active: Bool
    }

    private var compatibilityEntries: [CompatibilityEntry] {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let major = version.majorVersion
        let minor = version.minorVersion
        let patch = version.patchVersion
        let build = ExploitSupportPolicy.osBuild

        // One row per major, and for the major the device runs, every version
        // the 3105 table verified with its build IDs. 26.6.2 and everything
        // below is listed by number instead of hidden behind a range.
        var entries: [CompatibilityEntry] = []
        for supported in ExploitSupportPolicy.supportedMajorVersions {
            let versions = ExploitSupportPolicy.versions(forMajor: supported)
            guard !versions.isEmpty else { continue }
            let last = versions[versions.count - 1]
            entries.append(
                .init(
                    id: "major-\(supported)",
                    label: "iOS \(supported)",
                    range: "\(versions.count) versiones verificadas",
                    backend: ExploitSupportPolicy.backendName(
                        major: last.major,
                        minor: last.minor,
                        patch: last.patch
                    ),
                    active: supported == major
                )
            )
            guard supported == major else { continue }
            for entry in versions.reversed() {
                entries.append(
                    .init(
                        id: "\(entry.major).\(entry.minor).\(entry.patch)",
                        label: entry.version,
                        range: entry.builds.joined(separator: " · "),
                        backend: ExploitSupportPolicy.backendName(
                            major: entry.major,
                            minor: entry.minor,
                            patch: entry.patch
                        ),
                        active: entry.minor == minor
                            && entry.patch == patch
                            && entry.builds.contains(build)
                    )
                )
            }
        }
        return entries
    }

    private var compatibilityCard: some View {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let major = version.majorVersion
        let minor = version.minorVersion
        let patch = version.patchVersion
        let build = ExploitSupportPolicy.osBuild
        let supported = ExploitSupportPolicy.isSupported(major: major, minor: minor, patch: patch)
        let backend = ExploitSupportPolicy.backendName(major: major, minor: minor, patch: patch)
        let entries = compatibilityEntries

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: supported ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(supported ? Theme.success : Theme.danger)
                Text("COMPATIBILIDAD")
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(2)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Pill(
                    text: supported ? "COMPATIBLE" : "NO COMPATIBLE",
                    tint: supported ? Theme.success : Theme.danger
                )
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("iOS \(major).\(minor).\(patch) · \(build)")
                    .font(Theme.mono(12, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(supported ? "Ruta de escritura: \(backend)" : "Sin ruta de escritura para este build")
                    .font(Theme.body(10))
                    .foregroundStyle(supported ? Theme.textMuted : Theme.danger)
            }

            VStack(spacing: 0) {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(entry.active ? Theme.success : Theme.stroke)
                            .frame(width: 6, height: 6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.label)
                                .font(Theme.body(11, weight: .heavy))
                                .foregroundStyle(entry.active ? Theme.text : Theme.textMuted)
                            Text("\(entry.range) · \(entry.backend)")
                                .font(Theme.mono(9, weight: .regular))
                                .foregroundStyle(Theme.textFaint)
                        }
                        Spacer(minLength: 6)
                        if entry.active {
                            Pill(text: "ACTUAL", tint: Theme.success)
                        }
                    }
                    .padding(.vertical, 8)

                    if index < entries.count - 1 {
                        Rectangle()
                            .fill(Theme.stroke)
                            .frame(height: 0.6)
                    }
                }
            }

            Text("Rangos verificados por el escape incluido. Fuera de la tabla el paquete se entrega al cargador, sin escritura directa.")
                .font(Theme.body(10))
                .foregroundStyle(Theme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .nxCard(padding: 14)
    }

    private func relative(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
