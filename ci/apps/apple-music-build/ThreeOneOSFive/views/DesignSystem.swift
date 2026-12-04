import SwiftUI
import UIKit
import Combine
import SceneKit
import ModelIO
import SceneKit.ModelIO

struct AppAccentOption: Identifiable {
    let id: Int
    let name: String
    let color: Color
}

enum AppTheme {
    static let accentStorageKey = "musicflow.accentIndex"
    static let defaultAccentIndex = 19

    static let palette: [AppAccentOption] = [
        .init(id: 0, name: "ICE BLUE", color: Color(red: 0.38, green: 0.72, blue: 1.00)),
        .init(id: 1, name: "ELECTRIC BLUE", color: Color(red: 0.10, green: 0.48, blue: 1.00)),
        .init(id: 2, name: "NEON CYAN", color: Color(red: 0.08, green: 0.82, blue: 0.96)),
        .init(id: 3, name: "SKY BLUE", color: Color(red: 0.30, green: 0.66, blue: 0.98)),
        .init(id: 4, name: "ROYAL BLUE", color: Color(red: 0.14, green: 0.36, blue: 1.00)),
        .init(id: 5, name: "DEEP BLUE", color: Color(red: 0.08, green: 0.20, blue: 0.78)),
        .init(id: 6, name: "LASER BLUE", color: Color(red: 0.22, green: 0.58, blue: 1.00)),
        .init(id: 7, name: "AQUA GLOW", color: Color(red: 0.06, green: 0.78, blue: 0.90)),
        .init(id: 8, name: "BLUE WHITE", color: Color(red: 0.78, green: 0.92, blue: 1.00)),
        .init(id: 9, name: "FROST", color: Color(red: 0.62, green: 0.84, blue: 0.98)),
        .init(id: 10, name: "MIDNIGHT", color: Color(red: 0.05, green: 0.10, blue: 0.25)),
        .init(id: 11, name: "NAVY", color: Color(red: 0.06, green: 0.14, blue: 0.36)),
        .init(id: 12, name: "COBALT", color: Color(red: 0.10, green: 0.28, blue: 0.70)),
        .init(id: 13, name: "SAPPHIRE", color: Color(red: 0.12, green: 0.42, blue: 0.86)),
        .init(id: 14, name: "GLACIER", color: Color(red: 0.42, green: 0.76, blue: 1.00)),
        .init(id: 15, name: "OCEAN", color: Color(red: 0.04, green: 0.50, blue: 0.78)),
        .init(id: 16, name: "SILVER BLUE", color: Color(red: 0.72, green: 0.82, blue: 0.94)),
        .init(id: 17, name: "PEARL BLUE", color: Color(red: 0.90, green: 0.96, blue: 1.00)),
        .init(id: 18, name: "STEEL BLUE", color: Color(red: 0.32, green: 0.46, blue: 0.62)),
        .init(id: 19, name: "SIGNATURE PINK", color: Color(red: 0.98, green: 0.22, blue: 0.48))
    ]

    static var accent: Color {
        let stored = UserDefaults.standard.integer(forKey: accentStorageKey)
        let index = min(max(stored, 0), palette.count - 1)
        return palette[index].color
    }

    static var selectedAccent: AppAccentOption {
        let stored = UserDefaults.standard.integer(forKey: accentStorageKey)
        let index = min(max(stored, 0), palette.count - 1)
        return palette[index]
    }

    static let pageBackground = Color(red: 0.028, green: 0.026, blue: 0.040)
    static let consoleBackground = Color(red: 0.065, green: 0.045, blue: 0.085)
    static let referenceCard = Color.white.opacity(0.085)
    static let pageInset: CGFloat = 16
    static let contentCardCornerRadius: CGFloat = 20
    static let contentCardInset: CGFloat = 16
    static let contentCardPadding: CGFloat = 16
    static let rowIconSize: CGFloat = 17
    static let rowIconFrame: CGFloat = 28
    static let fileRowIconSize: CGFloat = 17
    static let fileRowIconFrame: CGFloat = 30
    static let fileRowHeight: CGFloat = 60
    static let appIconSize: CGFloat = 32
    static let emptyIconSize: CGFloat = 30
    static let selectionIconSize: CGFloat = 18
}

/// Rounded hairline outline used by the bundled-package browser cards.
struct AppCardBorder: View {
    var body: some View {
        RoundedRectangle(
            cornerRadius: AppTheme.contentCardCornerRadius,
            style: .continuous
        )
        .strokeBorder(
            Color(uiColor: .separator).opacity(0.22),
            lineWidth: 0.5
        )
        .accessibilityHidden(true)
    }
}

struct AppRowIcon: View {
    let systemName: String
    var tint: Color = AppTheme.accent
    var symbolSize: CGFloat = AppTheme.rowIconSize
    var frameSize: CGFloat = AppTheme.rowIconFrame

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(tint.opacity(0.12))
            Image(systemName: systemName)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: frameSize, height: frameSize)
        .accessibilityHidden(true)
    }
}

struct AppSearchField: View {
    @Binding var text: String
    let prompt: String
    let clearLabel: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            TextField(prompt, text: $text)
                .font(.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(clearLabel)
            }
        }
        .padding(.horizontal, 11)
        .frame(minHeight: 36)
        .background(
            Color(uiColor: .secondarySystemFill),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
        .padding(.horizontal, AppTheme.pageInset)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct AppLogo: View {
    var size: CGFloat = 44

    var body: some View {
        Image("AppleMusicLogo")
            .resizable()
            .scaledToFill()
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .accessibilityLabel("Apple Music")
    }
}

// MARK: - Liquid Glass shell

enum GlassScreen: String, CaseIterable, Identifiable, Equatable {
    case home
    case library
    case visuals
    case access

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: return "Listen Now"
        case .library: return "Library"
        case .visuals: return "Visuals"
        case .access: return "Access"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house"
        case .library: return "square.stack"
        case .visuals: return "sparkles"
        case .access: return "person"
        }
    }
}

enum GlassPatchKind: Equatable {
    case gameplay
    case visual
}

struct GlassPatch: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let kind: GlassPatchKind
    let isOn: Bool

    var kindLabel: String {
        kind == .gameplay ? "Gameplay" : "Visual"
    }
}

struct GlassPreset: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let tint: Color
    let patches: Set<String>
}

enum GlassLibraryFilter: String, CaseIterable, Identifiable, Equatable {
    case all = "All"
    case gameplay = "Gameplay"
    case visual = "Visuals"
    case active = "Active"

    var id: String { rawValue }
}

struct AppleMusicGlassRoot: View {
    @Binding var screen: GlassScreen
    @ObservedObject var license: LicenseManager
    @Binding var licenseKeyInput: String

    let accessReady: Bool
    let deviceReady: Bool
    let busy: Bool
    let message: String
    let patches: [GlassPatch]
    let activeCount: Int

    let onToggle: (String) -> Void
    let onApplyPreset: (Set<String>) -> Void
    let onLaunch: () -> Void
    let onActivate: () -> Void
    let onClear: () -> Void

    @AppStorage(AppTheme.accentStorageKey) private var accentIndex = AppTheme.defaultAccentIndex
    @AppStorage("trystore.hapticsEnabled") private var hapticsEnabled = true
    @State private var showSettings = false
    @State private var autoRotate = true
    @State private var query = ""
    @State private var filter: GlassLibraryFilter = .all
    @State private var favorite = true
    @StateObject private var anchors = CharacterAnchors()

    private var accent: Color {
        let index = min(max(accentIndex, 0), AppTheme.palette.count - 1)
        return AppTheme.palette[index].color
    }

    private var accentName: String {
        let index = min(max(accentIndex, 0), AppTheme.palette.count - 1)
        return AppTheme.palette[index].name.capitalized
    }

    private var activePatchPercent: Int {
        min(100, Int((Double(activeCount) / 4.0) * 100.0))
    }

