import SwiftUI
import UIKit

@main
struct NexiumApp: App {
    @StateObject private var state = AppState()
    @StateObject private var prefs = Prefs.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(state)
                .environmentObject(prefs)
                .preferredColorScheme(.dark)
                .tint(Theme.blue)
                .onAppear { state.boot() }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            PlexusBackground()

            if state.introPending {
                IntroStage { state.introPending = false }
                    .transition(.opacity)
                    .zIndex(2)
            } else if state.updateRequired {
                UpdateGateView()
                    .transition(.opacity)
            } else if !state.ready {
                SplashView()
                    .transition(.opacity)
            } else if !state.unlocked {
                ActivationView()
                    .transition(.asymmetric(
                        insertion: .opacity,
                        removal: .opacity.combined(with: .scale(scale: 1.02))
                    ))
            } else {
                ShellView()
                    .transition(.opacity)
            }

            ToastOverlay(toast: state.toast)
        }
        .animation(.easeInOut(duration: 0.4), value: state.introPending)
        .animation(.easeInOut(duration: 0.35), value: state.ready)
        .animation(.easeInOut(duration: 0.35), value: state.unlocked)
        .animation(.easeInOut(duration: 0.35), value: state.updateRequired)
        .onOpenURL { state.handleURL($0) }
        .onAppear { state.consumePendingPatch() }
        .onReceive(NotificationCenter.default.publisher(for: PendingPatchStore.changed)) { _ in
            state.consumePendingPatch()
        }
        .onChange(of: phase) { _, next in
            if next == .active {
                state.syncEntitlement()
                state.consumePendingPatch()
            }
        }
    }
}

struct UpdateGateView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            NexiumMark(size: 52)
            VStack(spacing: 8) {
                Text("ACTUALIZACIÓN")
                    .font(Theme.body(10, weight: .heavy))
                    .tracking(3)
                    .foregroundStyle(Theme.blue)
                Text("Este build ya no es válido")
                    .font(Theme.display(24))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.center)
                Text("Instala la versión publicada en el canal oficial y vuelve a abrir MATRIX.")
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
            }
            Text("Build local \(BuildInfo.version)")
                .font(Theme.mono(10, weight: .regular))
                .foregroundStyle(Theme.textFaint)
            Spacer()
            PrimaryButton(title: "Ir al canal oficial", systemImage: "arrow.up.right") {
                Haptics.tap()
                if let url = URL(string: "https://discord.gg/yMFt4Bm6y") {
                    UIApplication.shared.open(url)
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 40)
        }
    }
}

struct SplashView: View {
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 22) {
            NexiumMark(size: 64)
                .scaleEffect(pulse ? 1.06 : 0.94)
                .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: pulse)
            VStack(spacing: 4) {
                Text("MATRIX")
                    .font(Theme.display(30))
                    .tracking(6)
                    .foregroundStyle(Theme.text)
                Text("IOS")
                    .font(Theme.body(10, weight: .semibold))
                    .tracking(6)
                    .foregroundStyle(Theme.textMuted)
            }
            ProgressView()
                .tint(Theme.ice)
                .scaleEffect(0.9)
        }
        .onAppear { pulse = true }
    }
}

struct ShellView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ZStack(alignment: .bottom) {
            screenContent
                .id(state.screen)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.22), value: state.screen)

            DockBar()
        }
        .overlay(alignment: .top) { TopScrim() }
        .sheet(item: $state.presentedSheet) { screen in
            SheetHost(screen: screen)
                .presentationDetents([.large])
                .presentationBackground(Theme.base.opacity(0.98))
                .presentationDragIndicator(.visible)
        }
    }

    @ViewBuilder
    private var screenContent: some View {
        switch state.screen {
        case .home: HomeView()
        case .panel: PanelView()
        case .intel: PlayerIntelView()
        case .stats: StatsView()
        case .store: StoreView()
        case .agresivos: AgresivosView()
        case .social: SocialView()
        case .tutoriales: TutorialsView()
        case .noticias: NewsView()
        case .settings: SettingsView()
        }
    }
}

/// Hides content that scrolls under the status bar. Without it the clock and
/// the notch sit on top of live text, which is what a broken header looks like.
struct TopScrim: View {
    var body: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [Theme.base, Theme.base.opacity(0.92), Theme.base.opacity(0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .frame(height: 78)
            .frame(maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
    }
}

struct SheetHost: View {
    let screen: Screen
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            PlexusBackground(intensity: 0.5)
            VStack(spacing: 0) {
                HStack {
                    Text(screen.title.uppercased())
                        .font(Theme.body(11, weight: .heavy))
                        .tracking(2)
                        .foregroundStyle(Theme.textMuted)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.text)
                            .padding(9)
                            .background(Circle().fill(Theme.surface))
                    }
                    .buttonStyle(PressStyle())
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 16)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        switch screen {
                        case .agresivos: AgresivosView()
                        case .social: SocialView()
                        case .tutoriales: TutorialsView()
                        case .noticias: NewsView()
                        default: EmptyView()
                        }
                    }
                    .padding(.bottom, 40)
                }
            }
        }
    }
}

struct DockBar: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Screen.dock) { item in
                let selected = state.screen == item
                Button {
                    Haptics.select()
                    state.screen = item
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 16, weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                        Text(item.title)
                            .font(Theme.body(8.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(selected ? Theme.ice : Theme.textFaint)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(selected ? Theme.blue.opacity(0.16) : .clear)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(selected ? Theme.blue.opacity(0.35) : .clear, lineWidth: 1)
                            )
                    )
                }
                .buttonStyle(PressStyle(scale: 0.94))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(Theme.strokeStrong, lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.5), radius: 24, y: 12)
        )
        .padding(.horizontal, 26)
        .padding(.bottom, 10)
    }
}
