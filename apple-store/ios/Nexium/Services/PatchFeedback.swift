import AVFoundation
import UIKit

/// Apply and restore feedback, copied from TryStore: the two sounds are the
/// same `PatchActivated` / `PatchDeactivated` data sets, played through the
/// ambient session so the music keeps going.
///
/// A clip is optional. If `apply.mp4` / `restore.mp4` (or the same names with
/// `.mov`) are added to the bundle, the matching one plays once over the panel
/// while the package is written. Without a clip the sound alone plays.
@MainActor
enum PatchFeedback {
    private static var player: AVAudioPlayer?

    private static let clips: [String: String] = [
        "apply": "apply",
        "restore": "restore",
    ]

    static func apply() {
        play(enabled: true)
        playClip(named: clips["apply"] ?? "apply")
    }

    static func restore() {
        play(enabled: false)
        playClip(named: clips["restore"] ?? "restore")
    }

    private static func play(enabled: Bool) {
        let resource = enabled ? "PatchActivated" : "PatchDeactivated"
        guard let asset = NSDataAsset(name: resource) else { return }
        activateAmbient()
        do {
            player?.stop()
            let next = try AVAudioPlayer(data: asset.data)
            next.prepareToPlay()
            player = next
            next.play()
        } catch {
            player = nil
        }
    }

    private static func activateAmbient() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)
    }

    private static func playClip(named name: String) {
        guard
            let url = Bundle.main.url(forResource: name, withExtension: "mp4")
                ?? Bundle.main.url(forResource: name, withExtension: "mov")
        else {
            return
        }
        guard
            let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow)
        else {
            return
        }

        let layer = AVPlayerLayer()
        layer.player = AVPlayer(url: url)
        layer.videoGravity = .resizeAspectFill
        layer.frame = window.bounds

        let overlay = UIView(frame: window.bounds)
        overlay.backgroundColor = .clear
        overlay.isUserInteractionEnabled = false
        overlay.layer.addSublayer(layer)
        window.addSubview(overlay)

        let item = layer.player?.currentItem
        layer.player?.play()

        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { _ in
            Task { @MainActor in
                overlay.removeFromSuperview()
                layer.player?.pause()
                layer.removeFromSuperlayer()
            }
        }
    }
}
