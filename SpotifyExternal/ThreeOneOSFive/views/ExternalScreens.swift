import SwiftUI
import UIKit
import Combine

// MARK: - Deck model

/// One row in the patch deck. The package name is the identity the store uses;
/// the title and placement copy are presentation only.
struct ExternalDeckOption: Identifiable {
    let projectName: String
    let title: String
    let placement: String
    let symbol: String
    let group: PatchToggleGroup?

    var id: String { projectName }

    static let aim: [ExternalDeckOption] = [
        ExternalDeckOption(projectName: "PECHO", title: "Pecho", placement: "Chest", symbol: "scope", group: .aim),
        ExternalDeckOption(projectName: "CUELLO AIM", title: "Cuello AIM", placement: "Neck", symbol: "person.fill", group: .aim),
        ExternalDeckOption(projectName: "DRAG", title: "Drag", placement: "Above head", symbol: "arrow.up.right", group: .aim),
        ExternalDeckOption(projectName: "PECHO ACTUALIZADO", title: "Pecho actualizado", placement: "Chest", symbol: "scope", group: .aim),
        ExternalDeckOption(projectName: "CUELLO OB55", title: "Cuello OB55", placement: "Neck", symbol: "person.fill", group: .aim),
        ExternalDeckOption(projectName: "PECHO SIN CABEZA", title: "Pecho sin cabeza", placement: "Headless chest", symbol: "viewfinder", group: .aim),
        ExternalDeckOption(projectName: "AVATAR TXT", title: "Avatar TXT", placement: "Avatar", symbol: "person.crop.square", group: .aim)
    ]

    static let visuals: [ExternalDeckOption] = [
        ExternalDeckOption(projectName: "HOLO AZUL", title: "Holo azul", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "HOLO BLANCO CELESTE", title: "Holo blanco celeste", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "HOLO PERSONAJE AMARILLO", title: "Holo personaje amarillo", placement: "Character shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "HOLO PERSONAJES", title: "Holo personajes", placement: "Character shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "HOLO RAIMBOW", title: "Holo raimbow", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "HOLO RAIMBOW V2", title: "Holo raimbow v2", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "HOLO VERDE", title: "Holo verde", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "By GueboXit EFECT", title: "EFECT", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "Sangrienta By GueboXit", title: "Sangrienta", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "calabaza By GueboXit2", title: "calabaza", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "Smoke Nebula", title: "Smoke Nebula", placement: "Weapon shader", symbol: "sparkles", group: .location),
        ExternalDeckOption(projectName: "CARABELA By GueboXit", title: "CARABELA", placement: "Weapon shader", symbol: "sparkles", group: .location)
    ]

    static let antenna: [ExternalDeckOption] = [
        ExternalDeckOption(projectName: "CUELLO BALAS MAGICAS", title: "Cuello balas magicas", placement: "Neck / antenna", symbol: "bolt.fill", group: .antena)
    ]

    static var all: [ExternalDeckOption] { aim + visuals + antenna }

    static func options(for tab: ExternalDeckTab) -> [ExternalDeckOption] {
        switch tab {
        case .loadout: return aim
        case .visuals: return visuals
        case .antena: return antenna
        }
    }
}

enum ExternalDeckTab: String, CaseIterable, Identifiable {
    case loadout
    case visuals
    case antena

    var id: String { rawValue }

    var title: String {
        switch self {
        case .loadout: return "Loadout"
        case .visuals: return "Visuals"
        case .antena: return "Antenna"
        }
    }

    var symbol: String {
        switch self {
        case .loadout: return "scope"
        case .visuals: return "sparkles"
        case .antena: return "bolt.fill"
        }
    }
}

// MARK: - Shared chrome

private struct ExternalWordmark: View {
    var trailing: AnyView?
    var showsName: Bool = true

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            ExternalMark(size: 34)
            if showsName {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ExternalConfig.brandName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(AppPalette.textPrimary)
                    Text("by \(ExternalConfig.developerName)")
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(AppPalette.textTertiary)
                }
            }
            Spacer(minLength: 0)
            if let trailing {
                trailing
            }
        }
    }
}

