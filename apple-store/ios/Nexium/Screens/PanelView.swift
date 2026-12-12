import SwiftUI
import UIKit

struct PanelView: View {
    @EnvironmentObject private var state: AppState

    private var basic: PlayerProfile.Basic? { state.player?.profile?.basic }
    private var career: CareerStats? { state.player?.career }

    var body: some View {
        ScreenScroll(topPadding: 14) {
            ScreenHeader(
                eyebrow: "Cuenta",
                title: "Panel",
                subtitle: "Todo lo que el servidor sabe de tu cuenta, en una pantalla."
            )
            accountCard
            resources
            ranks
            careerGrid
            actions
        }
        .task { await state.refreshPlayer() }
        .refreshable { await state.refreshPlayer(force: true) }
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image("BunnyPoster")
                    .resizable()
                    .scaledToFill()
                    .frame(width: 54, height: 54)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Theme.strokeStrong, lineWidth: 1)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(basic?.nickname ?? "—")
                        .font(Theme.title(18))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text("UID \(basic?.accountId ?? state.prefs.uid) · \(state.prefs.region)")
                        .font(Theme.mono(10, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("NIVEL")
                        .font(Theme.body(8, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(Theme.textFaint)
                    Text("\(basic?.level ?? 0)")
                        .font(Theme.display(26))
                        .foregroundStyle(Theme.ice)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Experiencia")
                        .font(Theme.body(10))
                        .foregroundStyle(Theme.textMuted)
                    Spacer()
                    Text("\(basic?.exp ?? 0)")
                        .font(Theme.mono(10, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                }
                MeterBar(fraction: Double(basic?.exp ?? 0) / 4_000_000)
            }

            if let signature = state.player?.profile?.social?.signature, !signature.isEmpty {
                Text("“\(signature)”")
                    .font(Theme.body(12))
                    .italic()
                    .foregroundStyle(Theme.textMuted)
                    .lineLimit(2)
            }

            HStack(spacing: 16) {
                Label("\(basic?.liked ?? 0) me gusta", systemImage: "heart.fill")
                Label(state.player?.profile?.pet?.name ?? "Sin mascota", systemImage: "pawprint.fill")
                    .lineLimit(1)
                Spacer()
            }
            .font(Theme.body(10, weight: .medium))
            .foregroundStyle(Theme.textMuted)
        }
        .nxCard()
    }

    private var resources: some View {
        HStack(spacing: 12) {
            resourceTile(
                label: "Oro",
                value: format(state.player?.profile?.credit?.gold ?? 0),
                symbol: "circle.hexagongrid.fill",
                tint: Color(hex: 0xF2C14E)
            )
            resourceTile(
                label: "Diamantes",
                value: format(state.player?.profile?.credit?.diamond ?? 0),
                symbol: "diamond.fill",
                tint: Theme.ice
            )
        }
    }

    private func resourceTile(label: String, value: String, symbol: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 1) {
                Text(label.uppercased())
                    .font(Theme.body(8, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textFaint)
                Text(value)
                    .font(Theme.mono(15))
                    .foregroundStyle(Theme.text)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    private var ranks: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Rangos")
            HStack(spacing: 12) {
                rankTile(title: "Battle Royale", tier: state.playerRank, points: state.player?.rankPoints ?? 0)
                rankTile(title: "Clasificatoria", tier: state.csRank, points: state.player?.csPoints ?? 0)
            }
        }
    }

    private func rankTile(title: String, tier: RankTier, points: Int) -> some View {
        VStack(spacing: 8) {
            RankBadge(tier: tier, size: 62)
            Text(title.uppercased())
                .font(Theme.body(8, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(Theme.textFaint)
            Text(tier.name)
                .font(Theme.title(13))
                .foregroundStyle(Theme.text)
            Text("\(points) pts")
                .font(Theme.mono(11, weight: .regular))
                .foregroundStyle(Theme.ice)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    private var careerGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Carrera")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                StatTile(label: "Partidas", value: format(career?.matches ?? 0))
                StatTile(label: "Victorias", value: format(career?.wins ?? 0))
                StatTile(label: "Bajas", value: format(career?.kills ?? 0))
                StatTile(
                    label: "K/D",
                    value: String(format: "%.2f", PlayerService.killDeath(career: career)),
                    detail: "ratio"
                )
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 10) {
            GhostButton(title: "Copiar UID", systemImage: "doc.on.doc") {
                UIPasteboard.general.string = basic?.accountId ?? state.prefs.uid
                state.show(Toast(text: "UID copiado.", kind: .info))
            }
            GhostButton(title: "Ajustes de cuenta", systemImage: "gearshape") {
                state.screen = .settings
            }
        }
    }

    private func format(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "."
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }
}
