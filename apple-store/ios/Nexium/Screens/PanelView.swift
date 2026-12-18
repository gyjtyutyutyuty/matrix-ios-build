import SwiftUI

/// Panel, laid out like `screen--panel` on the web: header, greeting, player
/// row, Bunny Bundle card, the Accesos list and the ticker.
struct PanelView: View {
    @EnvironmentObject private var state: AppState

    private var basic: PlayerProfile.Basic? { state.player?.profile?.basic }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 6..<12: return "Buenos días"
        case 12..<20: return "Buenas tardes"
        default: return "Buenas noches"
        }
    }

    var body: some View {
        ScreenScroll(topPadding: 8) {
            header
            greetingBlock
            playerRow
            bunnyCard
            sectionHead
            tiles
            ticker
        }
        .task { await state.refreshPlayer() }
    }

    // MARK: - Head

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
                Text("PANEL")
                    .font(Theme.mono(8, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(Theme.textFaint)
                Text("Tu panel")
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.text)
            }
            Spacer()
            HStack(spacing: 5) {
                Circle()
                    .fill(state.license.isActive ? .white : .white.opacity(0.3))
                    .frame(width: 5, height: 5)
                Text("EN VIVO")
                    .font(Theme.mono(8, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(Theme.textMuted)
            }
        }
    }

    private var greetingBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(greeting.uppercased())
                .font(Theme.mono(8, weight: .bold))
                .tracking(1.6)
                .foregroundStyle(Theme.textFaint)
            Text(state.playerError == nil ? "Todo en orden." : "Sin conexión con el servidor.")
                .font(Theme.title(15))
                .foregroundStyle(Theme.textMuted)
        }
    }

    // MARK: - Player

    private var playerRow: some View {
        Button {
            Haptics.tap()
            state.screen = .stats
        } label: {
            HStack(spacing: 12) {
                Image("BunnyPoster")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 46, height: 46)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white.opacity(0.4), lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text(basic?.nickname ?? "Sin datos")
                        .font(Theme.title(15))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text("UID \(basic?.accountId ?? state.prefs.uid) · \(basic?.region ?? state.prefs.region)")
                        .font(Theme.mono(8, weight: .medium))
                        .tracking(0.6)
                        .foregroundStyle(Theme.textFaint)
                }

                Spacer(minLength: 6)

                HStack(spacing: 10) {
                    chip("LVL", "\(basic?.level ?? 0)")
                    chip("RANGO", RankTier.forRankCode(basic?.rank ?? 0).name)
                }
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Theme.textFaint)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Theme.stroke, lineWidth: 1))
            )
        }
        .buttonStyle(PressStyle())
    }

    private func chip(_ label: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(Theme.mono(6.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(Theme.textFaint)
            Text(value)
                .font(Theme.mono(9, weight: .bold))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
        }
    }

    // MARK: - Bunny card

    private var bunnyCard: some View {
        Button {
            Haptics.tap()
            state.screen = .home
        } label: {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.10), Color(white: 0.03)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .stroke(.white.opacity(0.14), lineWidth: 0.8)
                    )

                Image("BunnyPoster")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 150)
                    .shadow(color: .white.opacity(0.18), radius: 18)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 6)

                VStack(alignment: .leading, spacing: 7) {
                    Text("DROP 04 · NUEVO")
                        .font(Theme.mono(6.5, weight: .bold))
                        .tracking(1.2)
                        .foregroundStyle(.black.opacity(0.8))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(.white.opacity(0.7)))
                    Text("Bunny\nBundle")
                        .font(Theme.display(24))
                        .foregroundStyle(Theme.text)
                    Text("Edición cibernética. 5 texturas y modelo 3D interactivo.")
                        .font(Theme.body(10))
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(width: 170, alignment: .leading)
                    HStack(spacing: 4) {
                        Text("ABRIR VISOR 3D")
                            .font(Theme.mono(7.5, weight: .bold))
                            .tracking(1)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 8, weight: .bold))
                    }
                    .foregroundStyle(Theme.text)
                }
                .padding(16)
            }
            .frame(height: 180)
        }
        .buttonStyle(PressStyle())
    }

    // MARK: - Accesos

    private var sectionHead: some View {
        HStack {
            Text("Accesos")
                .font(Theme.title(15))
                .foregroundStyle(Theme.text)
            Spacer()
            Text("⌘K")
                .font(Theme.mono(7, weight: .bold))
                .foregroundStyle(Theme.textFaint)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(Theme.surface))
        }
    }

    private var tiles: some View {
        VStack(spacing: 8) {
            tile("Jugador 3D", "UID, ropa equipada y modelo 3D", "person.crop.rectangle.fill", badge: "3D", screen: .intel)
            tile("Visor 3D", "Bunny Bundle · Drop 04", "sparkles", badge: "3D", screen: .home)
            tile("Estadísticas", "Jugador, rango y clan", "chart.bar.fill", screen: .stats)
            tile("Agresivos", "Colección · próximamente", "flame.fill", badge: "PRONTO", screen: .agresivos)
            tile("Redes Sociales", "Comunidad y soporte", "person.2.fill", screen: .social)
            tile("Store", "Bundles y drops · próximamente", "bag.fill", badge: "PRONTO", screen: .store)
            tile("Tutoriales", "Aprende en 3 minutos", "book.fill", screen: .tutoriales)
            tile("Ajustes", "Key y dispositivo", "gearshape.fill", screen: .settings)
            tile("Noticias", "Drop 04 ya disponible", "newspaper.fill", screen: .noticias)
        }
    }

    private func tile(_ title: String, _ detail: String, _ symbol: String, badge: String? = nil, screen: Screen) -> some View {
        Button {
            Haptics.tap()
            state.screen = screen
        } label: {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.surface))

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.title(13))
                        .foregroundStyle(Theme.text)
                    Text(detail)
                        .font(Theme.body(9.5))
                        .foregroundStyle(Theme.textFaint)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if let badge {
                    Text(badge)
                        .font(Theme.mono(6, weight: .bold))
                        .tracking(0.6)
                        .foregroundStyle(Theme.textMuted)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.surface))
                }
                Image(systemName: "chevron.up")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Theme.textFaint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(.white.opacity(0.035))
                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(.white.opacity(0.06), lineWidth: 0.8))
            )
        }
        .buttonStyle(PressStyle())
    }

    // MARK: - Ticker

    private var ticker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(tickerItems.enumerated()), id: \.offset) { _, item in
                    Text(item)
                        .font(Theme.mono(7, weight: .semibold))
                        .tracking(1.2)
                        .foregroundStyle(Theme.textFaint)
                    Text("◆")
                        .font(.system(size: 5))
                        .foregroundStyle(Theme.textFaint.opacity(0.6))
                }
            }
            .padding(.vertical, 6)
        }
        .disabled(true)
    }

    private var tickerItems: [String] {
        ["DROP 04 ACTIVO", "KEY VERIFICADA", "MODELO 3D GLB", "COMUNIDAD 10,482", "UPTIME 99.98%"]
    }
}