    private var presets: [GlassPreset] {
        [
            GlassPreset(
                id: "aim",
                title: "Aim Kit",
                detail: "Drag + Chest",
                icon: "arrow.up.left.and.arrow.down.right",
                tint: .orange,
                patches: ["drag", "chest"]
            ),
            GlassPreset(
                id: "neck",
                title: "Neck Focus",
                detail: "Chest + Neck",
                icon: "scope",
                tint: .cyan,
                patches: ["chest", "neck"]
            )
        ]
    }

    private func presetIsActive(_ preset: GlassPreset) -> Bool {
        activeCount == preset.patches.count && preset.patches.allSatisfy { isOn($0) }
    }

    private var filteredPatches: [GlassPatch] {
        var result = patches
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(trimmed)
                    || $0.subtitle.localizedCaseInsensitiveContains(trimmed)
            }
        }
        switch filter {
        case .all:
            break
        case .gameplay:
            result = result.filter { $0.kind == .gameplay }
        case .visual:
            result = result.filter { $0.kind == .visual }
        case .active:
            result = result.filter { $0.isOn }
        }
        return result
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            GlassAurora(accent: accent)
                .ignoresSafeArea()

            activeScreen

            glassTabBar
                .padding(.horizontal, 18)
                .padding(.bottom, 6)
        }
        .preferredColorScheme(.dark)
        .animation(.easeInOut(duration: 0.24), value: screen)
        .sheet(isPresented: $showSettings) {
            GlassSettingsSheet(
                autoRotate: $autoRotate,
                accentIndex: $accentIndex,
                hapticsEnabled: $hapticsEnabled
            )
        }
    }

    @ViewBuilder
    private var activeScreen: some View {
        switch screen {
        case .home:
            homeScreen
        case .library:
            libraryScreen
        case .visuals:
            visualsScreen
        case .access:
            accessScreen
        }
    }

    private var glassTabBar: some View {
        HStack(spacing: 4) {
            ForEach(GlassScreen.allCases) { item in
                Button {
                    withAnimation(.easeOut(duration: 0.22)) {
                        screen = item
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 19, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 8, weight: .semibold))
                    }
                    .foregroundStyle(screen == item ? Color.white : Color.white.opacity(0.42))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if screen == item {
                            RoundedRectangle(cornerRadius: 26, style: .continuous)
                                .fill(Color.white.opacity(0.11))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                                }
                                .overlay(alignment: .bottom) {
                                    Circle()
                                        .fill(accent)
                                        .frame(width: 4, height: 4)
                                        .offset(y: -5)
                                }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .background {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .fill(Color(red: 0.075, green: 0.075, blue: 0.09).opacity(0.52))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(Color.white.opacity(0.15), lineWidth: 0.5)
        }
        .shadow(color: .black.opacity(0.55), radius: 24, x: 0, y: 14)
    }

    private func brandMark(_ label: String) -> some View {
        HStack(spacing: 8) {
            Image("AppleMusicLogo")
                .resizable()
                .scaledToFill()
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                }
                .shadow(color: accent.opacity(0.35), radius: 8, x: 0, y: 4)
            Text(label)
                .font(.system(size: 10, weight: .heavy))
                .tracking(1.4)
                .foregroundStyle(Color.white.opacity(0.56))
        }
    }

    private var avatarButton: some View {
        Button {
            showSettings = true
        } label: {
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [accent, accent.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing))
                Text("J")
                    .font(.system(size: 15, weight: .heavy))
                    .foregroundStyle(.white)
            }
            .frame(width: 38, height: 38)
            .overlay {
                Circle().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.75)
            }
            .shadow(color: accent.opacity(0.35), radius: 10, x: 0, y: 5)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Profile and settings")
    }

    private func pageHeader(brand: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                brandMark(brand)
                Spacer()
                HStack(spacing: 9) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(accent)
                            .frame(width: 5, height: 5)
                            .shadow(color: accent, radius: 4)
                        Text("LIVE")
                            .font(.system(size: 8, weight: .heavy))
                            .tracking(1.1)
                            .foregroundStyle(Color.white.opacity(0.6))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Color.white.opacity(0.06), in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.09), lineWidth: 0.5) }

                    avatarButton
                }
            }
            Text(title)
                .font(.system(size: 36, weight: .bold))
                .tracking(-1.6)
                .foregroundStyle(.white)
                .padding(.top, 18)
            Text(subtitle)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.54))
                .padding(.top, 6)
        }
    }

    private func quickAction(
        icon: String,
        tint: Color,
        title: String,
        detail: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(tint.opacity(0.12))
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 34, height: 34)
                .overlay {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(tint.opacity(0.24), lineWidth: 0.5)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .bold))
                        .tracking(-0.15)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(detail)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.36))
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.36))
            }
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity)
            .frame(height: 62)
            .background(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(Color.white.opacity(0.06))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title), \(detail)")
    }

    private func sectionHeader(_ title: String, trailing: String? = nil, actionTitle: String? = nil, action: (() -> Void)? = nil) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 19, weight: .bold))
                .tracking(-0.5)
                .foregroundStyle(.white)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)
                    .buttonStyle(.plain)
            } else if let trailing {
                Text(trailing)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.36))
            }
        }
    }

    // MARK: Home

    private var homeScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                pageHeader(
                    brand: "APPLE MUSIC",
                    title: "Listen Now",
                    subtitle: "Your patches, tuned for tonight."
                )

                heroCard
                    .padding(.top, 18)

                HStack(spacing: 10) {
                    quickAction(
                        icon: "sparkles",
                        tint: Color(red: 0.75, green: 0.35, blue: 0.95),
                        title: "Visual Lab",
                        detail: "Neck · Chest · Drag"
                    ) {
                        screen = .visuals
                    }
                    quickAction(
                        icon: "square.grid.2x2",
                        tint: Color.orange,
                        title: "Patch Library",
                        detail: "Four modules"
                    ) {
                        screen = .library
                    }
                }
                .padding(.top, 12)

                sectionHeader("Featured Patches", actionTitle: "See All") {
                    screen = .library
                }
                .padding(.top, 20)

                patchCarousel
                    .padding(.top, 10)

                sectionHeader("Session", trailing: deviceReady ? "iPhone · ready" : "Review device")
                    .padding(.top, 22)

                sessionCard
                    .padding(.top, 10)

                statsRow
                    .padding(.top, 10)

                launchRow
                    .padding(.top, 10)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 150)
        }
    }

    private var heroCard: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.13), Color.white.opacity(0.035)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))

            Circle()
                .fill(accent.opacity(0.30))
                .frame(width: 250, height: 250)
                .blur(radius: 62)
                .offset(y: -44)

            CharacterSceneView(autoRotate: autoRotate, interactive: false, cameraDistance: 4.7, cameraY: 0.02)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .offset(y: -8)

            LinearGradient(
                colors: [.clear, .black.opacity(0.35), .black.opacity(0.82)],
                startPoint: .center,
                endPoint: .bottom
            )
            .frame(height: 190)
            .frame(maxHeight: .infinity, alignment: .bottom)

            VStack {
                HStack {
                    HStack(spacing: 8) {
                        EqualizerBars(color: accent, isActive: activeCount > 0)
                        Text("NOW PLAYING")
                            .font(.system(size: 8.5, weight: .heavy))
                            .tracking(1.1)
                            .foregroundStyle(Color.white.opacity(0.8))
                    }
                    .padding(.horizontal, 11)
                    .frame(height: 28)
                    .background(Color.black.opacity(0.28), in: Capsule())
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5) }

                    Spacer()

                    Button {
                        favorite.toggle()
                    } label: {
                        Image(systemName: favorite ? "heart.fill" : "heart")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(favorite ? Color(red: 1, green: 0.22, blue: 0.37) : .white)
                            .frame(width: 32, height: 32)
                            .background(Color.white.opacity(0.12), in: Circle())
                            .overlay { Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(favorite ? "Remove from favourites" : "Add to favourites")
                }
                Spacer()
            }
            .padding(14)

            VStack(alignment: .leading, spacing: 0) {
                Spacer()
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Golden Sakura")
                            .font(.system(size: 33, weight: .bold))
                            .tracking(-1.3)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("\(activeCount) of 4 modules active · \(accentName)")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.58))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 10)
                    Button(action: onLaunch) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(Color(red: 0.04, green: 0.04, blue: 0.05))
                            .frame(width: 54, height: 54)
                            .background(Color.white, in: Circle())
                            .shadow(color: .black.opacity(0.5), radius: 16, x: 0, y: 10)
                    }
                    .buttonStyle(.plain)
                    .disabled(!accessReady)
                    .opacity(accessReady ? 1 : 0.55)
                    .accessibilityLabel("Launch Free Fire Max")
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(Color.white)
                            .frame(width: proxy.size.width * CGFloat(activePatchPercent) / 100.0)
                    }
                }
                .frame(height: 3)
                .padding(.top, 13)

                HStack(spacing: 8) {
                    Text(message)
                        .font(.system(size: 8, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color.white.opacity(0.45))
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(activePatchPercent)%")
                        .font(.system(size: 8, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(Color.white.opacity(0.45))
                }
                .padding(.top, 7)
            }
            .padding(17)
        }
        .frame(height: 340)
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.5), radius: 26, x: 0, y: 16)
    }

    private var patchCarousel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 11) {
                ForEach(patches) { patch in
                    GlassPatchCard(patch: patch, accent: accent) {
                        onToggle(patch.id)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .padding(.horizontal, -20)
    }

    private var sessionCard: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(accent.opacity(0.14))
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(accent)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 4) {
                EyebrowText("SESSION STATUS")
                Text(message)
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(0.2)
                    .foregroundStyle(Color.white.opacity(0.88))
                    .lineLimit(1)
            }

            Spacer()

            Circle()
                .fill(busy ? Color.orange : Color.green)
                .frame(width: 8, height: 8)
                .shadow(color: (busy ? Color.orange : Color.green).opacity(0.7), radius: 5)
        }
        .padding(14)
        .glassPanel(cornerRadius: 20)
    }

    private var statsRow: some View {
        HStack(spacing: 8) {
            glassStat("ACCESS", accessReady ? "ACTIVE" : "LOCKED", accessReady ? Color.green : Color.orange, "30-day key")
            glassStat("DEVICE", deviceReady ? "READY" : "REVIEW", deviceReady ? Color.green : Color.orange, "iOS 27.3")
            glassStat("MODULES", "\(activeCount) / 4", .white, "active")
        }
    }

    private func glassStat(_ label: String, _ value: String, _ tint: Color, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 7.5, weight: .heavy))
                .tracking(0.9)
                .foregroundStyle(Color.white.opacity(0.36))
            Text(value)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.34))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .glassPanel(cornerRadius: 18)
    }

    private var launchRow: some View {
        Button(action: onLaunch) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(LinearGradient(colors: [.white, Color.white.opacity(0.74)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color(red: 0.04, green: 0.04, blue: 0.05))
                }
                .frame(width: 40, height: 40)

                VStack(alignment: .leading, spacing: 3) {
                    Text("Open Free Fire Max")
                        .font(.system(size: 12.5, weight: .bold))
                    Text("Launch with the current patches")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.34))
                }

                Spacer()

                Image(systemName: "arrow.up.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .foregroundStyle(.white)
            .glassPanel(cornerRadius: 20)
        }
        .buttonStyle(.plain)
        .disabled(!accessReady)
        .opacity(accessReady ? 1 : 0.62)
    }

    // MARK: Library (body in GlassLibraryViews.swift)

    private var libraryScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                pageHeader(
                    brand: "LIBRARY",
                    title: "Patch Library",
                    subtitle: "Curated modules. One signature build."
                )

                libraryHero
                    .padding(.top, 18)

                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.36))

                    TextField("Search modules", text: $query)
                        .font(.system(size: 13, weight: .medium))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .foregroundStyle(.white)

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(Color.white.opacity(0.34))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }

                    Text("\(filteredPatches.count)")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.6))
                        .padding(.horizontal, 7)
                        .frame(height: 20)
                        .background(Color.white.opacity(0.09), in: Capsule())
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .glassPanel(cornerRadius: 14)
                .padding(.top, 20)

                HStack(spacing: 7) {
                    ForEach(GlassLibraryFilter.allCases) { item in
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                filter = item
                            }
                        } label: {
                            Text(item.rawValue)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(filter == item ? Color(red: 0.04, green: 0.04, blue: 0.05) : Color.white.opacity(0.6))
                                .padding(.horizontal, 13)
                                .frame(height: 30)
                                .background {
                                    Capsule()
                                        .fill(filter == item ? Color.white : Color.white.opacity(0.055))
                                }
                                .overlay {
                                    Capsule()
                                        .strokeBorder(Color.white.opacity(filter == item ? 0 : 0.08), lineWidth: 0.5)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 12)

                HStack(spacing: 4) {
                    Text("\(activeCount) active")
                        .foregroundStyle(Color.white.opacity(0.62))
                    Text("·")
                    Text("\(filteredPatches.count) modules")
                    Spacer()
                    Text("A–Z")
                }
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.34))
                .padding(.horizontal, 2)
                .padding(.top, 14)

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ],
                    spacing: 10
                ) {
                    ForEach(filteredPatches) { patch in
                        GlassPatchTile(patch: patch) {
                            onToggle(patch.id)
                        }
                    }
                }
                .padding(.top, 10)

                if filteredPatches.isEmpty {
                    Text("Nothing matches that filter.")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.36))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    Color.white.opacity(0.1),
                                    style: StrokeStyle(lineWidth: 1, dash: [4, 4])
                                )
                        )
                        .padding(.top, 10)
                }

                sectionHeader("Presets", trailing: "Tap to apply")
                    .padding(.top, 22)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(presets) { preset in
                            GlassPresetCard(
                                preset: preset,
                                isOn: presetIsActive(preset),
                                accent: accent
                            ) {
                                onApplyPreset(preset.patches)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 2)
                }
                .padding(.horizontal, -20)

                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.green.opacity(0.12))
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.green)
                    }
                    .frame(width: 32, height: 32)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Device ready")
                            .font(.system(size: 11, weight: .semibold))
                        Text("iPhone · iOS 27.3 · verified")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.34))
                    }

                    Spacer()

                    Circle()
                        .fill(Color.green)
                        .frame(width: 8, height: 8)
                        .shadow(color: Color.green.opacity(0.7), radius: 5)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 11)
                .glassPanel(cornerRadius: 18)
                .padding(.top, 10)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 150)
        }
    }

    private var libraryHero: some View {
        GlassLibraryHero(
            activeCount: activeCount,
            accentName: accentName,
            accent: accent,
            patches: patches,
            onOpenLab: { screen = .visuals }
        )
    }

    // MARK: Visual Lab

    private var visualsScreen: some View {
        ZStack {
            LinearGradient(
                colors: [
                    accent.opacity(0.22),
                    Color(red: 0.06, green: 0.05, blue: 0.09),
                    Color(red: 0.03, green: 0.03, blue: 0.04)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            CharacterSceneView(
                autoRotate: autoRotate,
                interactive: true,
                cameraDistance: 7.0,
                cameraY: -0.35,
                anchors: anchors
            )
            .ignoresSafeArea()

            if isOn("holo") {
                HoloOverlay(accent: accent)
                    .ignoresSafeArea()
                    .transition(.opacity)
            }

            ZStack {
                if anchors.ready {
                    let neck = anchors.neck
                    let chest = anchors.chest
                    let head = anchors.head

                    hotspotDot(isOn: isOn("neck"))
                        .position(x: neck.x, y: neck.y)
                    Rectangle()
                        .fill(Color.white.opacity(0.2))
                        .frame(width: 24, height: 0.5)
                        .position(x: neck.x + 18, y: neck.y)
                    GlassHotspot(label: "NECK", isOn: isOn("neck"), accent: accent) {
                        onToggle("neck")
                    }
                    .position(x: neck.x + 74, y: neck.y)

                    hotspotDot(isOn: isOn("chest"))
                        .position(x: chest.x, y: chest.y)
                    Rectangle()
                        .fill(Color.white.opacity(0.2))
                        .frame(width: 24, height: 0.5)
                        .position(x: chest.x + 18, y: chest.y)
                    GlassHotspot(label: "CHEST", isOn: isOn("chest"), accent: accent) {
                        onToggle("chest")
                    }
                    .position(x: chest.x + 74, y: chest.y)

                    GlassHotspot(label: "DRAG", isOn: isOn("drag"), accent: accent) {
                        onToggle("drag")
                    }
                    .position(x: head.x + 74, y: head.y)
                    Rectangle()
                        .fill(Color.white.opacity(0.2))
                        .frame(width: 24, height: 0.5)
                        .position(x: head.x + 18, y: head.y)
                    hotspotDot(isOn: isOn("drag"))
                        .position(x: head.x, y: head.y)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        EyebrowText("LIVE MODEL")
                        Text("Visual Lab")
                            .font(.system(size: 30, weight: .bold))
                            .tracking(-1.2)
                    }
                    Spacer()
                    HStack(spacing: 8) {
                        Button {
                            autoRotate.toggle()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(Color.white.opacity(0.10), in: Circle())
                                .overlay { Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Toggle auto rotation")

                        Button {
                            showSettings = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 38, height: 38)
                                .background(Color.white.opacity(0.10), in: Circle())
                                .overlay { Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75) }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Settings")
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                Spacer()
            }

            VStack {
                Spacer()
                labSheet
                    .padding(.horizontal, 12)
                    .padding(.bottom, 96)
            }
        }
    }

    private func isOn(_ id: String) -> Bool {
        patches.first { $0.id == id }?.isOn ?? false
    }

    private func hotspotDot(isOn: Bool) -> some View {
        Circle()
            .fill(isOn ? accent : Color.white.opacity(0.4))
            .frame(width: 8, height: 8)
            .shadow(color: (isOn ? accent : Color.white.opacity(0.3)).opacity(0.6), radius: 6)
            .overlay {
                Circle()
                    .strokeBorder(isOn ? accent.opacity(0.4) : Color.white.opacity(0.12), lineWidth: 1)
                    .frame(width: 18, height: 18)
            }
    }

    private var labSheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.18))
                .frame(width: 34, height: 4)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    EyebrowText("MODEL")
                    Text("Golden Sakura")
                        .font(.system(size: 23, weight: .bold))
                        .tracking(-0.8)
                    Text("Drag the model · \(activeCount) of 4 active")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.36))
                }
                Spacer()
                Text("\(activeCount) / 4")
                    .font(.system(size: 9, weight: .heavy))
                    .tracking(0.5)
                    .foregroundStyle(accent)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(accent.opacity(0.16), in: Capsule())
                    .overlay { Capsule().strokeBorder(accent.opacity(0.3), lineWidth: 0.75) }
            }
            .padding(.top, 10)

            HStack(spacing: 7) {
                ForEach(["chest", "neck", "drag", "holo"], id: \.self) { id in
                    labZoneChip(id)
                }
            }
            .padding(.top, 12)

            HStack(spacing: 12) {
                HStack(spacing: 7) {
                    ForEach(Array(GlassAccentSwatches.indices.prefix(5)), id: \.self) { index in
                        Button {
                            accentIndex = index
                        } label: {
                            Circle()
                                .fill(AppTheme.palette[index].color)
                                .frame(width: 24, height: 24)
                                .overlay {
                                    Circle()
                                        .strokeBorder(Color.white.opacity(accentIndex == index ? 0.95 : 0.18), lineWidth: accentIndex == index ? 1.5 : 0.5)
                                }
                                .shadow(color: AppTheme.palette[index].color.opacity(0.35), radius: accentIndex == index ? 6 : 0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppTheme.palette[index].name)
                    }
                }
                Spacer(minLength: 4)
                Button(action: onLaunch) {
                    HStack(spacing: 5) {
                        Text("Launch game")
                            .font(.system(size: 11.5, weight: .bold))
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Color(red: 0.04, green: 0.04, blue: 0.05))
                    .padding(.horizontal, 16)
                    .frame(height: 38)
                    .background(Color.white, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(Color(red: 0.07, green: 0.07, blue: 0.09).opacity(0.78))
                }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.55), radius: 30, x: 0, y: 18)
    }

    private func labZoneChip(_ id: String) -> some View {
        let patch = patches.first { $0.id == id }
        let on = patch?.isOn == true
        return Button {
            onToggle(id)
        } label: {
            Text(id.uppercased())
                .font(.system(size: 8.5, weight: .heavy))
                .tracking(1.0)
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.36))
                .padding(.horizontal, 13)
                .frame(height: 30)
                .background {
                    Capsule()
                        .fill(on ? accent.opacity(0.16) : Color.white.opacity(0.05))
                }
                .overlay {
                    Capsule()
                        .strokeBorder(on ? accent.opacity(0.46) : Color.white.opacity(0.1), lineWidth: 0.75)
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: Access

    private var accessScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                pageHeader(
                    brand: "ACCESS",
                    title: "Account",
                    subtitle: "One key. Every module."
                )

                HStack(spacing: 13) {
                    ZStack {
                        Circle()
                            .fill(LinearGradient(colors: [accent, accent.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Text("J")
                            .font(.system(size: 20, weight: .heavy))
                            .foregroundStyle(.white)
                        Circle()
                            .fill(Color.green)
                            .frame(width: 13, height: 13)
                            .overlay { Circle().strokeBorder(Color(red: 0.07, green: 0.06, blue: 0.08), lineWidth: 2.5) }
                            .offset(x: 18, y: 19)
                    }
                    .frame(width: 56, height: 56)
                    .shadow(color: accent.opacity(0.4), radius: 14, x: 0, y: 8)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("JVZTXN")
                            .font(.system(size: 17, weight: .bold))
                            .tracking(-0.4)
                        Text(license.isActive ? "Signature member" : "Access not activated")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.36))
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Image(systemName: license.isActive ? "checkmark.shield.fill" : "lock.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text(license.isActive ? "ACTIVE" : "LOCKED")
                            .font(.system(size: 8, weight: .heavy))
                            .tracking(0.8)
                    }
                    .foregroundStyle(license.isActive ? Color.green : Color.orange)
                    .padding(.horizontal, 9)
                    .frame(height: 24)
                    .background((license.isActive ? Color.green : Color.orange).opacity(0.11), in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder((license.isActive ? Color.green : Color.orange).opacity(0.24), lineWidth: 0.75)
                    }
                }
                .padding(15)
                .glassPanel(cornerRadius: 24)
                .padding(.top, 20)

                HStack(spacing: 9) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("ATTESTATION")
                            .font(.system(size: 8, weight: .heavy))
                            .tracking(1)
                            .foregroundStyle(Color.white.opacity(0.34))
                        Text(license.attestationLabel)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                    Spacer()
                    Text("DEVICECHECK")
                        .font(.system(size: 7.5, weight: .heavy))
                        .tracking(0.8)
                        .foregroundStyle(Color.white.opacity(0.28))
                }
                .padding(.horizontal, 14)
                .frame(height: 52)
                .glassPanel(cornerRadius: 18)
                .padding(.top, 10)

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        EyebrowText("ACCESS KEY")
                        Spacer()
                        Text(license.isActive ? "until \(license.expirationText)" : "no active key")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.36))
                    }

                    HStack(spacing: 9) {
                        Image(systemName: "key")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.36))

                        TextField("TRY-XXXX-XXXX", text: $licenseKeyInput)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .foregroundStyle(.white)

                        if !licenseKeyInput.isEmpty {
                            Button(action: onClear) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(Color.white.opacity(0.4))
                                    .frame(width: 24, height: 24)
                                    .background(Color.white.opacity(0.08), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear key")
                        }
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 46)
                    .background(Color.black.opacity(0.28), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.5)
                    }
                    .padding(.top, 11)

                    Button(action: onActivate) {
                        Text(license.isBusy ? "CHECKING" : (license.isActive ? "Access active" : "Activate access"))
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundStyle(Color(red: 0.04, green: 0.04, blue: 0.05))
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(license.isBusy || licenseKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .padding(.top, 10)

                    Toggle(isOn: Binding(
                        get: { license.rememberKey },
                        set: { license.setRememberKey($0) }
                    )) {
                        Text("Remember this key on device")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.6))
                    }
                    .tint(.green)
                    .padding(.top, 13)

                    if let feedback = license.message, !feedback.isEmpty {
                        Text(feedback)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Color.orange)
                            .padding(.top, 8)
                    }
                }
                .padding(16)
                .glassPanel(cornerRadius: 24)
                .padding(.top, 12)

                VStack(spacing: 0) {
                    glassPerk(icon: "sparkles", tint: accent, title: "All four modules", detail: "Drag, chest, neck, holograma")
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5).padding(.leading, 45)
                    glassPerk(icon: "bolt.fill", tint: Color.cyan, title: "Instant apply", detail: "One tap, reversible")
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5).padding(.leading, 45)
                    glassPerk(icon: "shield.lefthalf.filled", tint: Color.purple, title: "Device bound", detail: "Single-device license")
                }
                .padding(.horizontal, 14)
                .glassPanel(cornerRadius: 24)
                .padding(.top, 12)

                sectionHeader("Security", trailing: "Automatic")
                    .padding(.top, 22)

                VStack(spacing: 0) {
                    securityRow(
                        icon: "checkmark.seal.fill",
                        tint: Color(red: 0.72, green: 0.4, blue: 0.98),
                        title: "App Attest",
                        detail: license.attestationLabel,
                        state: "VERIFIED"
                    )
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5).padding(.leading, 45)
                    securityRow(
                        icon: "shield.lefthalf.filled",
                        tint: .cyan,
                        title: "Hardening",
                        detail: "Debugger · injection · signature",
                        state: "CLEAN"
                    )
                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5).padding(.leading, 45)
                    securityRow(
                        icon: "bolt.shield.fill",
                        tint: .green,
                        title: "Access chain",
                        detail: "\(KernelExploit.methodName) · iOS 27.3",
                        state: accessReady ? "ARMED" : "IDLE"
                    )
                }
                .padding(.horizontal, 14)
                .glassPanel(cornerRadius: 24)
                .padding(.top, 10)

                sectionHeader("Device", trailing: deviceReady ? "Verified" : "Review")
                    .padding(.top, 22)

                VStack(spacing: 0) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.green.opacity(0.12))
                            Image(systemName: "checkmark.shield.fill")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Color.green)
                        }
                        .frame(width: 34, height: 34)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Compatibility")
                                .font(.system(size: 12, weight: .semibold))
                            Text("iPhone18,1 · iOS 27.3.0")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.34))
                        }

                        Spacer()

                        Text(deviceReady ? "READY" : "REVIEW")
                            .font(.system(size: 8, weight: .heavy))
                            .tracking(0.8)
                            .foregroundStyle(deviceReady ? Color.green : Color.orange)
                            .padding(.horizontal, 8)
                            .frame(height: 21)
                            .background((deviceReady ? Color.green : Color.orange).opacity(0.1), in: Capsule())
                    }
                    .padding(13)

                    Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.5).padding(.leading, 59)

                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(accent.opacity(0.12))
                            Image(systemName: "key.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(accent)
                        }
                        .frame(width: 34, height: 34)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Session")
                                .font(.system(size: 12, weight: .semibold))
                            Text(license.isActive ? "Expires in 30 days" : "Waiting for a key")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(Color.white.opacity(0.34))
                        }

                        Spacer()

                        Text(license.isActive ? "ACTIVE" : "LOCKED")
                            .font(.system(size: 8, weight: .heavy))
                            .tracking(0.8)
                            .foregroundStyle(license.isActive ? Color.green : Color.orange)
                            .padding(.horizontal, 8)
                            .frame(height: 21)
                            .background((license.isActive ? Color.green : Color.orange).opacity(0.1), in: Capsule())
                    }
                    .padding(13)
                }
                .glassPanel(cornerRadius: 20)
                .padding(.top, 10)

                Text("Access is verified on launch. Removing the key restores every original game file automatically.")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.3))
                    .lineSpacing(2)
                    .padding(.horizontal, 6)
                    .padding(.top, 16)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 150)
        }
    }

    private func glassPerk(icon: String, tint: Color, title: String, detail: String) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.13))
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text(detail)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.34))
            }

            Spacer()

            Image(systemName: "checkmark")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color.green)
        }
        .padding(.vertical, 11)
    }

    private func securityRow(
        icon: String,
        tint: Color,
        title: String,
        detail: String,
        state: String
    ) -> some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tint.opacity(0.13))
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
            }
            .frame(width: 34, height: 34)
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(tint.opacity(0.2), lineWidth: 0.5)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text(detail)
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.34))
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Text(state)
                .font(.system(size: 7.5, weight: .heavy))
                .tracking(0.8)
                .foregroundStyle(tint)
                .padding(.horizontal, 8)
                .frame(height: 21)
                .background(tint.opacity(0.1), in: Capsule())
                .overlay { Capsule().strokeBorder(tint.opacity(0.22), lineWidth: 0.5) }
        }
        .padding(.vertical, 11)
    }
}