private struct ExternalScreenTitle: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 34, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(AppPalette.textPrimary)
            Text(subtitle)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(AppPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ExternalToolbarButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(AppPalette.textPrimary)
                .frame(width: 38, height: 38)
                .background(AppPalette.raised, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(AppPressButtonStyle())
        .accessibilityLabel(label)
    }
}

private struct ExternalCapsule: View {
    let text: String
    var tint: Color = AppPalette.brand
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .tracking(0.7)
            .foregroundStyle(filled ? Color.black : tint)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background {
                if filled {
                    Capsule().fill(tint)
                } else {
                    Capsule().strokeBorder(tint.opacity(0.35), lineWidth: 1)
                }
            }
    }
}

private struct ExternalListRow<Accessory: View>: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color
    let accessory: Accessory

    init(
        symbol: String,
        title: String,
        detail: String,
        tint: Color,
        @ViewBuilder accessory: () -> Accessory
    ) {
        self.symbol = symbol
        self.title = title
        self.detail = detail
        self.tint = tint
        self.accessory = accessory()
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(AppPalette.textPrimary)
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(AppPalette.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)
            accessory
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 58)
    }
}

// MARK: - Home

struct ExternalHomeView: View {
    @EnvironmentObject private var appState: AppState
    @EnvironmentObject private var patchStore: PatchProjectStore
    @Environment(\.appLanguage) private var language
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase

    var onOpenPatches: () -> Void = {}
    var onOpenLogs: () -> Void = {}
    var onOpenSettings: () -> Void = {}

    @AppStorage("hero_character_model") private var heroRaw = HeroCharacterModel.rouk.rawValue
    @AppStorage(PlayerRosterStore.selectedUIDKey) private var selectedPlayerUID = ""
    @State private var playerOutfit: WornOutfit?
    @State private var playerOutfitURL: URL?
    @State private var playerOutfitNickname: String?
    @State private var playerOutfitLoading = false
    @State private var playerOutfitFailed = false
    @State private var playerOutfitToken = UUID()

    private var hero: HeroCharacterModel {
        HeroCharacterModel(rawValue: heroRaw) ?? .rouk
    }

    private var heroBinding: Binding<HeroCharacterModel> {
        Binding(
            get: { HeroCharacterModel(rawValue: heroRaw) ?? .rouk },
            set: { heroRaw = $0.rawValue }
        )
    }

