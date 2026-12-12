import Foundation
import Combine

/// Lightweight settings store. Nothing security-relevant lives here; the
/// license and device identity live in the Keychain.
final class Prefs: ObservableObject {
    static let shared = Prefs()

    private enum Key {
        static let reduceMotion = "nexium.pref.reduceMotion"
        static let contrast = "nexium.pref.contrast"
        static let haptics = "nexium.pref.haptics"
        static let uid = "nexium.player.uid"
        static let region = "nexium.player.region"
    }

    private let defaults: UserDefaults

    @Published var reduceMotion: Bool {
        didSet { defaults.set(reduceMotion, forKey: Key.reduceMotion) }
    }
    @Published var highContrast: Bool {
        didSet { defaults.set(highContrast, forKey: Key.contrast) }
    }
    @Published var hapticsEnabled: Bool {
        didSet { defaults.set(hapticsEnabled, forKey: Key.haptics) }
    }
    @Published var uid: String {
        didSet { defaults.set(uid, forKey: Key.uid) }
    }
    @Published var region: String {
        didSet { defaults.set(region, forKey: Key.region) }
    }

    private init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reduceMotion = defaults.bool(forKey: Key.reduceMotion)
        highContrast = defaults.bool(forKey: Key.contrast)
        hapticsEnabled = defaults.object(forKey: Key.haptics) as? Bool ?? true
        uid = defaults.string(forKey: Key.uid) ?? "2579249340"
        region = defaults.string(forKey: Key.region) ?? "BD"
    }

    func clearContentCache() {
        URLCache.shared.removeAllCachedResponses()
        let cacheRoot = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        guard let cacheRoot else { return }
        let contents = (try? FileManager.default.contentsOfDirectory(at: cacheRoot, includingPropertiesForKeys: nil)) ?? []
        for url in contents {
            try? FileManager.default.removeItem(at: url)
        }
    }

    func storageFootprint() -> String {
        guard let root = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return "—"
        }
        var total: Int64 = 0
        if let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.fileSizeKey]) {
            for case let url as URL in enumerator {
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                total += Int64(size)
            }
        }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: total)
    }
}