enum GlassAccentSwatches {
    static let indices: [Int] = [19, 0, 2, 15, 3, 14, 4, 13]
}

struct EyebrowText: View {
    private let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 8.5, weight: .heavy))
            .tracking(1.3)
            .foregroundStyle(Color.white.opacity(0.46))
    }
}

struct EqualizerBars: View {
    let color: Color
    var isActive: Bool = true
    @State private var up = false

    private let tall: [CGFloat] = [6, 10, 5, 8]
    private let short: [CGFloat] = [3, 5, 9, 4]

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(color)
                    .frame(width: 2, height: up ? tall[index] : short[index])
                    .animation(
                        .easeInOut(duration: 0.55 + Double(index) * 0.08)
                            .repeatForever(autoreverses: true)
                            .delay(Double(index) * 0.08),
                        value: up
                    )
            }
        }
        .frame(height: 10, alignment: .bottom)
        .onAppear {
            guard isActive, !UIAccessibility.isReduceMotionEnabled else { return }
            up = true
        }
        .onChange(of: isActive) { active in
            up = active
        }
    }
}

struct GlassHotspot: View {
    let label: String
    let isOn: Bool
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 8.5, weight: .heavy))
                .tracking(1.1)
                .foregroundStyle(isOn ? Color.white : Color.white.opacity(0.56))
                .frame(width: 82, height: 30)
                .background {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(isOn ? accent.opacity(0.20) : Color.white.opacity(0.055))
                    }
                }
                .overlay {
                    Capsule()
                        .strokeBorder(isOn ? accent.opacity(0.5) : Color.white.opacity(0.13), lineWidth: 0.75)
                }
                .shadow(color: isOn ? accent.opacity(0.3) : .clear, radius: 10, x: 0, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Toggle \(label)")
    }
}

