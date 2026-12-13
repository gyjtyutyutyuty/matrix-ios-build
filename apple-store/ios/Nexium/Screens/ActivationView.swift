import SwiftUI
import UIKit

struct ActivationView: View {
    @EnvironmentObject private var state: AppState
    @FocusState private var focused: Bool
    @State private var termsAccepted = Terms.Store.isAccepted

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
                Text("MATRIX")
                    .font(Theme.display(34))
                    .tracking(8)
                    .foregroundStyle(Theme.chromeGradient)
                    .shadow(color: .white.opacity(0.18), radius: 14)
                Text("IOS · DROP 04")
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

            termsCard

            HStack(spacing: 10) {
                TextField("NEXM-XXXX-XXXX-XXXX", text: $state.keyInput)
                    .font(Theme.mono(15))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .focused($focused)
                    .foregroundStyle(Theme.text)
                    .disabled(!termsAccepted)
                    .opacity(termsAccepted ? 1 : 0.45)
                    .onChange(of: state.keyInput) { _, value in
                        let clean = value.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }
                        if clean.count > 24 { state.keyInput = String(clean.prefix(24)) }
                        else if clean != value { state.keyInput = clean }
                        state.keyError = nil
                    }

                Button {
                    guard termsAccepted else { return }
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
                .disabled(!termsAccepted)
                .opacity(termsAccepted ? 1 : 0.4)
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

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("UDID DEL IPHONE")
                        .font(Theme.body(9, weight: .heavy))
                        .tracking(1.6)
                        .foregroundStyle(Theme.textMuted)
                    Text("AUTO")
                        .font(Theme.body(7, weight: .heavy))
                        .tracking(1)
                        .foregroundStyle(Theme.base)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.chromeGradient))
                    Spacer(minLength: 0)
                    Button {
                        state.udidInput = DeviceIdentity.udid
                        Haptics.tap()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.ice)
                            .padding(7)
                            .background(Circle().fill(Theme.surfaceStrong))
                    }
                    .buttonStyle(PressStyle())
                    .accessibilityLabel("Volver a detectar el UDID")
                }

                Text(state.udidInput.isEmpty ? "Detectando…" : state.udidInput)
                    .font(Theme.mono(12))
                    .foregroundStyle(state.udidInput.isEmpty ? Theme.textFaint : Theme.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.black.opacity(0.35))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(
                                        DeviceIdentity.isValidUDID(state.udidInput)
                                            ? Theme.stroke
                                            : Theme.danger.opacity(0.7),
                                        lineWidth: 1
                                    )
                            )
                    )

                Text("Se detecta solo al abrir la app. iOS no expone el UDID de hardware, así que se usa el identificador estable de este iPhone (Keychain + identifierForVendor). La key queda ligada a key + dispositivo + UDID.")
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textFaint)
                    .fixedSize(horizontal: false, vertical: true)
            }

            PrimaryButton(
                title: state.activating
                    ? "Activando…"
                    : (termsAccepted ? "Activar key" : "Acepta los términos"),
                systemImage: state.activating ? nil : (termsAccepted ? "lock.open.fill" : "lock.fill"),
                busy: state.activating,
                enabled: termsAccepted
                    && state.keyInput.count >= 16
                    && DeviceIdentity.isValidUDID(state.udidInput)
            ) {
                Task { await state.activate() }
            }
        }
        .onAppear {
            // Keychain can still be locked during the first frame; re-read the
            // device identity once the activation card is actually visible.
            state.udidInput = DeviceIdentity.udid
        }
        .nxCard()
    }

    // MARK: - Terms

    private var termsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Terms.title.uppercased())
                    .font(Theme.body(9, weight: .heavy))
                    .tracking(1.5)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Text("v\(Terms.version)")
                    .font(Theme.mono(9))
                    .foregroundStyle(Theme.textFaint)
            }

            Text(Terms.subtitle)
                .font(Theme.body(10))
                .foregroundStyle(Theme.textFaint)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 11) {
                    Text(Terms.intro)
                        .font(Theme.body(11))
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)

                    ForEach(Terms.sections) { section in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(section.title.uppercased())
                                .font(Theme.body(9, weight: .heavy))
                                .tracking(0.8)
                                .foregroundStyle(Theme.text.opacity(0.86))

                            ForEach(section.items, id: \.self) { item in
                                HStack(alignment: .top, spacing: 6) {
                                    Circle()
                                        .fill(Theme.textFaint)
                                        .frame(width: 3, height: 3)
                                        .padding(.top, 6)
                                    Text(item)
                                        .font(Theme.body(10.5))
                                        .foregroundStyle(Theme.textFaint)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }

                    Text(Terms.important)
                        .font(Theme.body(10))
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Theme.surfaceStrong.opacity(0.6))
                        )
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 176)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.black.opacity(0.35))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )

            Button {
                termsAccepted.toggle()
                Terms.Store.set(termsAccepted)
                Haptics.tap()
                if termsAccepted { focused = true }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(termsAccepted ? AnyShapeStyle(Theme.chromeGradient) : AnyShapeStyle(Theme.surfaceStrong))
                        .frame(width: 19, height: 19)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(termsAccepted ? Color.clear : Theme.stroke, lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(Theme.base)
                                .opacity(termsAccepted ? 1 : 0)
                        )

                    Text(Terms.consent)
                        .font(Theme.body(11.5, weight: termsAccepted ? .semibold : .regular))
                        .foregroundStyle(termsAccepted ? Theme.text : Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(termsAccepted ? [.isSelected] : [])

            if !termsAccepted {
                Text(Terms.lockHint)
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textFaint)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(termsAccepted ? Theme.stroke : Theme.stroke.opacity(0.7), lineWidth: 1)
                )
        )
        .animation(.easeOut(duration: 0.18), value: termsAccepted)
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
            Text(state.threat?.integrity.sealed == true
                ? "Token firmado · dispositivo ligado · integridad verificada"
                : "Token firmado · dispositivo ligado · build sin sellar")
                .font(Theme.body(9))
                .foregroundStyle(Theme.textFaint)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 4)
    }
}
