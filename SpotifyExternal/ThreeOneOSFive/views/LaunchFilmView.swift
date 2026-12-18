import AVFoundation
import SwiftUI
import UIKit

/// The entry point of the app is the film, not a splash logo. `externalios.mp4`
/// plays once, edge to edge, then hands the screen to the shell. A tap skips;
/// Reduce Motion and a missing file both fall through to the static mark.
struct LaunchFilmView: View {
    var onFinished: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var playback = LaunchVideoPlayback()
    @State private var didFinish = false
    @State private var contentVisible = false
    @State private var timeoutWorkItem: DispatchWorkItem?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if reduceMotion || !playback.hasVideo {
                LaunchFilmMark()
                    .transition(.opacity)
            } else {
                LaunchPlayerLayer(player: playback.player)
                    .ignoresSafeArea()
            }

            VStack {
                Spacer()
                VStack(spacing: 12) {
                    HStack(spacing: 10) {
                        ExternalMark(size: 26)
                        Text(ExternalConfig.brandName)
                            .font(.system(size: 15, weight: .semibold, design: .default))
                            .tracking(0.6)
                            .foregroundStyle(.white)
                    }
                    .opacity(playback.hasVideo && !reduceMotion ? 0.92 : 0)

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.18))
                            .frame(width: 132, height: 3)
                        Capsule()
                            .fill(AppPalette.brand)
                            .frame(width: 132 * playback.progress, height: 3)
                    }
                    .opacity(playback.hasVideo && !reduceMotion ? 1 : 0)
                }
                .padding(.bottom, 54)
            }
            .opacity(contentVisible ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear {
            playback.start()
            withAnimation(.easeOut(duration: 0.35).delay(0.15)) {
                contentVisible = true
            }
            let item = DispatchWorkItem { finish() }
            timeoutWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.2, execute: item)
        }
        .onDisappear {
            timeoutWorkItem?.cancel()
            playback.stop()
        }
        .onReceive(playback.$didFinish) { finished in
            if finished { finish() }
        }
        .statusBarHidden()
    }

    private func finish() {
        guard !didFinish else { return }
        didFinish = true
        timeoutWorkItem?.cancel()
        playback.stop()
        onFinished()
    }
}

private struct LaunchFilmMark: View {
    @State private var progress: CGFloat = 0

    var body: some View {
        VStack(spacing: 22) {
            ExternalMark(size: 92)
                .scaleEffect(progress > 0 ? 1 : 0.9)
                .opacity(progress > 0 ? 1 : 0)
            Text(ExternalConfig.brandName)
                .font(.system(size: 22, weight: .semibold, design: .default))
                .tracking(0.6)
                .foregroundStyle(.white)
                .opacity(progress > 0 ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.86)) {
                progress = 1
            }
        }
    }
}

// MARK: - Playback

private final class LaunchVideoPlayback: ObservableObject {
    @Published private(set) var progress: CGFloat = 0
    @Published var didFinish = false
    @Published private(set) var hasVideo = false

    let player = AVPlayer()
    private var endObserver: NSObjectProtocol?
    private var timeObserver: Any?
    private var wasPlaying = false

    init() {
        guard let url = Bundle.main.url(
            forResource: ExternalConfig.launchVideoName,
            withExtension: "mp4"
        ) else { return }

        let item = AVPlayerItem(url: url)
        player.replaceCurrentItem(with: item)
        player.isMuted = true
        player.actionAtItemEnd = .pause
        hasVideo = true

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            self?.didFinish = true
        }

        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.05, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            guard let self else { return }
            let total = item.duration.seconds
            guard total.isFinite, total > 0 else { return }
            self.progress = CGFloat(min(max(time.seconds / total, 0), 1))
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(didEnterBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(willEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
    }

    func start() {
        player.seek(to: .zero)
        player.play()
        wasPlaying = true
    }

    func stop() {
        wasPlaying = false
        player.pause()
    }

    @objc private func didEnterBackground() {
        wasPlaying = player.timeControlStatus == .playing
        player.pause()
    }

    @objc private func willEnterForeground() {
        if wasPlaying { player.play() }
    }

    deinit {
        if let endObserver {
            NotificationCenter.default.removeObserver(endObserver)
        }
        if let timeObserver {
            player.removeTimeObserver(timeObserver)
        }
        NotificationCenter.default.removeObserver(self)
    }
}

private struct LaunchPlayerLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> LaunchPlayerUIView {
        let view = LaunchPlayerUIView()
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspect
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: LaunchPlayerUIView, context: Context) {
        uiView.playerLayer.player = player
    }
}

private final class LaunchPlayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}