struct GlassPatchCard: View {
    let patch: GlassPatch
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                patch.tint.opacity(0.96),
                                patch.tint.opacity(0.58),
                                Color(red: 0.05, green: 0.04, blue: 0.06)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Circle()
                    .fill(Color.white.opacity(0.18))
                    .frame(width: 120, height: 120)
                    .blur(radius: 36)
                    .offset(x: -20, y: -30)

                Image(systemName: patch.icon)
                    .font(.system(size: 46, weight: .light))
                    .foregroundStyle(Color.white.opacity(0.86))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .offset(y: -12)

                VStack {
                    HStack {
                        Spacer()
                        Capsule()
                            .fill(patch.isOn ? accent : Color.black.opacity(0.32))
                            .frame(width: 34, height: 20)
                            .overlay {
                                Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5)
                            }
                            .overlay(alignment: patch.isOn ? .trailing : .leading) {
                                Circle()
                                    .fill(.white)
                                    .frame(width: 15, height: 15)
                                    .padding(2)
                            }
                            .shadow(color: .black.opacity(0.3), radius: 3, x: 0, y: 1)
                    }
                    Spacer()
                    VStack(alignment: .leading, spacing: 3) {
                        Text(patch.title)
                            .font(.system(size: 13, weight: .heavy))
                            .tracking(0.7)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(patch.subtitle)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.58))
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Circle()
                                .fill(patch.isOn ? Color.green : Color.white.opacity(0.3))
                                .frame(width: 5, height: 5)
                            Text(patch.isOn ? "ON" : "OFF")
                                .font(.system(size: 8, weight: .heavy))
                                .tracking(0.8)
                                .foregroundStyle(patch.isOn ? Color.green : Color.white.opacity(0.46))
                        }
                        .padding(.top, 2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)

                LinearGradient(
                    colors: [.clear, .black.opacity(0.55)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)
            }
            .frame(width: 152, height: 178)
            .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.13), lineWidth: 0.75)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(patch.title), \(patch.isOn ? "on" : "off")")
    }
}

