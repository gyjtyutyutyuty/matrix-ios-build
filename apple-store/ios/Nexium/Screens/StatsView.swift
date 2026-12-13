import SwiftUI
import UIKit

/// Live Free Fire telemetry. Everything on this screen is derived from the
/// linked account: no decorative numbers, no placeholder rings. When the
/// upstream career block is missing, the meters read empty instead of fake.
struct StatsView: View {
    @EnvironmentObject private var state: AppState

    @State private var avatar: UIImage?

    // MARK: - Live slices

    private var basic: PlayerProfile.Basic? { state.player?.profile?.basic }
    private var career: CareerStats? { state.player?.career }

    private var matches: Int { career?.matches ?? 0 }
    private var wins: Int { career?.wins ?? 0 }
    private var kills: Int { career?.kills ?? 0 }
    private var deaths: Int { career?.deaths ?? 0 }
    private var headshots: Int { career?.headshots ?? 0 }
    private var damage: Int { career?.damage ?? 0 }
    private var known: Bool { matches > 0 }

    private var kd: Double { deaths > 0 ? Double(kills) / Double(deaths) : 0 }
    private var dpm: Double { matches > 0 ? Double(damage) / Double(matches) : 0 }
    private var winRate: Double { matches > 0 ? Double(wins) / Double(matches) : 0 }
    private var survival: Double { matches > 0 ? max(0, 1 - Double(deaths) / Double(matches)) : 0 }
    private var hsRate: Double { kills > 0 ? min(100, Double(headshots) / Double(kills) * 100) : 0 }
    private var level: Int { basic?.level ?? 0 }

    private var brPoints: Int { state.player?.rankPoints ?? 0 }
    private var csPoints: Int { state.player?.csPoints ?? 0 }

    // MARK: - Normalised inputs (same model as the web panel)

    private var effN: Double { min(1, winRate / 0.35) }
    private var lethalN: Double { min(1, kd / 4) }
    private var survN: Double { min(1, survival / 0.85) }
    private var accN: Double { min(1, hsRate / 60) }

    private var combatScore: Int {
        guard known else { return 0 }
        let raw = lethalN * 0.32 + effN * 0.28 + survN * 0.22 + accN * 0.18
        return Int((raw * 100).rounded())
    }

    private var brPct: Double { min(99, max(0, Double(brPoints % 5000) / 50)) }
    private var csPct: Double { min(99, max(0, Double(csPoints % 500) / 5)) }

    private var radarValues: [Double] {
        [
            min(1, kd / 4),
            min(1, dpm / 1500),
            min(1, winRate / 0.4),
            min(1, survival / 0.85),
            min(1, hsRate / 60),
            min(1, Double(level) / 80),
        ]
    }

