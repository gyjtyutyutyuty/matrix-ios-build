import SwiftUI
import UIKit

struct ActivationView: View {
    @EnvironmentObject private var state: AppState
    @FocusState private var focused: Bool

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                header
                poster
                if state.threat?.isBlocking == true {
                    blockedCard
                } else {
                    keyCard
                    plans
                    support
                }
                footer
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 26)
            .padding(.bottom, 48)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: focused) { _, value in
            if value { Haptics.tap() }
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(spacing: 12) {
            EntryEmblem()
                .frame(width: 92, height: 92)
                .padding(.bottom, 2)
            VStack(spacing: 5) {
                Text("NEXIUM")
                    .font(Theme.display(34))
                    .tracking(8)
                    .foregroundStyle(Theme.chromeGradient)
                    .shadow(color: .white.opacity(0.18), radius: 14)
                Text("EXTERNAL · DROP 04")
                    .font(Theme.body(10, weight: .semibold))
                    .tracking(4)
                    .foregroundStyle(Theme.textMuted)
            }
            Text("Panel externo para Free Fire.\nActiva tu key y entra.")
                .font(Theme.body(13))
                .multilineTextAlignment(.center)
                .foregroundStyle(Theme.textMuted)
                .padding(.top, 2)
        }
        .padding(.top, 8)
    }

    private var poster: some View {
        Image("BunnyPoster")
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 210)
            .overlay(
                LinearGradient(
                    colors: [.clear, Theme.base.opacity(0.9)],
                    startPoint: .center,
                    endPoint: .bottom
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
    }

    private var keyCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("ACTIVACIÓN")
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(2)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Pill(text: "Ed25519", tint: Theme.blue)
            }

            HStack(spacing: 10) {
                TextField("NEXM-XXXXXX-XXXXXX-XXXXXX", text: $state.keyInput)
                    .font(Theme.mono(15))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($focused)
                    .foregroundStyle(Theme.text)
                    .onChange(of: state.keyInput) { _, value in
                        let clean = value.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }
                        if clean.count > 25 { state.keyInput = String(clean.prefix(25)) }
                        else if clean != value { state.keyInput = clean }
                        state.keyError = nil
                    }

                Button {
                    if let pasted = UIPasteboard.general.string {
                        state.keyInput = pasted.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        Haptics.tap()
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.ice)
                        .padding(10)
                        .background(Circle().fill(Theme.surfaceStrong))
                }
                .buttonStyle(PressStyle())
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.black.opacity(0.35))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(state.keyError == nil ? Theme.stroke : Theme.danger.opacity(0.7), lineWidth: 1)
                    )
            )

            if let error = state.keyError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                    Text(error)
                        .font(Theme.body(12))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.danger)
                .transition(.opacity)
            }

            PrimaryButton(
                title: state.activating ? "Activando…" : "Activar key",
                systemImage: state.activating ? nil : "lock.open.fill",
                busy: state.activating,
                enabled: state.keyInput.count >= 25
            ) {
                Task { await state.activate() }
            }
        }
        .nxCard()
    }

    private var plans: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Planes")
            HStack(spacing: 10) {
                ForEach(ContentData.plans) { plan in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(plan.name.uppercased())
                            .font(Theme.body(9, weight: .heavy))
                            .tracking(1.2)
                            .foregroundStyle(plan.highlight ? Theme.ice : Theme.textMuted)
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text("$")
                                .font(Theme.body(10, weight: .semibold))
                                .foregroundStyle(Theme.textMuted)
                            Text(plan.price)
                                .font(Theme.display(20))
                                .foregroundStyle(Theme.text)
                        }
                        Text(plan.detail)
                            .font(Theme.body(9))
                            .foregroundStyle(Theme.textFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(plan.highlight ? Theme.blue.opacity(0.16) : Theme.surface)
                            .overlay(
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(plan.highlight ? Theme.blue.opacity(0.5) : Theme.stroke, lineWidth: 1)
                            )
                    )
                }
            }
        }
    }

    private var support: some View {
        HStack(spacing: 10) {
            GhostButton(title: "Soporte", systemImage: "paperplane.fill") {
                state.show(Toast(text: "Soporte: @nexiumexternal en Telegram.", kind: .info))
            }
            GhostButton(title: "Cómo funciona", systemImage: "questionmark.circle") {
                state.show(Toast(text: "Compra la key, actívala y abre el panel.", kind: .info))
            }
        }
    }

    private var blockedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "shield.slash.fill")
                    .foregroundStyle(Theme.danger)
                Text("ENTORNO NO VERIFICADO")
                    .font(Theme.body(11, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Theme.danger)
            }
            Text("Esta instalación no pasó la verificación de integridad. No se puede activar desde este dispositivo.")
                .font(Theme.body(13))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            if let threat = state.threat, !threat.signals.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(threat.signals.prefix(4))) { signal in
                        Text("· \(signal.code) — \(signal.detail)")
                            .font(Theme.mono(10, weight: .regular))
                            .foregroundStyle(Theme.textFaint)
                    }
                }
            }
            Text("Reinstala desde la fuente oficial.")
                .font(Theme.body(11, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
        }
        .nxCard()
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .stroke(Theme.danger.opacity(0.4), lineWidth: 1)
        )
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Text("Build \(BuildInfo.version) · iOS")
                .font(Theme.mono(9, weight: .regular))
                .foregroundStyle(Theme.textFaint)
            Text("Token firmado · dispositivo ligado · integridad verificada")
                .font(Theme.body(9))
                .foregroundStyle(Theme.textFaint)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }
}