struct GlassSwitch: View {
    let isOn: Bool

    var body: some View {
        Capsule()
            .fill(isOn ? Color.green : Color.white.opacity(0.13))
            .frame(width: 42, height: 25)
            .overlay {
                Circle()
                    .fill(.white)
                    .frame(width: 19, height: 19)
                    .padding(2)
                    .offset(x: isOn ? 8.5 : -8.5)
                    .shadow(color: .black.opacity(0.3), radius: 2, x: 0, y: 1)
            }
            .animation(.spring(response: 0.28, dampingFraction: 0.8), value: isOn)
    }
}

struct GlassPatchRow: View {
    let patch: GlassPatch
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(patch.tint.opacity(0.14))
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
                        }
                    Image(systemName: patch.icon)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(patch.tint)
                }
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 3) {
                    Text(patch.title.capitalized)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("\(patch.subtitle) · \(patch.kindLabel)")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.34))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)
                GlassSwitch(isOn: patch.isOn)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(patch.title), \(patch.isOn ? "on" : "off")")
    }
}

struct GlassSettingsSheet: View {
    @Binding var autoRotate: Bool
    @Binding var accentIndex: Int
    @Binding var hapticsEnabled: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var accent: Color {
        let index = min(max(accentIndex, 0), AppTheme.palette.count - 1)
        return AppTheme.palette[index].color
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Settings")
                        .font(.system(size: 24, weight: .bold))
                        .tracking(-0.8)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.09), in: Circle())
                            .overlay { Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close settings")
                }
                .padding(.top, 8)

                EyebrowText("ACCENT")
                    .padding(.top, 24)

                HStack(spacing: 12) {
                    ForEach(GlassAccentSwatches.indices, id: \.self) { index in
                        Button {
                            accentIndex = index
                        } label: {
                            Circle()
                                .fill(AppTheme.palette[index].color)
                                .frame(width: 30, height: 30)
                                .overlay {
                                    Circle()
                                        .strokeBorder(Color.white.opacity(accentIndex == index ? 0.95 : 0.18), lineWidth: accentIndex == index ? 1.5 : 0.5)
                                }
                                .shadow(color: AppTheme.palette[index].color.opacity(0.35), radius: accentIndex == index ? 7 : 0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppTheme.palette[index].name)
                    }
                }
                .padding(.top, 12)

                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 0.5)
                    .padding(.top, 18)

                settingsToggle(
                    title: "Haptic feedback",
                    detail: "Light tap on every toggle",
                    isOn: $hapticsEnabled
                )

                settingsToggle(
                    title: "Auto-rotate model",
                    detail: "Slow spin in the visual lab",
                    isOn: $autoRotate
                )

                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Reduce motion")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("Calmer ambience and transitions")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.34))
                    }
                    Spacer()
                    Text(reduceMotion ? "ON" : "OFF")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Color.white.opacity(0.36))
                }
                .padding(.vertical, 10)

                Rectangle()
                    .fill(Color.white.opacity(0.07))
                    .frame(height: 0.5)
                    .padding(.top, 8)

                HStack {
                    Text("3105")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.6))
                    Spacer()
                    Text("Apple Music · 2.0")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.34))
                }
                .padding(.top, 16)

                HStack {
                    Text("Build")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.6))
                    Spacer()
                    Text("2026.11.22")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.34))
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 30)
        }
        .background(Color(red: 0.055, green: 0.055, blue: 0.07).ignoresSafeArea())
        .presentationDetents([.fraction(0.78)])
        .presentationDragIndicator(.visible)
    }

    private func settingsToggle(title: String, detail: String, isOn: Binding<Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.34))
            }
            Spacer()
            Toggle("", isOn: isOn)
                .labelsHidden()
                .tint(.green)
        }
        .padding(.vertical, 10)
    }
}

