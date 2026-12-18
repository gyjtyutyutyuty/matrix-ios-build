import SwiftUI
import UIKit

/// Free Fire player intel: any numeric UID resolves without picking a region,
/// then the equipped items and the single assembled outfit GLB load from the
/// player-intel edge. The same outfit is worn by Home.
struct PlayerIntelView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var searchFocused: Bool
    @State private var query = ""

    private var profile: PlayerIntelProfile? { state.playerIntel?.profile }
    private var items: [PlayerOutfitItem] { state.playerIntel?.items ?? [] }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var queryIsValid: Bool {
        (5...15).contains(trimmedQuery.count)
            && trimmedQuery.allSatisfy { $0.isASCII && $0.isNumber }
    }

    var body: some View {
        ScreenScroll(topPadding: 8) {
            header
            HUDStrip(left: "Free Fire · Intel", right: "OUTFIT 3D · EDGE")
            searchCard
            if let error = state.playerIntelError {
                errorNotice(error)
            }
            content
            footer
        }
        .scrollDismissesKeyboard(.interactively)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await state.watchPlayerIntel()
        }
    }

    // MARK: - Header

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
            .accessibilityLabel("Volver al inicio")

            VStack(alignment: .leading, spacing: 1) {
                Text("JUGADOR")
                    .font(Theme.mono(8, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(Theme.textFaint)
                Text("Intel 3D")
                    .font(Theme.display(24))
                    .foregroundStyle(Theme.text)
            }

            Spacer()
            Pill(text: "En vivo", tint: Theme.ice)
        }
    }

    // MARK: - Search

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("UID DE FREE FIRE")
                .font(Theme.body(9, weight: .heavy))
                .tracking(1.6)
                .foregroundStyle(Theme.textMuted)

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "number")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.textFaint)
                        .accessibilityHidden(true)

                    TextField("UID de 5 a 15 dígitos", text: $query)
                        .font(Theme.mono(13))
                        .keyboardType(.numberPad)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(Theme.text)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .onSubmit(search)
                        .onChange(of: query) { _, value in
                            let digits = String(value.filter { $0.isASCII && $0.isNumber }.prefix(15))
                            if digits != value { query = digits }
                        }
                        .accessibilityLabel("UID de Free Fire")

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Theme.textFaint)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Limpiar UID")
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 48)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.32))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(Theme.stroke, lineWidth: 1)
                        )
                )

                Button(action: search) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.onChrome)
                        .frame(width: 48, height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Theme.iceGradient)
                        )
                }
                .buttonStyle(PressStyle())
                .disabled(!queryIsValid)
                .opacity(queryIsValid ? 1 : 0.4)
                .accessibilityLabel("Consultar jugador")
            }

            Text("La región se detecta automáticamente. El outfit se ensambla en el servidor y se descarga como un solo GLB.")
                .font(Theme.body(10))
                .foregroundStyle(Theme.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .nxCard(padding: 14)
    }

    private func search() {
        guard queryIsValid else {
            Haptics.error()
            return
        }
        searchFocused = false
        Haptics.tap()
        Task { await state.lookupPlayer(uid: trimmedQuery) }
    }

    // MARK: - Notice

    private func errorNotice(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.danger)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("NO SE PUDO ACTUALIZAR")
                    .font(Theme.mono(7.5, weight: .bold))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textMuted)
                Text(message)
                    .font(Theme.body(11))
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            Button {
                Haptics.tap()
                Task { await state.refreshPlayerIntel(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Theme.text)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.surface))
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel("Reintentar consulta")
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 1)
                )
        )
    }

    // MARK: - Content

    @ViewBuilder
    private var content: some View {
        if let profile {
            profileCard(profile)
            outfitSection(profile)
            if !items.isEmpty {
                wardrobeSection
            }
        } else if state.playerIntelLoading {
            loadingCard
        } else {
            emptyCard
        }
    }

    private func profileCard(_ profile: PlayerIntelProfile) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                avatar(profile, size: 68)

                VStack(alignment: .leading, spacing: 5) {
                    Text(profile.nickname)
                        .font(Theme.display(21))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        metaChip(icon: "globe", text: profile.region.isEmpty ? "—" : profile.region)
                        metaChip(icon: "number", text: profile.uid)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    Haptics.tap()
                    Task { await state.refreshPlayerIntel(force: true) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surface))
                        .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("Actualizar jugador")
            }

            HStack(spacing: 8) {
                metric("Nivel", "\(profile.level)")
                metric("Likes", profile.likes.formatted())
                metric("Rango", profile.rankSummary)
            }
        }
        .nxCard(padding: 16)
    }

    @ViewBuilder
    private func avatar(_ profile: PlayerIntelProfile, size: CGFloat) -> some View {
        if let url = profile.avatarURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    avatarPlaceholder
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(Circle().stroke(Theme.strokeStrong, lineWidth: 1))
            .accessibilityHidden(true)
        } else {
            avatarPlaceholder
                .frame(width: size, height: size)
                .clipShape(Circle())
                .overlay(Circle().stroke(Theme.strokeStrong, lineWidth: 1))
                .accessibilityHidden(true)
        }
    }

    private var avatarPlaceholder: some View {
        ZStack {
            Circle().fill(Theme.surface)
            Image(systemName: "person.fill")
                .font(.system(size: 24, weight: .regular))
                .foregroundStyle(Theme.textFaint)
        }
    }

    private func metaChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 8, weight: .semibold))
            Text(text.uppercased())
                .font(Theme.mono(8, weight: .semibold))
                .tracking(0.6)
                .lineLimit(1)
        }
        .foregroundStyle(Theme.textMuted)
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().stroke(Theme.stroke, lineWidth: 0.8))
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(Theme.body(8, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(Theme.textFaint)
            Text(value.isEmpty ? "—" : value)
                .font(Theme.display(17))
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Theme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 0.8)
                )
        )
        .accessibilityElement(children: .combine)
    }

    // MARK: - Outfit

    private func outfitSection(_ profile: PlayerIntelProfile) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("OUTFIT 3D")
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(1.8)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Text(profile.outfitURL == nil ? "SIN MODELO" : "ENSAMBLADO")
                    .font(Theme.mono(7.5, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(Theme.textFaint)
            }
            PlayerOutfitStage(
                outfitURL: profile.outfitURL,
                isActive: scenePhase == .active
            )
        }
    }

    // MARK: - Wardrobe

    private var wardrobeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("ROPA EQUIPADA")
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(1.8)
                    .foregroundStyle(Theme.textMuted)
                Spacer()
                Text("\(items.count) PIEZAS")
                    .font(Theme.mono(7.5, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(Theme.textFaint)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 136), spacing: 10)],
                spacing: 10
            ) {
                ForEach(items) { item in
                    itemCard(item)
                }
            }
        }
    }

    private func itemCard(_ item: PlayerOutfitItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Theme.surface)

                itemIcon(item)
                    .padding(10)

                if item.has3D {
                    Image(systemName: "cube.fill")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(Theme.onChrome)
                        .padding(4)
                        .background(Theme.ice, in: Circle())
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
            .frame(height: 76)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(Theme.body(11, weight: .semibold))
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                Text(itemDetail(item))
                    .font(Theme.mono(7.5, weight: .medium))
                    .foregroundStyle(Theme.textFaint)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.white.opacity(0.025))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Theme.stroke, lineWidth: 0.8)
                )
        )
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func itemIcon(_ item: PlayerOutfitItem) -> some View {
        if let url = item.iconURL {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit()
                default:
                    Image(systemName: item.slot.symbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.textMuted)
                }
            }
        } else {
            Image(systemName: item.slot.symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.textMuted)
        }
    }

    private func itemDetail(_ item: PlayerOutfitItem) -> String {
        [item.slot.title, item.rarity]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    // MARK: - Empty and loading

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
                .controlSize(.small)
                .tint(Theme.ice)
            Text("Consultando Free Fire…")
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)
            Spacer(minLength: 0)
        }
        .nxCard(padding: 14)
        .accessibilityElement(children: .combine)
    }

    private var emptyCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "person.crop.rectangle")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(Theme.textMuted)
            Text("Busca un jugador")
                .font(Theme.title(16))
                .foregroundStyle(Theme.text)
            Text("Escribe su UID para ver el perfil, la ropa equipada y el modelo 3D ensamblado.")
                .font(Theme.body(11))
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .nxCard(padding: 20)
    }

    private var footer: some View {
        VStack(spacing: 4) {
            Text("UID \(state.prefs.uid) · región \(state.prefs.region.isEmpty ? "—" : state.prefs.region)")
                .font(Theme.mono(8, weight: .medium))
                .foregroundStyle(Theme.textFaint)
            Text("El modelo se arma en el servidor; las llaves del proveedor nunca salen del Worker.")
                .font(Theme.body(9))
                .foregroundStyle(Theme.textFaint)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }
}
