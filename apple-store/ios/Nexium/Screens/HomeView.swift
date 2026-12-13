import SwiftUI
import UIKit

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @State private var banner: UIImage?
    @State private var heroRotation = 0.0

    var body: some View {
        ScreenScroll(topPadding: 14) {
            topBar
            threeDHero
            activationStatus
            patchesPreview
            if let notice = state.notice {
                noticeCard(notice)
            }
            heroCard
            AimPatchPanel()
            HoloPatchCard()
            rankStrip
            quickGrid
            featured
            shortcuts
        }
        .task { await state.refreshPlayer() }
        .refreshable { await state.refreshPlayer(force: true) }
        .onAppear {
            guard heroRotation == 0 else { return }
            withAnimation(.linear(duration: 18).repeatForever(autoreverses: false)) {
                heroRotation = 360
            }
        }
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(alignment: .center) {
            Wordmark()
            Spacer()
            HStack(spacing: 6) {
                Circle()
                    .fill(state.license.isActive ? Theme.success : Theme.textFaint)
                    .frame(width: 6, height: 6)
                Text(state.license.isActive ? "EN LÍNEA" : "LOCAL")
                    .font(Theme.body(9, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Theme.textMuted)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(Theme.surface))
            .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
        }
    }

    // MARK: - 3D hero and activation

    private var threeDHero: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(colors: [Theme.blueDeep.opacity(0.52), Theme.baseElevated.opacity(0.9), Theme.blue.opacity(0.16)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Theme.ice.opacity(0.32), lineWidth: 1))
            Circle().stroke(Theme.ice.opacity(0.18), lineWidth: 1).frame(width: 228, height: 228)
                .rotation3DEffect(.degrees(66), axis: (x: 1, y: 0, z: 0)).rotationEffect(.degrees(heroRotation))
            Circle().stroke(Theme.blue.opacity(0.34), lineWidth: 1).frame(width: 178, height: 178)
                .rotation3DEffect(.degrees(70), axis: (x: 0, y: 1, z: 0)).rotationEffect(.degrees(-heroRotation * 1.25))
            VStack(spacing: 7) {
                ZStack {
                    Circle().fill(Theme.blue.opacity(0.28)).frame(width: 132, height: 132).blur(radius: 18)
                    Image("BunnyPoster").resizable().scaledToFill().frame(width: 112, height: 112)
                        .clipShape(Circle()).overlay(Circle().stroke(Theme.ice.opacity(0.72), lineWidth: 1.5))
                        .shadow(color: Theme.blue.opacity(0.48), radius: 22)
                        .rotation3DEffect(.degrees(8), axis: (x: 0, y: 1, z: 0))
                }
                Text("NEXIUM CORE").font(Theme.body(10, weight: .heavy)).tracking(3).foregroundStyle(Theme.ice)
                Text("CENTRO DE CONTROL").font(Theme.mono(9)).tracking(1.5).foregroundStyle(Theme.textMuted)
            }
        }
        .frame(height: 255).clipped().shadow(color: Theme.blue.opacity(0.2), radius: 24, y: 12)
    }

    private var activationStatus: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(Theme.success)
            VStack(alignment: .leading, spacing: 3) {
                Text("ACTIVACIÓN COMPLETA").font(Theme.body(10, weight: .heavy)).tracking(1.5).foregroundStyle(Theme.success)
                Text(state.license.key.isEmpty ? "Licencia verificada" : state.license.key).font(Theme.mono(10)).foregroundStyle(Theme.textMuted).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: 4)
            Pill(text: state.license.plan.isEmpty ? "NEXIUM" : state.license.plan, tint: Theme.ice)
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(Theme.success.opacity(0.08)).overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(Theme.success.opacity(0.25), lineWidth: 1)))
    }

    private var patchesPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(title: "PATCHES")
                Spacer()
                Button("Ver todos") {
                    Haptics.tap()
                    state.presentedSheet = .agresivos
                }
                .font(Theme.body(10, weight: .bold))
                .foregroundStyle(Theme.ice)
            }
            ForEach(Array(state.aimPatches.prefix(3))) { patch in
                Button {
                    Haptics.tap()
                    state.presentedSheet = .agresivos
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "bolt.shield.fill")
                            .foregroundStyle(Theme.ice)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.blue.opacity(0.18)))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(patch.name).font(Theme.title(13)).foregroundStyle(Theme.text)
                            Text(patch.subtitle).font(Theme.body(10)).foregroundStyle(Theme.textMuted).lineLimit(1)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.textFaint)
                    }
                    .padding(11)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface))
                }
                .buttonStyle(PressStyle())
            }
        }
    }

    // MARK: - Notice

    private func noticeCard(_ notice: RemoteFeed.Notice) -> some View {
        HStack(spacing: 10) {
            Image(systemName: notice.kind == "warning" ? "exclamationmark.triangle.fill" : "megaphone.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(notice.kind == "warning" ? Theme.danger : Theme.ice)
            Text(notice.text)
                .font(Theme.body(11, weight: .medium))
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.blue.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.blue.opacity(0.28), lineWidth: 1)
                )
        )
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                avatar
                VStack(alignment: .leading, spacing: 5) {
                    Text(state.player?.profile?.basic?.nickname ?? "Cargando…")
                        .font(Theme.display(24))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    HStack(spacing: 6) {
                        Pill(text: "Nv \(state.player?.profile?.basic?.level ?? 0)", tint: Theme.ice)
                        Pill(text: state.prefs.region, tint: Theme.blue)
                        if let clan = state.player?.profile?.clan?.clanName, !clan.isEmpty {
                            Pill(text: "\(clan) · \(state.player?.profile?.clan?.clanLevel ?? 0)", tint: Theme.blueDeep)
                        }
                    }
                    HStack(spacing: 12) {
                        Label("\(state.player?.profile?.basic?.liked ?? 0)", systemImage: "heart.fill")
                        Label("\(state.player?.profile?.basic?.accountId ?? state.prefs.uid)", systemImage: "number")
                    }
                    .font(Theme.body(10, weight: .medium))
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            if let error = state.playerError {
                HStack(spacing: 8) {
                    Image(systemName: "wifi.exclamationmark")
                        .font(.system(size: 12))
                    Text(error)
                        .font(Theme.body(11))
                        .lineLimit(2)
                    Spacer()
                    Button("Reintentar") {
                        Task { await state.refreshPlayer(force: true) }
                    }
                    .font(Theme.body(11, weight: .bold))
                    .foregroundStyle(Theme.ice)
                }
                .foregroundStyle(Theme.textMuted)
                .padding(.top, 2)
            }
        }
        .hudPanel(sweep: true, padding: 16)
    }

    private var avatar: some View {
        ZStack {
            Circle()
                .fill(Theme.blue.opacity(0.18))
                .blur(radius: 14)
                .frame(width: 84, height: 84)
            avatarImage
                .frame(width: 74, height: 74)
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .stroke(Theme.ice.opacity(0.6), lineWidth: 1.4)
                )
            Circle()
                .trim(from: 0, to: 0.72)
                .stroke(Theme.iceGradient, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 84, height: 84)
                .opacity(state.playerLoading ? 0.35 : 0.9)
        }
        .background(
            HoloHalo()
                .scaleEffect(1.34)
                .opacity(0.85)
        )
    }

    @ViewBuilder
    private var avatarImage: some View {
        Group {
            if let banner {
                Image(uiImage: banner).resizable().scaledToFill()
            } else {
                fallbackAvatar
            }
        }
        .task(id: "\(state.prefs.uid)|\(state.license.key)") {
            banner = await PlayerService.shared.banner(
                uid: state.prefs.uid,
                licenseKey: state.license.key
            )
        }
    }

    private var fallbackAvatar: some View {
        Image("BunnyPoster")
            .resizable()
            .scaledToFill()
            .background(Theme.baseElevated)
    }

    // MARK: - Rank

    private var rankStrip: some View {
        HStack(spacing: 12) {
            RankBadge(tier: state.playerRank, size: 66)
            VStack(alignment: .leading, spacing: 5) {
                Text("RANGO BR")
                    .font(Theme.body(9, weight: .heavy))
                    .tracking(1.6)
                    .foregroundStyle(Theme.textMuted)
                Text(state.playerRank.name)
                    .font(Theme.display(19))
                    .foregroundStyle(Theme.text)
                HStack(spacing: 6) {
                    Text("\(state.player?.rankPoints ?? 0) RP")
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.ice)
                    Text("· \(state.player?.profile?.basic?.rank ?? 0)")
                        .font(Theme.mono(11, weight: .regular))
                        .foregroundStyle(Theme.textFaint)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("CLASIFICATORIA")
                    .font(Theme.body(8, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textFaint)
                Text(state.csRank.name)
                    .font(Theme.title(13))
                    .foregroundStyle(Theme.text)
                Text("\(state.player?.csPoints ?? 0) pts")
                    .font(Theme.mono(10, weight: .regular))
                    .foregroundStyle(Theme.textMuted)
            }
        }
        .nxCard(padding: 14)
    }

    // MARK: - Quick actions

    private var quickGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            actionTile(title: "Panel", detail: "Cuenta y recursos", symbol: "square.grid.2x2.fill", screen: .panel)
            actionTile(title: "Stats", detail: "Rango y carrera", symbol: "chart.bar.fill", screen: .stats)
            actionTile(title: "Tienda", detail: "Próximamente", symbol: "bag.fill", screen: .store)
            actionTile(title: "Tutoriales", detail: "Sensibilidad y rush", symbol: "play.rectangle.fill", screen: .tutoriales)
        }
    }

    private func actionTile(title: String, detail: String, symbol: String, screen: Screen) -> some View {
        Button {
            Haptics.tap()
            state.screen = screen
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.ice)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.blue.opacity(0.18)))
                Text(title)
                    .font(Theme.title(14))
                    .foregroundStyle(Theme.text)
                Text(detail)
                    .font(Theme.body(10))
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                    .fill(Theme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                            .stroke(Theme.stroke, lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PressStyle())
    }

    // MARK: - Featured

    private var featured: some View {
        Button {
            Haptics.tap()
            state.screen = .noticias
        } label: {
            HStack(spacing: 14) {
                if let item = state.news.first {
                    VStack(alignment: .leading, spacing: 8) {
                        Pill(text: item.tag, tint: Theme.blue, filled: false)
                        Text(item.title)
                            .font(Theme.title(17))
                            .foregroundStyle(Theme.text)
                            .multilineTextAlignment(.leading)
                        Text(item.body)
                            .font(Theme.body(11))
                            .foregroundStyle(Theme.textMuted)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(item.date)
                            .font(Theme.mono(9, weight: .regular))
                            .foregroundStyle(Theme.textFaint)
                    }
                }
                Spacer(minLength: 0)
                Image("BunnyPoster")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 84)
                    .opacity(0.95)
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.blue.opacity(0.18), Theme.blueDeep.opacity(0.1)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                            .stroke(Theme.blue.opacity(0.3), lineWidth: 1)
                    )
            )
        }
        .buttonStyle(PressStyle())
    }

    private var shortcuts: some View {
        VStack(spacing: 10) {
            shortcutRow(title: "Agresivos", detail: "Próximamente · parches en Inicio", symbol: "flame.fill", screen: .agresivos)
            shortcutRow(title: "Social", detail: "Comunidad y soporte", symbol: "bubble.left.and.bubble.right.fill", screen: .social)
        }
    }

    private func shortcutRow(title: String, detail: String, symbol: String, screen: Screen) -> some View {
        Button {
            Haptics.tap()
            state.presentedSheet = screen
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.ice)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Theme.surfaceStrong))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(Theme.title(13))
                        .foregroundStyle(Theme.text)
                    Text(detail)
                        .font(Theme.body(10))
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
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
}