extension View {
    func glassPanel(cornerRadius: CGFloat = 24) -> some View {
        self
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.13), Color.white.opacity(0.035)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    }
            }
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.26), Color.white.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
            }
            .shadow(color: .black.opacity(0.45), radius: 22, x: 0, y: 14)
    }
}

struct GlassAurora: View {
    let accent: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion)) { timeline in
            GeometryReader { proxy in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let width = proxy.size.width
                let height = proxy.size.height

                ZStack {
                    Color(red: 0.027, green: 0.027, blue: 0.039)

                    Circle()
                        .fill(accent.opacity(0.38))
                        .frame(width: 370, height: 370)
                        .blur(radius: 82)
                        .offset(
                            x: CGFloat(sin(t * 0.16)) * 58 - width * 0.30,
                            y: CGFloat(cos(t * 0.12)) * 46 - height * 0.42
                        )

                    Circle()
                        .fill(Color(red: 0.37, green: 0.36, blue: 0.90).opacity(0.30))
                        .frame(width: 340, height: 340)
                        .blur(radius: 84)
                        .offset(
                            x: width * 0.30 + CGFloat(cos(t * 0.10)) * 44,
                            y: -height * 0.24 + CGFloat(sin(t * 0.14)) * 54
                        )

                    Circle()
                        .fill(Color(red: 0.16, green: 0.62, blue: 0.90).opacity(0.16))
                        .frame(width: 300, height: 300)
                        .blur(radius: 86)
                        .offset(
                            x: CGFloat(sin(t * 0.08)) * 64,
                            y: height * 0.26
                        )

                    LinearGradient(
                        colors: [.clear, .black.opacity(0.55)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                }
                .frame(width: width, height: height)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Character (SceneKit)

final class CharacterAnchors: ObservableObject {
    @Published var neck: CGPoint = .zero
    @Published var chest: CGPoint = .zero
    @Published var head: CGPoint = .zero
    @Published var ready = false
}

struct CharacterSceneView: UIViewRepresentable {
    var autoRotate: Bool = true
    var interactive: Bool = false
    var cameraDistance: CGFloat = 4.7
    var cameraY: CGFloat = 0.02
    var anchors: CharacterAnchors? = nil

    func makeUIView(context: Context) -> CharacterSCNView {
        let view = CharacterSCNView(interactive: interactive, cameraDistance: cameraDistance, cameraY: cameraY)
        view.setAutoRotate(autoRotate)
        view.attachAnchors(anchors)
        return view
    }

    func updateUIView(_ uiView: CharacterSCNView, context: Context) {
        uiView.setAutoRotate(autoRotate)
        uiView.attachAnchors(anchors)
    }

    static func dismantleUIView(_ uiView: CharacterSCNView, coordinator: ()) {
        uiView.stopAnchorUpdates()
        uiView.scene = nil
    }
}

private final class CharacterAnchorLinkTarget: NSObject {
    weak var view: CharacterSCNView?

    init(view: CharacterSCNView) {
        self.view = view
        super.init()
    }

    @objc func step(_ link: CADisplayLink) {
        view?.updateAnchors()
    }
}

final class CharacterSCNView: SCNView, UIGestureRecognizerDelegate {
    private let spinner = SCNNode()
    private let userNode = SCNNode()
    private let fallback = UIImageView()
    private var panStartYaw: Float = -0.4
    private var yaw: Float = -0.4
    private var wantsAutoRotate = true
    private var isInteractive = false
    private var modelLoaded = false
    private weak var anchors: CharacterAnchors?
    private var anchorLink: CADisplayLink?
    private var anchorLinkTarget: CharacterAnchorLinkTarget?

    init(interactive: Bool, cameraDistance: CGFloat, cameraY: CGFloat) {
        isInteractive = interactive
        super.init(frame: .zero, options: nil)
        backgroundColor = .clear
        isOpaque = false
        antialiasingMode = .multisampling4X
        preferredFramesPerSecond = 60
        rendersContinuously = true
        isPlaying = true
        autoenablesDefaultLighting = false
        allowsCameraControl = false

        let scene = SCNScene()
        scene.background.contents = UIColor.clear
        self.scene = scene

        let camera = SCNCamera()
        camera.fieldOfView = 34
        camera.zNear = 0.1
        camera.zFar = 60
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = 0.25

        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, Float(cameraY), Float(cameraDistance))
        scene.rootNode.addChildNode(cameraNode)
        pointOfView = cameraNode

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.color = UIColor.white
        ambient.intensity = 700
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        addDirectionalLight(color: UIColor(red: 1.0, green: 0.78, blue: 0.84, alpha: 1), intensity: 1350, position: SCNVector3(-2.2, 3.2, 3.4), to: scene)
        addDirectionalLight(color: UIColor(red: 0.55, green: 0.82, blue: 1.0, alpha: 1), intensity: 900, position: SCNVector3(2.5, 1.9, -2.4), to: scene)
        addDirectionalLight(color: UIColor.white, intensity: 950, position: SCNVector3(0.4, 0.9, 4.2), to: scene)

        let pink = SCNLight()
        pink.type = .omni
        pink.color = UIColor(red: 1.0, green: 0.36, blue: 0.50, alpha: 1)
        pink.intensity = 450
        pink.attenuationStartDistance = 0
        pink.attenuationEndDistance = 8
        let pinkNode = SCNNode()
        pinkNode.light = pink
        pinkNode.position = SCNVector3(0, 0.4, 2.2)
        scene.rootNode.addChildNode(pinkNode)

        userNode.eulerAngles = SCNVector3(0, yaw, 0)
        userNode.addChildNode(spinner)
        scene.rootNode.addChildNode(userNode)

        fallback.image = UIImage(named: "CleanCharacter")
        fallback.contentMode = .scaleAspectFit
        fallback.isHidden = true
        fallback.isUserInteractionEnabled = false
        addSubview(fallback)

        if interactive {
            let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
            pan.delegate = self
            addGestureRecognizer(pan)
        }

        DispatchQueue.main.async { [weak self] in
            self?.installModel()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        anchorLink?.invalidate()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        fallback.frame = bounds.insetBy(dx: 22, dy: 10)
    }

    private func addDirectionalLight(color: UIColor, intensity: CGFloat, position: SCNVector3, to scene: SCNScene) {
        let light = SCNLight()
        light.type = .directional
        light.color = color
        light.intensity = intensity
        let node = SCNNode()
        node.light = light
        node.position = position
        node.look(at: SCNVector3Zero, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(node)
    }

    private func installModel() {
        guard let model = CharacterAssets.makeNode() else {
            fallback.isHidden = false
            return
        }
        modelLoaded = true
        spinner.addChildNode(model)
        spinner.runAction(
            .repeatForever(.rotateBy(x: 0, y: CGFloat.pi * 2, z: 0, duration: 18)),
            forKey: "spin"
        )
        spinner.isPaused = !wantsAutoRotate
    }

    func setAutoRotate(_ enabled: Bool) {
        wantsAutoRotate = enabled
        guard modelLoaded else { return }
        spinner.isPaused = !enabled
    }

    func attachAnchors(_ model: CharacterAnchors?) {
        anchors = model
        guard model != nil else {
            stopAnchorUpdates()
            return
        }
        guard anchorLink == nil else { return }
        let target = CharacterAnchorLinkTarget(view: self)
        let link = CADisplayLink(target: target, selector: #selector(CharacterAnchorLinkTarget.step(_:)))
        link.preferredFramesPerSecond = 15
        link.add(to: .main, forMode: .common)
        anchorLinkTarget = target
        anchorLink = link
    }

    func stopAnchorUpdates() {
        anchorLink?.invalidate()
        anchorLink = nil
        anchorLinkTarget = nil
    }

    func updateAnchors() {
        guard let anchors, modelLoaded, bounds.width > 1, bounds.height > 1 else { return }
        let neck = projectedAnchor(0.34)
        let chest = projectedAnchor(0.18)
        let head = projectedAnchor(0.485)

        if abs(anchors.neck.x - neck.x) > 0.5 || abs(anchors.neck.y - neck.y) > 0.5 {
            anchors.neck = neck
        }
        if abs(anchors.chest.x - chest.x) > 0.5 || abs(anchors.chest.y - chest.y) > 0.5 {
            anchors.chest = chest
        }
        if abs(anchors.head.x - head.x) > 0.5 || abs(anchors.head.y - head.y) > 0.5 {
            anchors.head = head
        }
        if !anchors.ready {
            anchors.ready = true
        }
    }

    private func projectedAnchor(_ fraction: Float) -> CGPoint {
        let world = spinner.convertPosition(SCNVector3(0, fraction * 1.9, 0), to: nil)
        let projected = projectPoint(world)
        return CGPoint(x: CGFloat(projected.x), y: CGFloat(projected.y))
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            panStartYaw = yaw
        case .changed:
            let translation = gesture.translation(in: self)
            yaw = panStartYaw + Float(translation.x) * 0.008
            userNode.eulerAngles = SCNVector3(0, yaw, 0)
        default:
            break
        }
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let velocity = pan.velocity(in: self)
        return abs(velocity.x) > abs(velocity.y)
    }
}

enum CharacterAssets {
    private static var template: SCNNode?

    static func makeNode() -> SCNNode? {
        if let template {
            return template.clone()
        }
        guard let url = materialize() else { return nil }

        let asset = MDLAsset(url: url)
        asset.loadTextures()
        guard asset.count > 0 else { return nil }
        let object = asset.object(at: 0)

        let node = SCNNode(mdlObject: object)
        let (minimum, maximum) = node.boundingBox

        let height = maximum.y - minimum.y
        guard height > 0.0001 else { return nil }
        let scale = 1.9 / height
        let center = SCNVector3(
            (minimum.x + maximum.x) * 0.5,
            (minimum.y + maximum.y) * 0.5,
            (minimum.z + maximum.z) * 0.5
        )
        node.pivot = SCNMatrix4MakeTranslation(center.x, center.y, center.z)
        node.scale = SCNVector3(scale, scale, scale)
        node.position = SCNVector3Zero

        template = node
        return node.clone()
    }

    private static func materialize() -> URL? {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory.appendingPathComponent("am-character", isDirectory: true)
        let objectURL = directory.appendingPathComponent("character.obj")

        if fileManager.fileExists(atPath: objectURL.path) {
            return objectURL
        }

        guard let objectData = NSDataAsset(name: "CharacterOBJ")?.data,
              let materialData = NSDataAsset(name: "CharacterMTL")?.data else {
            return nil
        }

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try objectData.write(to: objectURL)
            try materialData.write(to: directory.appendingPathComponent("character.mtl"))

            let textures: [(asset: String, file: String)] = [
                ("CharacterTex145", "tex_0145_0out.png"),
                ("CharacterTex150", "tex_0150_0out.png"),
                ("CharacterTex155", "tex_0155_0out.png"),
                ("CharacterTex160", "tex_0160_0out.png"),
                ("CharacterTex165", "tex_0165_0out.png"),
                ("CharacterTex170", "tex_0170_0out.png")
            ]
            for texture in textures {
                guard let data = NSDataAsset(name: texture.asset)?.data else { continue }
                try data.write(to: directory.appendingPathComponent(texture.file))
            }
            return objectURL
        } catch {
            return nil
        }
    }
}

// MARK: - Library glass components

struct GlassProgressRing: View {
    let progress: CGFloat
    let percent: Int
    let accent: Color

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.12), lineWidth: 5)
            Circle()
                .trim(from: 0, to: max(0.001, min(progress, 1)))
                .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: accent.opacity(0.55), radius: 6)
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text("\(percent)")
                    .font(.system(size: 17, weight: .bold))
                    .tracking(-0.5)
                Text("%")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.5))
            }
            .foregroundStyle(.white)
        }
        .frame(width: 72, height: 72)
        .accessibilityLabel("\(percent) percent of patches active")
    }
}

