import Foundation
import UIKit

/// Live player data. The Free Fire upstream call happens on our server, so the
/// device never talks to a third party and the API key never ships in the app.
final class PlayerService {
    static let shared = PlayerService()

    private let client = APIClient.shared
    private let imageCache = NSCache<NSString, UIImage>()

    struct Snapshot {
        var profile: PlayerProfile?
        var career: CareerStats?
        var rankPoints: Int
        var csPoints: Int
        var rankCode: Int?
        var csRankCode: Int?
        var fetchedAt: Date
    }

    func fetch(uid: String, region: String, licenseKey: String) async throws -> Snapshot {
        let trimmed = uid.filter { $0.isNumber }
        guard trimmed.count >= 6, trimmed.count <= 12 else {
            throw APIError.envelope("UID inválido.")
        }
        let area = region.uppercased().filter { $0.isLetter }
        guard area.count == 2 else {
            throw APIError.envelope("Región inválida.")
        }

        var components = URLComponents()
        components.path = S.playerPath
        components.queryItems = [
            URLQueryItem(name: "uid", value: trimmed),
            URLQueryItem(name: "region", value: area),
        ]
        guard let path = components.string else {
            throw APIError.envelope("Consulta inválida.")
        }

        let payload: PlayerPayload = try await client.request(
            path: path,
            licenseKey: licenseKey
        )

        return Snapshot(
            profile: payload.profile,
            career: payload.career,
            rankPoints: payload.rankPoints ?? payload.profile?.basic?.rankingPoints ?? 0,
            csPoints: payload.csPoints ?? payload.profile?.basic?.csRankingPoints ?? 0,
            rankCode: payload.profile?.basic?.rank,
            csRankCode: payload.profile?.basic?.csRank,
            fetchedAt: Date()
        )
    }

    /// Signed banner fetch. The upstream key stays on the worker, so the
    /// client receives bytes, never a redirect with credentials in the URL.
    func banner(uid: String, licenseKey: String) async -> UIImage? {
        let trimmed = uid.filter { $0.isNumber }
        guard trimmed.count >= 6, !licenseKey.isEmpty else { return nil }
        let cacheKey = "\(trimmed)|\(licenseKey)" as NSString
        if let cached = imageCache.object(forKey: cacheKey) { return cached }

        var components = URLComponents()
        components.path = S.bannerPath
        components.queryItems = [URLQueryItem(name: "uid", value: trimmed)]
        guard let path = components.string else { return nil }

        guard
            let data = try? await APIClient.shared.signedData(path: path, licenseKey: licenseKey),
            let image = UIImage(data: data)
        else {
            return nil
        }
        imageCache.setObject(image, forKey: cacheKey, cost: data.count)
        return image
    }

    // MARK: - Derived presentation values

    static func winRate(career: CareerStats?) -> Double {
        guard let matches = career?.matches, matches > 0, let wins = career?.wins else { return 0 }
        return Double(wins) / Double(matches) * 100
    }

    static func killDeath(career: CareerStats?) -> Double {
        guard let deaths = career?.deaths, deaths > 0, let kills = career?.kills else { return 0 }
        return Double(kills) / Double(deaths)
    }

    static func damagePerMatch(career: CareerStats?) -> Double {
        guard let matches = career?.matches, matches > 0, let damage = career?.damage else { return 0 }
        return Double(damage) / Double(matches)
    }
}

/// Haptics honour the user preference stored with the rest of the settings.
enum Haptics {
    static func tap() {
        guard Prefs.shared.hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func select() {
        guard Prefs.shared.hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    static func success() {
        guard Prefs.shared.hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        guard Prefs.shared.hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    static func error() {
        guard Prefs.shared.hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
