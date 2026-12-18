import Foundation
import UIKit

// MARK: - Models

/// Equipment slots the profile exposes. The order drives the badge placement
/// on the 3D stage and the sort order of the outfit list.
enum PlayerOutfitSlot: String, CaseIterable, Identifiable, Codable {
    case hair
    case face
    case mask
    case top
    case pants
    case shoes
    case pin
    case title
    case other

    var id: String { rawValue }

    var localizationKey: String { "intel.slot.\(rawValue)" }

    /// Badge anchor on the stage, as a fraction of the viewport. Values are
    /// hand-tuned against the bundled meshes: head high, feet low, and the
    /// sides alternate so a badge never covers the torso.
    var stageAnchor: CGPoint? {
        switch self {
        case .hair: return CGPoint(x: 0.24, y: 0.14)
        case .face: return CGPoint(x: 0.76, y: 0.20)
        case .mask: return CGPoint(x: 0.22, y: 0.31)
        case .top: return CGPoint(x: 0.78, y: 0.42)
        case .pants: return CGPoint(x: 0.22, y: 0.60)
        case .shoes: return CGPoint(x: 0.78, y: 0.80)
        case .pin, .title, .other: return nil
        }
    }
}

struct PlayerOutfitItem: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let slot: PlayerOutfitSlot
    let rarity: String
    let likes: Int
    let iconURL: URL?
    let modelURL: URL?
    let has3D: Bool
}

struct PlayerIntelProfile: Identifiable, Hashable, Codable {
    let uid: String
    let nickname: String
    let region: String
    let level: Int
    let likes: Int
    let rank: String?
    let rankPoints: Int?
    let avatarURL: URL?
    /// The edge worker's assembled outfit GLB: avatar body, compatible
    /// clothing and face paint already merged and mirrored.
    let outfitURL: URL?
    let updatedAt: String?

    var id: String { uid }
}

/// One row from the profile page's detail tables (account, indicators). The
/// label is already localised by the page, so it is shown verbatim.
struct PlayerStatLine: Identifiable, Codable, Hashable {
    let label: String
    let value: String

    var id: String { label }
}

/// One discipline's rank card: current standing plus its peak. `iconURL` is the
/// real game emblem the profile page renders for that rank.
struct PlayerRankLine: Codable, Hashable {
    var rank: String = ""
    var points: String = ""
    var bestRank: String = ""
    var bestValue: String = ""
    var iconURL: URL?
}

/// One titled `dl` block from the profile page: account, clan, extra data.
struct PlayerStatSection: Identifiable, Codable, Hashable {
    var title: String
    var rows: [PlayerStatLine]

    var id: String { title }
}

/// One game mode's performance block (Solo, Duo, Squad): headline win rate,
/// three highlights and every published row beneath them.
struct PlayerModeStats: Identifiable, Codable, Hashable {
    var mode: String
    var headline: String
    var highlights: [PlayerStatLine]
    var rows: [PlayerStatLine]

    var id: String { mode }
}

/// Everything the public profile page publishes about a player: level and
/// experience, likes, both rank ladders with their peaks, the special role, the
/// match totals, every mode block and every titled detail table.
struct PlayerGameStats: Codable, Hashable {
    var level: String = ""
    var experience: String = ""
    var likes: String = ""
    var battleRoyale: PlayerRankLine?
    var clashSquad: PlayerRankLine?
    var role: String?
    var roleGroup: String?
    var account: [PlayerStatLine] = []
    var indicators: [PlayerStatLine] = []
    /// Optional so rosters saved by the earlier parser still decode.
    var sections: [PlayerStatSection]?
    var modes: [PlayerModeStats]?
    var totals: [PlayerStatLine]?

    var isEmpty: Bool {
        level.isEmpty && experience.isEmpty && likes.isEmpty
            && battleRoyale == nil && clashSquad == nil
            && account.isEmpty && indicators.isEmpty
            && (sections?.isEmpty ?? true)
            && (modes?.isEmpty ?? true)
            && (totals?.isEmpty ?? true)
    }
}