struct GlassLibraryHero: View {
    let activeCount: Int
    let accentName: String
    let accent: Color
    let patches: [GlassPatch]
    let onOpenLab: () -> Void

    private var progress: CGFloat {
        CGFloat(activeCount) / 4.0
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), Color.white.opacity(0.035)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))

            Circle()
                .fill(accent.opacity(0.45))
                .frame(width: 190, height: 190)
                .blur(radius: 48)
                .offset(x: -64, y: -78)

            Circle()
                .fill(Color(red: 0.37, green: 0.36, blue: 0.90).opacity(0.42))
                .frame(width: 170, height: 170)
                .blur(radius: 46)
                .offset(x: 230, y: 118)

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    EyebrowText("CURRENT SETUP")
                    Spacer()
                    Text("\(activeCount) / 4")
                        .font(.system(size: 8, weight: .heavy))
                        .tracking(0.8)
                        .foregroundStyle(Color.white.opacity(0.62))
                        .padding(.horizontal, 9)
                        .frame(height: 22)
                        .background(Color.black.opacity(0.24), in: Capsule())
                        .overlay { Capsule().strokeBorder(Color.white.opacity(0.11), lineWidth: 0.5) }
                }

                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Golden Sakura")
                            .font(.system(size: 27, weight: .bold))
                            .tracking(-1.1)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("\(activeCount) modules · \(accentName)")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.58))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 10)

                    GlassProgressRing(
                        progress: progress,
                        percent: Int((progress * 100).rounded()),
                        accent: accent
                    )
                }
                .padding(.top, 14)

                HStack(spacing: 9) {
                    HStack(spacing: 5) {
                        ForEach(patches) { patch in
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(patch.isOn ? accent : Color.white.opacity(0.24))
                                    .frame(width: 4, height: 4)
                                    .shadow(color: patch.isOn ? accent.opacity(0.8) : .clear, radius: 3)
                                Text(patch.id.uppercased())
                                    .font(.system(size: 7, weight: .heavy))
                                    .tracking(0.9)
                                    .foregroundStyle(patch.isOn ? Color.white : Color.white.opacity(0.32))
                            }
                            .padding(.horizontal, 8)
                            .frame(height: 23)
                            .background(
                                patch.isOn ? accent.opacity(0.18) : Color.white.opacity(0.045),
                                in: Capsule()
                            )
                            .overlay {
                                Capsule()
                                    .strokeBorder(
                                        patch.isOn ? accent.opacity(0.38) : Color.white.opacity(0.075),
                                        lineWidth: 0.5
                                    )
                            }
                        }
                    }

                    Spacer(minLength: 4)

                    Button(action: onOpenLab) {
                        HStack(spacing: 5) {
                            Text("Visual Lab")
                                .font(.system(size: 9.5, weight: .bold))
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(Color(red: 0.04, green: 0.04, blue: 0.05))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(Color.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Visual Lab")
                }
                .padding(.top, 15)
            }
            .padding(16)
        }
        .frame(height: 196)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
        }
        .shadow(color: .black.opacity(0.5), radius: 26, x: 0, y: 16)
    }
}

