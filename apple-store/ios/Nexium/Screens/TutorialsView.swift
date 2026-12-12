import SwiftUI

struct TutorialsView: View {
    @EnvironmentObject private var state: AppState
    @State private var expanded: String?

    var body: some View {
        ScreenScroll(topPadding: 6) {
            ScreenHeader(
                eyebrow: "Aprende",
                title: "Tutoriales",
                subtitle: "Guías cortas, aplicables en la próxima partida."
            )
            ForEach(state.tutorials) { tutorial in
                card(tutorial)
            }
        }
    }

    private func card(_ tutorial: Tutorial) -> some View {
        let open = expanded == tutorial.id
        return VStack(alignment: .leading, spacing: 10) {
            Button {
                Haptics.tap()
                withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                    expanded = open ? nil : tutorial.id
                }
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        Circle().fill(Theme.blue.opacity(0.16))
                        Image(systemName: "play.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.ice)
                            .offset(x: 1)
                    }
                    .frame(width: 38, height: 38)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Pill(text: tutorial.level, tint: Theme.blue)
                            Text("\(tutorial.minutes) min")
                                .font(Theme.mono(9, weight: .regular))
                                .foregroundStyle(Theme.textFaint)
                        }
                        Text(tutorial.title)
                            .font(Theme.title(16))
                            .foregroundStyle(Theme.text)
                            .multilineTextAlignment(.leading)
                        Text(tutorial.subtitle)
                            .font(Theme.body(11))
                            .foregroundStyle(Theme.textMuted)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: open ? "chevron.up" : "chevron.down")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.textFaint)
                        .padding(.top, 4)
                }
            }
            .buttonStyle(PressStyle(scale: 0.99))

            if open {
                VStack(alignment: .leading, spacing: 8) {
                    DividerLine()
                    ForEach(tutorial.points.indices, id: \.self) { index in
                        let point = tutorial.points[index]
                        HStack(alignment: .top, spacing: 9) {
                            Text("\(index + 1)")
                                .font(Theme.mono(9, weight: .bold))
                                .foregroundStyle(.black)
                                .frame(width: 17, height: 17)
                                .background(Circle().fill(Theme.ice))
                            Text(point)
                                .font(Theme.body(12))
                                .foregroundStyle(Theme.textMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .nxCard(padding: 14)
    }
}