/// One row in the player roster. A row exists from the moment an ID is added,
/// so one failure never clears the rest.
struct PlayerIntelEntry: Identifiable, Codable, Equatable {
    let uid: String
    var profile: PlayerIntelProfile?
    var items: [PlayerOutfitItem]
    var stats: PlayerGameStats?
    var outfitFailed: Bool
    var errorKey: String?
    var isLoading: Bool

    var id: String { uid }
}

/// The player currently picked in the outfit roster, resolved to the single
/// assembled outfit Home renders on its rotating stage.
struct SelectedPlayerOutfit: Equatable {
    let uid: String
    let nickname: String
    let outfitURL: URL
}

/// The roster survives launches. Cached garment files live in Caches and may
/// be evicted; the stage downloads them again when a player is selected.
enum PlayerRosterStore {
    /// Versioned because items stored by the removed web-scraping lookup do
    /// not match the current profile/item schema.
    private static let key = "player_intel_roster_v2"
    /// Shared by the outfit lookup card and Home's hero stage.
    static let selectedUIDKey = "intel_last_uid"

    static func load() -> [PlayerIntelEntry] {
        UserDefaults.standard.removeObject(forKey: "player_intel_roster_v1")
        guard let data = UserDefaults.standard.data(forKey: key),
              let entries = try? JSONDecoder().decode([PlayerIntelEntry].self, from: data)
        else {
            return []
        }
        return entries.map { entry in
            var restored = entry
            restored.isLoading = false
            return restored
        }
    }

    static func save(_ entries: [PlayerIntelEntry]) {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        UserDefaults.standard.set(data, forKey: key)
        // Home is a sibling tab; it follows roster saves (new profile,
        // refreshed outfit URL, removed player) instead of polling.
        let notify = {
            NotificationCenter.default.post(name: .playerIntelRosterDidChange, object: nil)
        }
        if Thread.isMainThread {
            notify()
        } else {
            DispatchQueue.main.async(execute: notify)
        }
    }

    /// The selected player's complete FFHub outfit URL, if the roster already
    /// holds a loaded profile for it.
    static func selectedOutfit() -> SelectedPlayerOutfit? {
        let uid = UserDefaults.standard.string(forKey: selectedUIDKey) ?? ""
        let entries = load()
        guard let entry = entries.first(where: { $0.uid == uid }) ?? entries.first,
              let profile = entry.profile,
              let url = profile.outfitURL
        else {
            return nil
        }
        return SelectedPlayerOutfit(uid: entry.uid, nickname: profile.nickname, outfitURL: url)
    }
}

extension Notification.Name {
    /// Posted on the main queue after the player roster is persisted.
    static let playerIntelRosterDidChange = Notification.Name("spotifyexternal.playerIntelRosterDidChange")
}

enum PlayerIntelError: Error {
    case invalidID
    case notFound
    case offline
    case service
    case outfitUnavailable

    /// Views localise; the service only reports which sentence applies.
    var messageKey: String {
        switch self {
        case .invalidID: return "intel.error_invalid"
        case .notFound: return "intel.error_not_found"
        case .outfitUnavailable: return "intel.error_outfit"
        case .offline, .service: return "intel.error_network"
        }
    }
}

struct PlayerIntelSnapshot {
    let profile: PlayerIntelProfile
    let items: [PlayerOutfitItem]
}

// MARK: - Profile lookup