struct GlassPatchTile: View {
    let patch: GlassPatch
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [patch.tint.opacity(0.30), Color.white.opacity(0.032)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                Circle()
                    .fill(patch.tint.opacity(0.52))
                    .frame(width: 130, height: 130)
                    .blur(radius: 26)
                    .offset(x: 118, y: -52)

                Image(systemName: patch.icon)
                    .font(.system(size: 116, weight: .ultraLight))
                    .foregroundStyle(patch.tint)
                    .opacity(patch.isOn ? 0.07 : 0.035)
                    .rotationEffect(.degrees(-9))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(.trailing, -6)
                    .padding(.bottom, 36)
                    .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(patch.tint.opacity(0.15))
                            Image(systemName: patch.icon)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(patch.tint)
                        }
                        .frame(width: 38, height: 38)
                        .overlay {
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(patch.tint.opacity(0.22), lineWidth: 0.5)
                        }

                        Spacer()
                        GlassSwitch(isOn: patch.isOn)
                    }

                    Spacer(minLength: 12)

                    Text(patch.title)
                        .font(.system(size: 15, weight: .bold))
                        .tracking(-0.3)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(patch.subtitle)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.4))
                        .lineLimit(1)
                        .padding(.top, 2)

                    HStack(spacing: 5) {
                        Circle()
                            .fill(patch.isOn ? Color.green : Color.white.opacity(0.26))
                            .frame(width: 5, height: 5)
                            .shadow(color: patch.isOn ? Color.green.opacity(0.7) : .clear, radius: 4)
                        Text(patch.isOn ? "ON" : "OFF")
                            .font(.system(size: 7.5, weight: .heavy))
                            .tracking(0.8)
                            .foregroundStyle(patch.isOn ? Color.green : Color.white.opacity(0.34))
                        Spacer()
                        Text(patch.kindLabel.uppercased())
                            .font(.system(size: 6.8, weight: .heavy))
                            .tracking(0.9)
                            .foregroundStyle(Color.white.opacity(0.28))
                    }
                    .padding(.top, 9)
                }
                .padding(13)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 158)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        patch.isOn ? patch.tint.opacity(0.45) : Color.white.opacity(0.1),
                        lineWidth: 0.75
                    )
            }
            .shadow(
                color: patch.isOn ? patch.tint.opacity(0.28) : .black.opacity(0.4),
                radius: 20,
                x: 0,
                y: 12
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(patch.title), \(patch.isOn ? "on" : "off")")
    }
}

struct GlassPresetCard: View {
    let preset: GlassPreset
    let isOn: Bool
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                isOn ? accent.opacity(0.22) : Color.white.opacity(0.1),
                                Color.white.opacity(0.028)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                Circle()
                    .fill(preset.tint.opacity(0.5))
                    .frame(width: 100, height: 100)
                    .blur(radius: 22)
                    .offset(x: 92, y: -44)

                VStack(alignment: .leading, spacing: 0) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(preset.tint.opacity(0.14))
                        Image(systemName: preset.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(preset.tint)
                    }
                    .frame(width: 28, height: 28)
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(preset.tint.opacity(0.22), lineWidth: 0.5)
                    }

                    Spacer(minLength: 6)

                    Text(preset.title)
                        .font(.system(size: 11.5, weight: .bold))
                        .tracking(-0.15)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(preset.detail)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.36))
                        .lineLimit(1)
                        .padding(.top, 2)
                }
                .padding(11)

                if isOn {
                    ZStack {
                        Circle().fill(Color.black.opacity(0.62))
                        Circle().strokeBorder(accent.opacity(0.55), lineWidth: 0.5)
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundStyle(accent)
                    }
                    .frame(width: 17, height: 17)
                    .shadow(color: accent.opacity(0.35), radius: 6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(9)
                }
            }
            .frame(width: 132, height: 88)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(isOn ? accent.opacity(0.44) : Color.white.opacity(0.09), lineWidth: 0.75)
            }
            .shadow(color: isOn ? accent.opacity(0.25) : .black.opacity(0.3), radius: 16, x: 0, y: 10)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(preset.title), \(preset.detail)")
    }
}



struct HoloOverlay: View {
    let accent: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7) / 7
                var y: CGFloat = 0
                while y < size.height {
                    let rect = CGRect(x: 0, y: y, width: size.width, height: 1)
                    context.fill(Path(rect), with: .color(accent.opacity(0.14)))
                    y += 5
                }
                let bandHeight = size.height * 0.3
                let bandY = phase * (size.height + bandHeight) - bandHeight
                let band = CGRect(x: 0, y: bandY, width: size.width, height: bandHeight)
                context.fill(
                    Path(band),
                    with: .linearGradient(
                        Gradient(colors: [accent.opacity(0), accent.opacity(0.2), accent.opacity(0)]),
                        startPoint: CGPoint(x: 0, y: band.minY),
                        endPoint: CGPoint(x: 0, y: band.maxY)
                    )
                )
            }
            .blendMode(.screen)
        }
        .allowsHitTesting(false)
    }
}

