import SwiftUI

struct SocialView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScreenScroll(topPadding: 6) {
            ScreenHeader(
                eyebrow: "Comunidad",
                title: "Social",
                subtitle: "Canales oficiales, soporte y anuncios."
            )

            communityCard

            VStack(spacing: 10) {
                ForEach(state.socials) { link in
                    row(link)
                }
            }

            Text("Solo los canales de esta lista son oficiales. Cualquier otro perfil que use el nombre MATRIX IOS es falso.")
                .font(Theme.body(10))
                .foregroundStyle(Theme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var communityCard: some View {
        HStack(spacing: 14) {
            Image("BunnyPoster")
                .resizable()
                .scaledToFit()
                .frame(width: 84)
            VStack(alignment: .leading, spacing: 6) {
                Pill(text: "SOPORTE 24/7", tint: Theme.ice)
                Text("Respuesta en menos de 12 h")
                    .font(Theme.title(15))
                    .foregroundStyle(Theme.text)
                Text("Adjunta tu key y el UID cuando abras un ticket.")
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.blue.opacity(0.22), Theme.blueDeep.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .stroke(Theme.blue.opacity(0.3), lineWidth: 1)
                )
        )
        .clipped()
    }

    private func row(_ link: SocialLink) -> some View {
        Button {
            Haptics.tap()
            if link.id == "discord", let url = URL(string: "https://discord.gg/yMFt4Bm6y") {
                UIApplication.shared.open(url)
                state.show(Toast(text: "Abriendo Discord.", kind: .info))
                return
            }
            UIPasteboard.general.string = link.handle
            state.show(Toast(text: "\(link.label): \(link.handle) copiado.", kind: .info))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol(for: link.glyph))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ice)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.surfaceStrong))
                VStack(alignment: .leading, spacing: 1) {
                    Text(link.label)
                        .font(Theme.title(13))
                        .foregroundStyle(Theme.text)
                    Text(link.handle)
                        .font(Theme.mono(10, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer()
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.textFaint)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PressStyle())
    }

    private func symbol(for glyph: String) -> String {
        switch glyph {
        case "paperplane": return "paperplane.fill"
        case "bubble": return "bubble.left.and.bubble.right.fill"
        case "play": return "play.rectangle.fill"
        case "music": return "music.note"
        case "camera": return "camera.fill"
        case "phone": return "phone.fill"
        default: return "link"
        }
    }
}