/// The player-intel edge resolves the region automatically (BR → SG → IND),
/// reads the public profile from API Hub, and maps the equipped item IDs
/// against the shared FFHub catalogue. Provider credentials stay on the Worker.
actor PlayerIntelService {
    static let shared = PlayerIntelService()

    /// Four concurrent lookups keep a roster quick without hammering the edge
    /// on a cold launch.
    private static let gate = AsyncGate(value: 4)

    private let endpoint = ExternalConfig.playerIntelEndpoint
    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 45
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: configuration)
    }

    func lookup(uid rawUID: String) async throws -> PlayerIntelSnapshot {
        let uid = rawUID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (5...15).contains(uid.count), uid.allSatisfy(\.isNumber) else {
            throw PlayerIntelError.invalidID
        }

        let gate = Self.gate
        await gate.wait()
        defer { Task { await gate.signal() } }

        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw PlayerIntelError.service
        }
        components.queryItems = [URLQueryItem(name: "uid", value: uid)]
        guard let url = components.url else { throw PlayerIntelError.service }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("SpotifyExternal/1.0", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PlayerIntelError.offline
        }

        guard let http = response as? HTTPURLResponse else {
            throw PlayerIntelError.service
        }

        switch http.statusCode {
        case 200:
            break
        case 400:
            throw PlayerIntelError.invalidID
        case 404:
            throw PlayerIntelError.notFound
        default:
            throw PlayerIntelError.service
        }

        let payload: RemoteProfile
        do {
            payload = try JSONDecoder().decode(RemoteProfile.self, from: data)
        } catch {
            throw PlayerIntelError.service
        }
        return Self.snapshot(from: payload, fallbackUID: uid)
    }

    private static func snapshot(from payload: RemoteProfile, fallbackUID: String) -> PlayerIntelSnapshot {
        let uid = payload.uid.isEmpty ? fallbackUID : payload.uid
        let account = payload.account?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let providerRegion = payload.region?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayRegion = (account.isEmpty ? providerRegion : account).uppercased()
        let nickname = (payload.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let profile = PlayerIntelProfile(
            uid: uid,
            nickname: nickname.isEmpty ? "UID \(uid)" : nickname,
            region: displayRegion,
            level: payload.level ?? 0,
            likes: payload.likes ?? 0,
            rank: payload.rank,
            rankPoints: payload.rankPoints,
            avatarURL: payload.avatarUrl.flatMap(URL.init(string:)),
            outfitURL: payload.outfit.flatMap(URL.init(string:)),
            updatedAt: payload.at
        )

        let items = (payload.items ?? []).enumerated().map { index, remote in
            let slot = PlayerOutfitSlot(rawValue: remote.slot ?? "other") ?? .other
            let modelURL = remote.model.flatMap(URL.init(string:))
            return (
                index,
                PlayerOutfitItem(
                    id: remote.id.isEmpty ? "\(uid)-\(index)" : remote.id,
                    name: remote.name ?? remote.id,
                    slot: slot,
                    rarity: remote.rarity ?? "",
                    likes: remote.likes ?? 0,
                    iconURL: remote.icon.flatMap(URL.init(string:)),
                    modelURL: modelURL,
                    has3D: remote.has3D ?? (modelURL != nil)
                )
            )
        }
        .sorted { lhs, rhs in
            let left = PlayerOutfitSlot.allCases.firstIndex(of: lhs.1.slot) ?? 99
            let right = PlayerOutfitSlot.allCases.firstIndex(of: rhs.1.slot) ?? 99
            if left != right { return left < right }
            return lhs.1.name.localizedCaseInsensitiveCompare(rhs.1.name) == .orderedAscending
        }
        .map { $0.1 }

        return PlayerIntelSnapshot(profile: profile, items: items)
    }

    private struct RemoteProfile: Decodable {
        let uid: String
        let region: String?
        let account: String?
        let nickname: String?
        let avatarUrl: String?
        let outfit: String?
        let level: Int?
        let likes: Int?
        let rank: String?
        let rankPoints: Int?
        let at: String?
        let items: [RemoteItem]?
    }

    private struct RemoteItem: Decodable {
        let id: String
        let name: String?
        let slot: String?
        let rarity: String?
        let likes: Int?
        let icon: String?
        let model: String?
        let has3D: Bool?
    }
}