    private var syncTime: String {
        let date = state.player?.fetchedAt ?? Date()
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private var uid: String {
        basic?.accountId ?? state.prefs.uid
    }

    private var region: String {
        basic?.region ?? state.prefs.region
    }

    // MARK: - Body

    var body: some View {
        ScreenScroll(topPadding: 12) {
            header
            HUDStrip(left: "Enlace activo", right: "SINC \(syncTime) · \(region)")
            playerNotice
            playerCard
            combatBlock
            rankDuo
            qualBlock
            levelBar
            radarBlock
            matrixBlock
        }
        .task { await state.refreshPlayer() }
        .refreshable { await state.refreshPlayer(force: true) }
        .task(id: "\(state.prefs.uid)|\(state.license.key)") {
            avatar = await PlayerService.shared.banner(
                uid: state.prefs.uid,
                licenseKey: state.license.key
            )
        }
    }

    // MARK: - Notice

    @ViewBuilder
    private var playerNotice: some View {
        if let error = state.playerError {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text("SIN DATOS EN VIVO")
                        .font(Theme.body(8, weight: .heavy))
                        .tracking(1.5)
                }
                .foregroundStyle(Theme.danger)

                Text(error)
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)

                GhostButton(title: "Reintentar", systemImage: "arrow.clockwise") {
                    Task { await state.refreshPlayer(force: true) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .nxCard(padding: 14)
        } else if state.player == nil && state.playerLoading {
            HStack(spacing: 9) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.ice)
                Text("Consultando Free Fire…")
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 0)
            }
            .nxCard(padding: 14)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("FREE FIRE · NÚCLEO EN VIVO")
                    .font(Theme.body(8, weight: .heavy))
                    .tracking(1.9)
                    .foregroundStyle(Theme.textMuted)
                Text("Estadísticas")
                    .font(Theme.display(30))
                    .foregroundStyle(Theme.text)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                Button {
                    Haptics.tap()
                    Task { await state.refreshPlayer(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surface))
                        .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Actualizar estadísticas")

                Text(region.uppercased())
                    .font(Theme.mono(10, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(Theme.surface))
                    .overlay(Capsule().stroke(Theme.stroke, lineWidth: 1))
            }
        }
    }

    // MARK: - Player card

    private var playerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                avatarView
                VStack(alignment: .leading, spacing: 3) {
                    Text("FREE FIRE · JUGADOR")
                        .font(Theme.body(8, weight: .heavy))
                        .tracking(1.6)
                        .foregroundStyle(Theme.textFaint)
                    Text(basic?.nickname ?? "—")
                        .font(Theme.display(21))
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("UID \(uid) · \(region)")
                        .font(Theme.mono(9, weight: .regular))
                        .foregroundStyle(Theme.textMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(spacing: 0) {
                    Text("NIVEL")
                        .font(Theme.body(7, weight: .heavy))
                        .tracking(1.1)
                        .foregroundStyle(Theme.textFaint)
                    Text(level > 0 ? "\(level)" : "—")
                        .font(Theme.display(22))
                        .foregroundStyle(Theme.text)
                }
            }

            HStack(spacing: 6) {
                chip(value: known ? String(format: "%.2f", kd) : "—", label: "K/D")
                chip(value: basic?.liked.map { compact($0) } ?? "—", label: "LIKES")
                chip(value: "S—", label: "TEMPORADA")
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Circle()
                        .fill(Theme.ice)
                        .frame(width: 4, height: 4)
                        .shadow(color: Theme.ice.opacity(0.8), radius: 4)
                    Text("LIVE")
                        .font(Theme.body(8, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(Theme.textMuted)
                }
            }
        }
        .hudPanel(sweep: true)
    }

    private var avatarView: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.07))
                .frame(width: 64, height: 64)
            Group {
                if let avatar {
                    Image(uiImage: avatar)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image("BunnyPoster")
                        .resizable()
                        .scaledToFill()
                }
            }
            .frame(width: 58, height: 58)
            .clipShape(Circle())
            .overlay(Circle().stroke(Theme.strokeStrong, lineWidth: 1))
            Circle()
                .trim(from: 0, to: 0.7)
                .stroke(Theme.chromeGradient, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 64, height: 64)
        }
        .frame(width: 64, height: 64)
    }

    private func chip(value: String, label: String) -> some View {
        HStack(spacing: 4) {
            Text(value)
                .font(Theme.mono(9))
                .foregroundStyle(Theme.text)
            Text(label)
                .font(Theme.body(7, weight: .heavy))
                .tracking(1)
                .foregroundStyle(Theme.textFaint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.white.opacity(0.05)))
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 0.8))
    }

    // MARK: - Combat index

    private var combatBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HUDHead(title: "Índice de combate", meta: "Modelo 0—100")
            HStack(spacing: 16) {
                CombatRing(score: combatScore, size: 118)
                VStack(spacing: 11) {
                    HUDMeter(
                        label: "Eficiencia",
                        value: known ? String(format: "%.1f%%", winRate * 100) : "—",
                        fraction: effN
                    )
                    HUDMeter(
                        label: "Letalidad",
                        value: known && kd > 0 ? String(format: "%.2f", kd) : "—",
                        fraction: lethalN
                    )
                    HUDMeter(
                        label: "Supervivencia",
                        value: known ? String(format: "%.0f%%", survival * 100) : "—",
                        fraction: survN
                    )
                    HUDMeter(
                        label: "Precisión",
                        value: known && hsRate > 0 ? String(format: "%.0f%%", hsRate) : "—",
                        fraction: accN
                    )
                }
                .frame(maxWidth: .infinity)
            }
            .hudPanel(padding: 16)
        }
    }

    // MARK: - Rank tiles

    private var rankDuo: some View {
        HStack(spacing: 10) {
            rankTile(tag: "Rango BR", tier: state.playerRank, points: brPoints, pct: brPct)
            rankTile(tag: "Rango CS", tier: state.csRank, points: csPoints, pct: csPct)
        }
    }

    private func rankTile(tag: String, tier: RankTier, points: Int, pct: Double) -> some View {
        VStack(spacing: 7) {
            HStack {
                Text(tag.uppercased())
                    .font(Theme.body(8, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textMuted)
                Spacer(minLength: 4)
                Text("S—")
                    .font(Theme.mono(7, weight: .regular))
                    .foregroundStyle(Theme.textFaint)
            }
            RankBadge(tier: tier, size: 56)
            Text(rankLabel(tier, points: points))
                .font(Theme.title(12))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(points.formatted())
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.ice)
                Text("PTS")
                    .font(Theme.body(7, weight: .heavy))
                    .tracking(1)
                    .foregroundStyle(Theme.textFaint)
            }
            TickBar(fraction: pct / 100, height: 4)
        }
        .frame(maxWidth: .infinity)
        .hudPanel(padding: 12)
    }

    // MARK: - Qualifying

    private var qualBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HUDHead(title: "Clasificatoria", meta: "BR / CS")
            HStack(spacing: 10) {
                qualCard(label: "BR", pct: brPct, points: brPoints)
                qualCard(label: "CS", pct: csPct, points: csPoints)
            }
        }
    }

    private func qualCard(label: String, pct: Double, points: Int) -> some View {
        VStack(spacing: 8) {
            HUDGauge(
                fraction: pct / 100,
                value: String(format: "%.1f%%", pct),
                caption: label,
                size: 72
            )
            VStack(spacing: 2) {
                Text("\(label) CLASIFICATORIA")
                    .font(Theme.body(7, weight: .heavy))
                    .tracking(1)
                    .foregroundStyle(Theme.textFaint)
                Text("\(points.formatted()) PTS")
                    .font(Theme.mono(10))
                    .foregroundStyle(Theme.text)
            }
        }
        .frame(maxWidth: .infinity)
        .hudPanel(padding: 12)
    }

    // MARK: - Level

    private var levelBar: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("NIVEL")
                    .font(Theme.body(8, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(Theme.textMuted)
                Text(level > 0 ? "\(level)" : "—")
                    .font(Theme.mono(11))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("PERFIL · \(syncTime)")
                    .font(Theme.mono(8, weight: .regular))
                    .foregroundStyle(Theme.textFaint)
            }
            TickBar(fraction: min(1, Double(level) / 80), height: 6)
        }
        .hudPanel(padding: 14)
    }

    // MARK: - Radar

    private var radarBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HUDHead(title: "Perfil táctico", meta: "6 ejes · normalizado")
            VStack(spacing: 14) {
                ZStack {
                    RadarGridShape()
                        .stroke(Color.white.opacity(0.12), lineWidth: 0.8)
                    RadarShape(values: radarValues)
                        .fill(Color.white.opacity(0.1))
                    RadarShape(values: radarValues)
                        .stroke(Theme.chromeGradient, lineWidth: 1.6)
                    RadarDots(values: radarValues)
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: 218)

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                    spacing: 8
                ) {
                    legendCell("K/D", value: known ? String(format: "%.2f", kd) : "—")
                    legendCell("Daño / partida", value: known ? compact(Int(dpm.rounded())) : "—")
                    legendCell("Win rate", value: known ? String(format: "%.1f%%", winRate * 100) : "—")
                    legendCell("Supervivencia", value: known ? String(format: "%.0f%%", survival * 100) : "—")
                    legendCell("Headshot", value: known ? String(format: "%.0f%%", hsRate) : "—")
                    legendCell("Nivel", value: level > 0 ? "\(level)" : "—")
                }
            }
            .frame(maxWidth: .infinity)
            .hudPanel(padding: 16)
        }
    }

    private func legendCell(_ label: String, value: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(Theme.ice)
                .frame(width: 3, height: 3)
            VStack(alignment: .leading, spacing: 1) {
                Text(label.uppercased())
                    .font(Theme.body(7, weight: .heavy))
                    .tracking(0.8)
                    .foregroundStyle(Theme.textFaint)
                    .lineLimit(1)
                Text(value)
                    .font(Theme.mono(9, weight: .regular))
                    .foregroundStyle(Theme.text)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Career matrix

    private var matrixBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HUDHead(title: "Rendimiento", meta: known ? String(format: "%.1f%% WR", winRate * 100) : "SIN DATOS")
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                spacing: 10
            ) {
                matrixCell("Daño / partida", value: known ? compact(Int(dpm.rounded())) : "—", symbol: "target", fraction: min(1, dpm / 1500))
                matrixCell("K/D", value: known ? String(format: "%.2f", kd) : "—", symbol: "scope", fraction: lethalN)
                matrixCell("Partidas", value: compact(matches), symbol: "square.stack.3d.up", fraction: min(1, Double(matches) / 2000))
                matrixCell("Victorias", value: compact(wins), symbol: "trophy", fraction: min(1, Double(wins) / 400))
                matrixCell("Bajas", value: compact(kills), symbol: "flame", fraction: min(1, Double(kills) / 4000))
                matrixCell("Headshot", value: known ? String(format: "%.0f%%", hsRate) : "—", symbol: "dot.scope", fraction: accN)
            }
        }
    }

    private func matrixCell(_ label: String, value: String, symbol: String, fraction: Double) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.textFaint)
                Text(label.uppercased())
                    .font(Theme.body(7, weight: .heavy))
                    .tracking(0.9)
                    .foregroundStyle(Theme.textFaint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Text(value)
                .font(Theme.display(18))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            TickBar(fraction: fraction, height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

    // MARK: - Helpers

    private func rankLabel(_ tier: RankTier, points: Int) -> String {
        guard tier.id == "heroico" else { return tier.name }
        let division = points >= 6000 ? "I" : points >= 4500 ? "II" : points >= 3000 ? "III" : points >= 1500 ? "IV" : "V"
        return "\(tier.name) \(division)"
    }

    private func compact(_ value: Int) -> String {
        if value >= 1_000_000 {
            return String(format: "%.1fM", Double(value) / 1_000_000)
        }
        if value >= 10_000 {
            return String(format: "%.1fK", Double(value) / 1_000)
        }
        return value.formatted()
    }
}
