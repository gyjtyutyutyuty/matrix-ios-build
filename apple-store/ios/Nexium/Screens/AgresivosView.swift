import SwiftUI

/// Agresivos is parked until the next drop. The seven AIM packs live on Inicio
/// now, one button each; this screen keeps the door and explains the move.
struct AgresivosView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScreenScroll(topPadding: 14) {
            ScreenHeader(
                eyebrow: "Colección",
                title: "Agresivos",
                subtitle: "La colección completa vuelve en el próximo drop."
            )

            SoonCard(
                mark: "scope",
                eyebrow: "COLECCIÓN · REESCRIBIENDO",
                title: "PRÓXIMAMENTE",
                copy: "Mientras tanto, los parches AIM se activan desde Inicio con un solo botón. La sensibilidad sigue disponible en tus notas.",
                actionTitle: "Ir a los parches",
                actionSymbol: "flame.fill"
            ) {
                Haptics.tap()
                state.screen = .home
            }
        }
    }
}

/// Shared "coming soon" panel so Store and Agresivos cannot drift apart.
struct SoonCard: View {
    let mark: String
    let eyebrow: String
    let title: String
    let copy: String
    var actionTitle: String?
    var actionSymbol: String = "arrow.left"
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.12), Color.white.opacity(0.03)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
                Image(systemName: mark)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.ice)
            }
            .frame(width: 64, height: 64)
            .shadow(color: .white.opacity(0.08), radius: 24)

            VStack(spacing: 6) {
                Text(eyebrow)
                    .font(Theme.mono(8, weight: .regular))
                    .tracking(2.2)
                    .foregroundStyle(Theme.textFaint)
                Text(title)
                    .font(Theme.display(24))
                    .tracking(3)
                    .foregroundStyle(Theme.chromeGradient)
                Text(copy)
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
            }

            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Circle()
                        .fill(Theme.textMuted)
                        .frame(width: 5, height: 5)
                    Text("EN PREPARACIÓN")
                        .font(Theme.mono(8, weight: .regular))
                        .tracking(1.6)
                        .foregroundStyle(Theme.textMuted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.surface))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))

                if let actionTitle, let action {
                    Button {
                        action()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: actionSymbol)
                                .font(.system(size: 10, weight: .semibold))
                            Text(actionTitle)
                                .font(Theme.body(10, weight: .heavy))
                                .tracking(0.4)
                        }
                        .foregroundStyle(Theme.base)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Theme.chromeGradient))
                    }
                    .buttonStyle(PressStyle())
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }
}