    private var appliedCount: Int {
        ExternalDeckOption.all.reduce(into: 0) { count, option in
            if let item = item(named: option.projectName), isApplied(item) {
                count += 1
            }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppPremiumBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        ExternalWordmark(trailing: AnyView(
                            HStack(spacing: 8) {
                                ExternalToolbarButton(
                                    symbol: "text.alignleft",
                                    label: language.text("accessibility.open_logs"),
                                    action: onOpenLogs
                                )
                                ExternalToolbarButton(
                                    symbol: "gearshape",
                                    label: language.text("accessibility.open_settings"),
                                    action: onOpenSettings
                                )
                            }
                        ), showsName: false)
                        .appCinematicReveal(delay: 0.02)

                        ExternalScreenTitle(
                            title: ExternalConfig.brandName,
                            subtitle: "\(ExternalConfig.targetName) patch suite for this iPhone."
                        )
                        .appCinematicReveal(delay: 0.05)

                        heroStage
                            .appCinematicReveal(delay: 0.09)

                        appliedStrip
                            .appCinematicReveal(delay: 0.12)

                        PlayerOutfitLookupCard(
                            isOutfitLoading: playerOutfitLoading,
                            outfitFailed: playerOutfitFailed,
                            onRefreshClothes: refreshPlayerOutfitClothes
                        )
                            .appCinematicReveal(delay: 0.14)

                        deckCard
                            .appCinematicReveal(delay: 0.18)

                        CharacterCarousel(selection: heroBinding)
                            .appCinematicReveal(delay: 0.20)

                        deviceCard
                            .appCinematicReveal(delay: 0.24)

                        Text("\(ExternalConfig.brandName) · developed by \(ExternalConfig.developerName)")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(AppPalette.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: horizontalSizeClass == .compact ? .infinity : 860)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 34)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .tint(AppTheme.accent)
        }
        .task {
            patchStore.installFeedResourcesIfNeeded()
            patchStore.reload()
        }
        .onAppear {
            syncPlayerOutfit()
        }
        .onChange(of: selectedPlayerUID) { _ in
            syncPlayerOutfit()
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                syncPlayerOutfit()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .playerIntelRosterDidChange)) { _ in
            syncPlayerOutfit()
        }
        .alert(item: $patchStore.alert) { alert in
            Alert(
                title: Text(language.text(alert.titleKey)),
                message: Text(alert.message(language: language)),
                dismissButton: .default(Text(language.text("common.ok")))
            )
        }
    }

    // MARK: Stage

    private var heroStage: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.10, blue: 0.08),
                    AppPalette.surface
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [AppPalette.brand.opacity(0.26), .clear],
                center: .init(x: 0.50, y: 0.40),
                startRadius: 12,
                endRadius: 210
            )

            CharacterStageView(
                model: hero,
                reduceMotion: reduceMotion,
                isActive: true,
                outfit: playerOutfit,
                onOutfitFailure: playerOutfitDidFail
            )
            .accessibilityLabel(
                playerOutfitNickname.map { "\($0) 3D outfit" } ?? "\(hero.displayName) 3D model"
            )

            if playerOutfit == nil {
                GeometryReader { proxy in
                    let w = proxy.size.width
                    let h = proxy.size.height
                    stageNode("DRAG", x: w * 0.50, y: h * 0.14)
                    stageNode("CUELLO AIM", x: w * 0.20, y: h * 0.43)
                    stageNode("CUELLO BALAS MAGICAS", x: w * 0.80, y: h * 0.54)
                    stageNode("PECHO", x: w * 0.22, y: h * 0.76)
                }
            }

            VStack {
                Spacer()
                HStack {
                    ExternalCapsule(
                        text: playerOutfit != nil || playerOutfitLoading ? "PLAYER OUTFIT" : "LIVE 3D",
                        filled: true
                    )
                    Spacer()
                    if playerOutfitLoading {
                        HStack(spacing: 5) {
                            ProgressView()
                                .controlSize(.mini)
                                .tint(AppPalette.brand)
                            Text("LOADING OUTFIT")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(AppPalette.textSecondary)
                        }
                    } else if playerOutfitFailed {
                        Button {
                            AppHaptics.tap()
                            refreshPlayerOutfitClothes()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .semibold))
                                Text("RETRY OUTFIT")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundStyle(AppPalette.amber)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Retry loading player outfit")
                    } else {
                        Text(playerOutfitNickname ?? hero.displayName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(AppPalette.textSecondary)
                            .lineLimit(1)
                    }
                }
                .padding(14)
            }
        }
        .frame(height: horizontalSizeClass == .compact ? 430 : 500)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(AppPalette.hairline.opacity(0.9), lineWidth: 0.5)
        }
    }

    @ViewBuilder
    private func stageNode(_ projectName: String, x: CGFloat, y: CGFloat) -> some View {
        if let option = ExternalDeckOption.all.first(where: { $0.projectName == projectName }),
           let item = item(named: option.projectName) {
            let active = isApplied(item)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .top, spacing: 5) {
                    Circle()
                        .fill(active ? AppPalette.brand : AppPalette.textTertiary)
                        .frame(width: 6, height: 6)
                        .padding(.top, 3)
                    Text(option.title.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.6)
                        .foregroundStyle(AppPalette.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PatchApplyButton(
                    isOn: active,
                    isBusy: patchStore.isBusy,
                    compact: true
                ) {
                    apply(option, item: item, active: active)
                }
            }
            .padding(9)
            .frame(width: option.projectName == "CUELLO BALAS MAGICAS" ? 126 : 116, alignment: .leading)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .background(AppPalette.canvas.opacity(0.56), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(active ? AppPalette.brand.opacity(0.55) : Color.white.opacity(0.10), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.45), radius: 14, y: 8)
            .position(x: x, y: y)
        }
    }

    // MARK: Player outfit

    /// Keeps Home on the same assembled GLB the player lookup card selects.
    /// Roster saves and the shared UID default drive it; no polling.
    private func syncPlayerOutfit(force: Bool = false) {
        guard let selection = PlayerRosterStore.selectedOutfit() else {
            playerOutfitToken = UUID()
            playerOutfit = nil
            playerOutfitURL = nil
            playerOutfitNickname = nil
            playerOutfitLoading = false
            playerOutfitFailed = false
            return
        }

        playerOutfitNickname = selection.nickname
        if !force, playerOutfitURL == selection.outfitURL {
            if playerOutfit != nil || playerOutfitLoading || playerOutfitFailed { return }
        }

        let token = UUID()
        playerOutfitToken = token
        playerOutfitURL = selection.outfitURL
        playerOutfit = nil
        playerOutfitFailed = false
        playerOutfitLoading = true
        Task {
            await loadPlayerOutfit(selection.outfitURL, token: token)
        }
    }

    @MainActor
    private func loadPlayerOutfit(_ url: URL, token: UUID) async {
        do {
            let file = try await GarmentDownloader.shared.downloadOutfit(from: url)
            guard playerOutfitToken == token else { return }
            playerOutfitLoading = false
            playerOutfit = WornOutfit(id: file.lastPathComponent, url: file)
        } catch is CancellationError {
            guard playerOutfitToken == token else { return }
            playerOutfitLoading = false
        } catch {
            guard playerOutfitToken == token else { return }
            playerOutfitLoading = false
            playerOutfitFailed = true
        }
    }

    /// "Refresh clothes": drop the on-disk GLB for both the outfit currently on
    /// stage and the freshly looked-up URL, then force a clean download.
    private func refreshPlayerOutfitClothes() {
        if let current = playerOutfitURL {
            GarmentStore.removeCachedOutfit(for: current)
        }
        if let selected = PlayerRosterStore.selectedOutfit()?.outfitURL {
            GarmentStore.removeCachedOutfit(for: selected)
        }
        syncPlayerOutfit(force: true)
    }

    /// SceneKit rejected the cached GLB: drop it so Retry downloads a fresh
    /// merge, and let the bundled hero take the stage until then.
    private func playerOutfitDidFail() {
        if let url = playerOutfitURL {
            GarmentStore.removeCachedOutfit(for: url)
        }
        playerOutfitLoading = false
        playerOutfit = nil
        playerOutfitFailed = true
    }

    // MARK: Applied strip

    private var appliedStrip: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("ON THIS DEVICE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(AppPalette.textTertiary)
                Spacer()
                Text("\(appliedCount) of \(ExternalDeckOption.all.count)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(AppPalette.textSecondary)
                    .monospacedDigit()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ExternalDeckOption.all) { option in
                        if let item = item(named: option.projectName), isApplied(item) {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(AppPalette.brand)
                                    .frame(width: 5, height: 5)
                                Text(option.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(AppPalette.textPrimary)
                            }
                            .padding(.horizontal, 11)
                            .frame(height: 30)
                            .background(AppPalette.raised, in: Capsule())
                        }
                    }

                    if appliedCount == 0 {
                        Text("Nothing applied yet")
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(AppPalette.textTertiary)
                            .padding(.horizontal, 11)
                            .frame(height: 30)
                            .background(AppPalette.raised, in: Capsule())
                    }
                }
            }
        }
    }

    // MARK: Deck

    private var deckCard: some View {
        VStack(spacing: 0) {
            Button(action: onOpenPatches) {
                ExternalListRow(
                    symbol: "square.stack.3d.up.fill",
                    title: "Patch deck",
                    detail: "\(ExternalDeckOption.all.count) packages · Free Fire TH",
                    tint: AppPalette.brand
                ) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(AppPalette.textTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Divider().overlay(AppPalette.hairline.opacity(0.8))

            ExternalListRow(
                symbol: appState.isSupported ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
                title: "Compatibility",
                detail: appState.isSupported ? "Chain ready on this build" : "Unverified iOS build",
                tint: appState.isSupported ? AppPalette.brand : AppPalette.amber
            ) {
                ExternalCapsule(
                    text: appState.isSupported ? "READY" : "CHECK",
                    tint: appState.isSupported ? AppPalette.brand : AppPalette.amber
                )
            }

            Divider().overlay(AppPalette.hairline.opacity(0.8))

            ExternalListRow(
                symbol: "thermometer.medium",
                title: "Thermal",
                detail: appState.thermalStateLabel,
                tint: thermalTint
            ) {
                Text("iOS \(AppInfo.osVersion)")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(AppPalette.textSecondary)
            }
        }
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(AppPalette.hairline.opacity(0.8), lineWidth: 0.5)
        }
    }

    private var thermalTint: Color {
        switch appState.thermalStateLabel {
        case "Nominal": return AppPalette.brand
        case "Fair": return AppPalette.amber
        case "Serious", "Critical": return AppPalette.coral
        default: return AppPalette.textTertiary
        }
    }

    // MARK: Device

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("THIS IPHONE")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(AppPalette.textTertiary)

            HStack(spacing: 10) {
                miniMetric("iOS", AppInfo.osVersion, caption: AppInfo.osBuild)
                miniMetric("Model", AppInfo.displayMachineName, caption: "Apple silicon")
                miniMetric(
                    "Chain",
                    ExploitSupportPolicy.backendName(
                        major: AppInfo.versionTuple.major,
                        minor: AppInfo.versionTuple.minor,
                        patch: AppInfo.versionTuple.patch
                    ).uppercased(),
                    caption: appState.isSupported ? "Compiled" : "Unknown"
                )
            }
        }
        .padding(16)
        .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(AppPalette.hairline.opacity(0.8), lineWidth: 0.5)
        }
    }

    private func miniMetric(_ label: String, _ value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(AppPalette.textTertiary)
            Text(value)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(AppPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(.system(size: 10, weight: .regular))
                .foregroundStyle(AppPalette.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Store

    private func item(named projectName: String) -> PatchLibraryItem? {
        let matches = patchStore.items.filter { item in
            let actual = item.project?.name
                ?? item.packageURL.deletingPathExtension().lastPathComponent
            return actual.caseInsensitiveCompare(projectName) == .orderedSame
        }
        return matches.count == 1 ? matches.first : nil
    }

    private func isApplied(_ item: PatchLibraryItem) -> Bool {
        DevicePatchService.latestReceipt(projectID: item.id) != nil
    }

    private func apply(_ option: ExternalDeckOption, item: PatchLibraryItem, active: Bool) {
        patchStore.setEnabled(
            !active,
            for: item,
            group: option.group,
            onSuccess: { state in PatchAudioFeedback.play(enabled: state) }
        )
    }
}

// MARK: - Patches

struct ExternalPatchesView: View {
    @EnvironmentObject private var patchStore: PatchProjectStore
    @EnvironmentObject private var appState: AppState
    @Environment(\.appLanguage) private var language
    @Environment(\.appReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var onOpenLogs: () -> Void = {}
    var onOpenSettings: () -> Void = {}

    @State private var tab: ExternalDeckTab = .loadout
    @State private var selected: String = "PECHO"
    @AppStorage("patch_character_model") private var heroRaw = HeroCharacterModel.rouk.rawValue

    private var hero: HeroCharacterModel {
        HeroCharacterModel(rawValue: heroRaw) ?? .rouk
    }

    private var options: [ExternalDeckOption] {
        ExternalDeckOption.options(for: tab)
    }

    private var selectedOption: ExternalDeckOption? {
        options.first(where: { $0.projectName == selected }) ?? options.first
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppPremiumBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ExternalWordmark(trailing: AnyView(
                            HStack(spacing: 8) {
                                ExternalToolbarButton(
                                    symbol: "text.alignleft",
                                    label: language.text("accessibility.open_logs"),
                                    action: onOpenLogs
                                )
                                ExternalToolbarButton(
                                    symbol: "gearshape",
                                    label: language.text("accessibility.open_settings"),
                                    action: onOpenSettings
                                )
                            }
                        ))
                        .appCinematicReveal(delay: 0.02)

                        ExternalScreenTitle(
                            title: "Patches",
                            subtitle: "\(ExternalConfig.targetName) · \(appliedCount) of \(ExternalDeckOption.all.count) applied"
                        )
                        .appCinematicReveal(delay: 0.05)

                        tabBar
                            .appCinematicReveal(delay: 0.08)

                        bodyMap
                            .appCinematicReveal(delay: 0.11)

                        selectedPanel
                            .appCinematicReveal(delay: 0.14)

                        moduleList
                            .appCinematicReveal(delay: 0.18)

                        Text("Applying a second patch in the same group restores the first. The game is closed while the container is written.")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(AppPalette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 2)
                    }
                    .frame(maxWidth: horizontalSizeClass == .compact ? .infinity : 860)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 34)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .tint(AppTheme.accent)
        }
        .task {
            patchStore.installFeedResourcesIfNeeded()
            patchStore.reload()
        }
        .onChange(of: tab) { newTab in
            if let first = ExternalDeckOption.options(for: newTab).first {
                selected = first.projectName
            }
        }
        .alert(item: $patchStore.alert) { alert in
            Alert(
                title: Text(language.text(alert.titleKey)),
                message: Text(alert.message(language: language)),
                dismissButton: .default(Text(language.text("common.ok")))
            )
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(ExternalDeckTab.allCases) { item in
                Button {
                    AppHaptics.select()
                    withAnimation(AppMotion.surface) { tab = item }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 12, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(tab == item ? Color.black : AppPalette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 34)
                    .background {
                        if tab == item {
                            Capsule().fill(AppPalette.brand)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(AppPalette.raised, in: Capsule())
    }

    private var bodyMap: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.10, blue: 0.08),
                    AppPalette.surface
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            RadialGradient(
                colors: [AppPalette.brand.opacity(0.20), .clear],
                center: .init(x: 0.5, y: 0.42),
                startRadius: 10,
                endRadius: 180
            )

            CharacterStageView(
                model: hero,
                reduceMotion: reduceMotion,
                isActive: true
            )

            VStack {
                HStack {
                    ExternalCapsule(text: tab.title.uppercased(), filled: true)
                    Spacer()
                    Button {
                        withAnimation(AppMotion.surface) {
                            heroRaw = hero == .rouk ? HeroCharacterModel.sakura.rawValue : HeroCharacterModel.rouk.rawValue
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 11, weight: .semibold))
                            Text(hero.shortName)
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundStyle(AppPalette.textSecondary)
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(AppPalette.canvas.opacity(0.6), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
                Spacer()
            }
        }
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(AppPalette.hairline.opacity(0.9), lineWidth: 0.5)
        }
    }

    @ViewBuilder
    private var selectedPanel: some View {
        if let option = selectedOption, let item = item(named: option.projectName) {
            let active = isApplied(item)
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: option.symbol)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(AppPalette.brand)
                        .frame(width: 42, height: 42)
                        .background(AppPalette.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(option.title)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(AppPalette.textPrimary)
                        Text(option.placement)
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(AppPalette.textSecondary)
                    }

                    Spacer(minLength: 6)

                    if active {
                        ExternalCapsule(text: "APPLIED")
                    }
                }

                Text(description(for: option))
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(AppPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                PatchApplyButton(
                    isOn: active,
                    isBusy: patchStore.isBusy,
                    compact: false
                ) {
                    patchStore.setEnabled(
                        !active,
                        for: item,
                        group: option.group,
                        onSuccess: { state in PatchAudioFeedback.play(enabled: state) }
                    )
                }
                .frame(maxWidth: .infinity)
            }
            .padding(16)
            .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        active ? AppPalette.brand.opacity(0.55) : AppPalette.hairline.opacity(0.8),
                        lineWidth: active ? 1.2 : 0.5
                    )
            }
        }
    }

    private var moduleList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(tab.title.uppercased())
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(AppPalette.textTertiary)
                Spacer()
                Text("\(options.count) packages")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(AppPalette.textTertiary)
            }

            VStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    if let item = item(named: option.projectName) {
                        moduleRow(option, item: item)
                        if index < options.count - 1 {
                            Divider()
                                .overlay(AppPalette.hairline.opacity(0.7))
                                .padding(.leading, 60)
                        }
                    }
                }
            }
            .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(AppPalette.hairline.opacity(0.8), lineWidth: 0.5)
            }
        }
    }

    private func moduleRow(_ option: ExternalDeckOption, item: PatchLibraryItem) -> some View {
        let active = isApplied(item)
        return Button {
            AppHaptics.select()
            withAnimation(AppMotion.tile) { selected = option.projectName }
        } label: {
            ExternalListRow(
                symbol: option.symbol,
                title: option.title,
                detail: option.placement,
                tint: active ? AppPalette.brand : AppPalette.textSecondary
            ) {
                PatchApplyButton(
                    isOn: active,
                    isBusy: patchStore.isBusy,
                    compact: true
                ) {
                    patchStore.setEnabled(
                        !active,
                        for: item,
                        group: option.group,
                        onSuccess: { state in PatchAudioFeedback.play(enabled: state) }
                    )
                }
            }
            .background(selected == option.projectName ? AppPalette.raised.opacity(0.55) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var appliedCount: Int {
        ExternalDeckOption.all.reduce(into: 0) { count, option in
            if let item = item(named: option.projectName), isApplied(item) {
                count += 1
            }
        }
    }

    private func description(for option: ExternalDeckOption) -> String {
        switch option.group {
        case .some(.aim):
            return "Writes the aim assetindexer bundle into the Free Fire TH container. Restore returns the original file."
        case .some(.antena):
            return "Antenna-class neck patch. Shares the assetindexer target with aim packages, so only one can be applied at a time."
        case .some(.location):
            return "Shader swap for the chosen model. Lives outside the aim group and can stay applied alongside a loadout patch."
        case .none:
            return "Bundled package. Apply writes the payload into the target container."
        }
    }

    private func item(named projectName: String) -> PatchLibraryItem? {
        let matches = patchStore.items.filter { item in
            let actual = item.project?.name
                ?? item.packageURL.deletingPathExtension().lastPathComponent
            return actual.caseInsensitiveCompare(projectName) == .orderedSame
        }
        return matches.count == 1 ? matches.first : nil
    }

    private func isApplied(_ item: PatchLibraryItem) -> Bool {
        DevicePatchService.latestReceipt(projectID: item.id) != nil
    }
}

// MARK: - Status

struct ExternalStatusView: View {
    @EnvironmentObject private var appState: AppState

    private struct Backend: Identifiable {
        let id: String
        let title: String
        let range: String
        let detail: String
        let symbols: String
        let tint: Color
    }

    private let backends: [Backend] = [
        Backend(
            id: "kernel",
            title: "Kernel read / write",
            range: "iOS 17.0 – 18.7.1",
            detail: "kexploit establishes kernel read/write, the sandbox escape patches the credential, then the app writes the game container directly.",
            symbols: "kexploit_opa334.m · offsets.m · krw.m · sandbox_escape.m",
            tint: AppPalette.brand
        ),
        Backend(
            id: "bad_query",
            title: "Bad query",
            range: "iOS 26.0 – 26.6.x",
            detail: "Grant-based container access. Verified across the whole 26.6 line, including builds the older range stopped short of.",
            symbols: "bad_query.c · mcm_bridge.m",
            tint: AppPalette.blue
        ),
        Backend(
            id: "worse_query",
            title: "Worse query",
            range: "iOS 26.7 – 26.7.3 · 27.0 – 27.3",
            detail: "Local-only path for the 26.7 and 27 lines. Requires the App Group entitlement and a Caches recovery pass before the container probe.",
            symbols: "worse_query.m · sandbox_escape.m",
            tint: AppPalette.amber
        ),
        Backend(
            id: "tunnel",
            title: "Pairing tunnel",
            range: "iOS 18.7.2 +",
            detail: "Build-agnostic Airlift path over lockdownd and AirTraffic using the pairing record. No kernel offsets involved.",
            symbols: "PairingController.swift · PairingTunnelService.swift · GrappaHelper.m",
            tint: AppPalette.coral
        )
    ]

    private var version: OperatingSystemVersion {
        ProcessInfo.processInfo.operatingSystemVersion
    }

    private var backendName: String {
        ExploitSupportPolicy.backendName(
            major: version.majorVersion,
            minor: version.minorVersion,
            patch: version.patchVersion
        )
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppPremiumBackdrop()
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        ExternalWordmark(trailing: nil)
                            .appCinematicReveal(delay: 0.02)

                        ExternalScreenTitle(
                            title: "Status",
                            subtitle: "Access chain, verified builds and the state of this iPhone."
                        )
                        .appCinematicReveal(delay: 0.05)

                        heroCard
                            .appCinematicReveal(delay: 0.09)

                        backendList
                            .appCinematicReveal(delay: 0.13)

                        verifiedBuilds
                            .appCinematicReveal(delay: 0.18)

                        Text("The runtime selects a chain at launch. Unsupported builds stop here instead of guessing offsets.")
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(AppPalette.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 2)
                    }
                    .frame(maxWidth: 860)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 34)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .tint(AppTheme.accent)
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill((appState.isSupported ? AppPalette.brand : AppPalette.amber).opacity(0.14))
                    Circle()
                        .strokeBorder(
                            (appState.isSupported ? AppPalette.brand : AppPalette.amber).opacity(0.5),
                            lineWidth: 1
                        )
                    Image(systemName: appState.isSupported ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(appState.isSupported ? AppPalette.brand : AppPalette.amber)
                }
                .frame(width: 54, height: 54)

                VStack(alignment: .leading, spacing: 3) {
                    Text(appState.isSupported ? "Chain ready" : "Build unverified")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(AppPalette.textPrimary)
                    Text("\(AppInfo.displayMachineName) · iOS \(AppInfo.osVersion) (\(AppInfo.osBuild))")
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(AppPalette.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }

                Spacer(minLength: 6)
                ExternalCapsule(
                    text: backendName.uppercased().replacingOccurrences(of: "_", with: " "),
                    tint: appState.isSupported ? AppPalette.brand : AppPalette.amber
                )
            }

            HStack(spacing: 8) {
                metric("Backend", backendName.uppercased().replacingOccurrences(of: "_", with: " "))
                metric("Verified", "\(ExploitSupportPolicy.verifiedVersions.count) versions")
                metric("Thermal", appState.thermalStateLabel)
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(red: 0.07, green: 0.12, blue: 0.09), AppPalette.surface],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 24, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    (appState.isSupported ? AppPalette.brand : AppPalette.amber).opacity(0.30),
                    lineWidth: 0.8
                )
        }
    }

    private func metric(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased())
                .font(.system(size: 9, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(AppPalette.textTertiary)
            Text(value)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(AppPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var backendList: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("BACKENDS IN THIS BUILD")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(AppPalette.textTertiary)
                Spacer()
                Text("\(backends.count) compiled")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(AppPalette.textTertiary)
            }

            ForEach(backends) { backend in
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(backend.tint)
                            .frame(width: 7, height: 7)
                        Text(backend.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(AppPalette.textPrimary)
                        Spacer(minLength: 6)
                        Text(backend.range)
                            .font(.system(size: 11, weight: .regular))
                            .foregroundStyle(AppPalette.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    Text(backend.detail)
                        .font(.system(size: 12, weight: .regular))
                        .foregroundStyle(AppPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(backend.symbols)
                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                        .foregroundStyle(AppPalette.textTertiary)
                        .lineLimit(2)
                }
                .padding(14)
                .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(
                            backend.id == backendName ? backend.tint.opacity(0.55) : AppPalette.hairline.opacity(0.8),
                            lineWidth: backend.id == backendName ? 1.2 : 0.5
                        )
                }
            }
        }
    }

    private var verifiedBuilds: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("VERIFIED BUILDS")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(AppPalette.textTertiary)
                Spacer()
                Text("\(ExploitSupportPolicy.verifiedVersions.count) versions")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(AppPalette.textTertiary)
            }

            VStack(spacing: 10) {
                ForEach(ExploitSupportPolicy.supportedMajorVersions, id: \.self) { major in
                    let versions = ExploitSupportPolicy.verifiedVersions.filter { $0.major == major }
                    if !versions.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Text("iOS \(major)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(AppPalette.textPrimary)
                                .frame(width: 50, alignment: .leading)
                            LazyVGrid(
                                columns: [GridItem(.adaptive(minimum: 62), spacing: 5)],
                                alignment: .leading,
                                spacing: 5
                            ) {
                                ForEach(versions) { version in
                                    Text(version.version)
                                        .font(.system(size: 10, weight: .regular, design: .monospaced))
                                        .foregroundStyle(AppPalette.textSecondary)
                                        .frame(maxWidth: .infinity, minHeight: 22)
                                        .background(AppPalette.raised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                            }
                        }
                    }
                }
            }
            .padding(14)
            .background(AppPalette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(AppPalette.hairline.opacity(0.8), lineWidth: 0.5)
            }
        }
    }
}
