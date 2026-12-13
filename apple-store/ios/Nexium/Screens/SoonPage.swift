import SwiftUI

/// The web's `page-head` + `soon-card` pair, shared by Store and Agresivos.
struct SoonPage: View {
    @EnvironmentObject private var state: AppState

    let eyebrow: String
    let title: String
    let cardEyebrow: String
    let copy: String
    let symbol: String
    let actionTitle: String
    var action: () -> Void

    var body: some View {
        ScreenScroll(topPadding: 8) {
            header
            card
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                Haptics.tap()
                state.screen = .home
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.surface))
                    .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
            }
            .buttonStyle(PressStyle())

            VStack(alignment: .leading, spacing: 1) {
                Text(eyebrow.uppercased())
                    .font(Theme.mono(8, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(Theme.textFaint)
                Text(title)
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.text)
            }
            Spacer()
            Text("PRONTO")
                .font(Theme.mono(7, weight: .bold))
                .tracking(1)
                .foregroundStyle(Theme.textMuted)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Theme.surface))
                .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        }
    }

    private var card: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(.white.opacity(0.05))
                    .frame(width: 92, height: 92)
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .light))
                    .foregroundStyle(Theme.text.opacity(0.85))
            }
            .padding(.top, 18)

            Text(cardEyebrow.uppercased())
                .font(Theme.mono(7, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(Theme.textFaint)

            Text("PRÓXIMAMENTE")
                .font(Theme.display(26))
                .tracking(1)
                .foregroundStyle(Theme.text)

            Text(copy)
                .font(Theme.body(11.5))
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)

            HStack(spacing: 10) {
                HStack(spacing: 5) {
                    Circle().fill(.white.opacity(0.6)).frame(width: 4, height: 4)
                    Text("EN PREPARACIÓN")
                        .font(Theme.mono(7, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(Theme.textMuted)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().stroke(Theme.stroke, lineWidth: 1))

                Button(action: action) {
                    Text(actionTitle)
                        .font(Theme.mono(8, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(.white.opacity(0.92)))
                }
                .buttonStyle(PressStyle())
            }
            .padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.07), Color(white: 0.025)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(.white.opacity(0.09), lineWidth: 0.8)
                )
        )
    }
}
