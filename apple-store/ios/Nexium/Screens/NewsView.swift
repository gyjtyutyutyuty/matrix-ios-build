import SwiftUI

struct NewsView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScreenScroll(topPadding: 6) {
            ScreenHeader(
                eyebrow: "Novedades",
                title: "Noticias",
                subtitle: "Cambios de la app y del servicio."
            )
            ForEach(state.news) { item in
                card(item)
            }
        }
    }

    private func card(_ item: NewsItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Pill(text: item.tag, tint: Theme.blue)
                Spacer()
                Text(item.date)
                    .font(Theme.mono(9, weight: .regular))
                    .foregroundStyle(Theme.textFaint)
            }
            Text(item.title)
                .font(Theme.title(18))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Text(item.body)
                .font(Theme.body(12))
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .nxCard()
    }
}
