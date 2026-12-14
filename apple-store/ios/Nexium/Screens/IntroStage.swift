import AVFoundation
import SwiftUI
import UIKit

/// Cold-launch intro.
///
/// `AppState.introPending` lives on the singleton, so this plays the first time
/// the process draws and never again: leaving to the Home Screen and coming
/// back does not replay it. A deep link or an Atajos request clears the flag
/// before the frame is drawn, because a queued patch must not wait for the clip.
struct IntroStage: View {
    var onFinish: () -> Void

    @State private var player = AVPlayer()
    @State private var fading = false
    @State private var showSkip = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            IntroVideoLayer(player: player)
                .ignoresSafeArea()

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Button(action: finish) {
                        Text("SALTAR")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(1.6)
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(
                                Capsule().fill(.black.opacity(0.35))
                                    .overlay(Capsule().stroke(.white.opacity(0.22), lineWidth: 0.8))
                            )
                    }
                    .buttonStyle(.plain)
                    .opacity(showSkip ? 1 : 0)
                    .animation(.easeInOut(duration: 0.35), value: showSkip)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 34)
            }
        }
        .opacity(fading ? 0 : 1)
        .onAppear(perform: start)
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            // A background pause must not leave the intro frozen on return.
            guard !fading, player.currentItem != nil else { return }
            if player.timeControlStatus != .playing { player.play() }
        }
        .onDisappear { player.pause() }
    }

    private func start() {
        guard let url = Bundle.main.url(forResource: "Intro", withExtension: "mp4") else {
            onFinish()
            return
        }
        // The clip carries an audio track. `.playback` keeps it audible even
        // with the ring switch on silent, which is how a cold-start intro is
        // expected to behave; the session is released when the clip ends.
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback)
            try session.setActive(true)
        } catch {
            Diagnostics.log(.app, "intro: sesión de audio sin activar · \(error.localizedDescription)")
        }
        player.isMuted = false
        player.actionAtItemEnd = .pause
        player.replaceCurrentItem(with: AVPlayerItem(url: url))
        player.play()

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { showSkip = true }
        // The clip is 9.2 s. This is the backstop for a decoder that never
        // sends the end notification (interrupted background, missing codec).
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) { finish() }

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { _ in finish() }
    }

    private func finish() {
        guard !fading else { return }
        fading = true
        player.pause()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { onFinish() }
    }
}

private final class IntroPlayerView: UIView {
    override static var layerClass: AnyClass { AVPlayerLayer.self }

    var playerLayer: AVPlayerLayer {
        // `layerClass` guarantees this cast.
        layer as! AVPlayerLayer
    }
}

private struct IntroVideoLayer: UIViewRepresentable {
    let player: AVPlayer

    func makeUIView(context: Context) -> IntroPlayerView {
        let view = IntroPlayerView()
        view.backgroundColor = .black
        view.playerLayer.player = player
        view.playerLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: IntroPlayerView, context: Context) {
        if view.playerLayer.player !== player {
            view.playerLayer.player = player
        }
    }
}
