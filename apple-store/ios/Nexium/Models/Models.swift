import Foundation

// MARK: - License

enum LicenseState: String {
    case active
    case unbound
    case deviceMismatch = "device_mismatch"
    case expired
    case invalid
    case offline
    case hostile

    var title: String {
        switch self {
        case .active: return "Activa"
        case .unbound: return "Sin activar"
        case .deviceMismatch: return "Otro dispositivo"
        case .expired: return "Vencida"
        case .invalid: return "Key inválida"
        case .offline: return "Sin conexión"
        case .hostile: return "Bloqueada"
        }
    }
}

struct LicenseSnapshot {
    var state: LicenseState
    var key: String
    var plan: String
    var expiresAt: Date?
    var daysLeft: Int
    var features: [String]
    var tokenID: String
    var verifiedAt: Date?

    static let empty = LicenseSnapshot(
        state: .unbound,
        key: "",
        plan: "",
        expiresAt: nil,
        daysLeft: 0,
        features: [],
        tokenID: "",
        verifiedAt: nil
    )

    var isActive: Bool { state == .active }

    var expiryText: String {
        guard let expiresAt else { return "—" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_ES")
        formatter.dateFormat = "d MMM yyyy"
        return formatter.string(from: expiresAt)
    }
}

// MARK: - Player

struct PlayerProfile: Decodable {
    struct Basic: Decodable {
        let nickname: String?
        let accountId: String?
        let region: String?
        let level: Int?
        let exp: Int?
        let liked: Int?
        let rank: Int?
        let rankingPoints: Int?
        let csRank: Int?
        let csRankingPoints: Int?
        let title: Int?
        let badgeId: Int?
    }

    struct Clan: Decodable {
        let clanName: String?
        let clanLevel: Int?
        let memberNum: Int?
        let captainId: String?
    }

    struct Pet: Decodable {
        let name: String?
        let level: Int?
        let exp: Int?
    }

    struct Social: Decodable {
        let signature: String?
        let language: String?
    }

    struct Credit: Decodable {
        let gold: Int?
        let diamond: Int?
    }

    let basic: Basic?
    let clan: Clan?
    let pet: Pet?
    let social: Social?
    let credit: Credit?
}

struct CareerStats: Decodable {
    let matches: Int?
    let wins: Int?
    let kills: Int?
    let deaths: Int?
    let headshots: Int?
    let damage: Int?
}

struct RankTier: Identifiable, Hashable {
    let id: String
    let name: String
    let asset: String
    let minPoints: Int

    static let all: [RankTier] = [
        RankTier(id: "bronce", name: "BRONCE", asset: "Rank-bronce", minPoints: 0),
        RankTier(id: "plata", name: "PLATA", asset: "Rank-plata", minPoints: 1000),
        RankTier(id: "oro", name: "ORO", asset: "Rank-oro", minPoints: 2000),
        RankTier(id: "platino", name: "PLATINO", asset: "Rank-platino", minPoints: 3000),
        RankTier(id: "diamante", name: "DIAMANTE", asset: "Rank-diamante", minPoints: 4000),
        RankTier(id: "maestro", name: "MAESTRO", asset: "Rank-maestro", minPoints: 5000),
        RankTier(id: "gran-maestro", name: "GRAN MAESTRO", asset: "Rank-gran-maestro", minPoints: 6000),
        RankTier(id: "heroico", name: "HEROICO", asset: "Rank-heroico", minPoints: 7000),
    ]

    static func forPoints(_ points: Int) -> RankTier {
        all.last { points >= $0.minPoints } ?? all[0]
    }

    /// The profile API reports a rank *code* (1-326), not RP. The web panel
    /// uses the same cutoffs: 300+ Heroico, 241+ Gran Maestro, 201+ Maestro,
    /// 161+ Diamante, 121+ Platino, 81+ Oro, 41+ Plata, else Bronce.
    static func forRankCode(_ code: Int) -> RankTier {
        switch code {
        case 300...: return all[7]
        case 241...: return all[6]
        case 201...: return all[5]
        case 161...: return all[4]
        case 121...: return all[3]
        case 81...: return all[2]
        case 41...: return all[1]
        default: return all[0]
        }
    }
}

// MARK: - Patches

/// A TryStore `.NEXIUM` package, imported from the TryStore aim catalogue.
///
/// The binary is not bundled in the IPA: the worker serves it after the usual
/// request signature, and the client verifies `sha256` before handing the file
/// to the share sheet.
struct AimPatch: Identifiable, Hashable, Decodable {
    let id: String
    let name: String
    let project: String
    let subtitle: String
    let detail: String
    let group: String
    let badge: String
    let file: String
    let size: Int
    let sha256: String
    let packageID: String
    let target: String
    let bundle: String
    let version: String
    let order: Int

    var isLoadout: Bool { group == "loadout" }

    var sizeText: String {
        let kilobytes = (size + 1023) / 1024
        return "\(kilobytes) KB"
    }
}

// MARK: - Commerce

struct StoreProduct: Identifiable, Hashable, Decodable {
    let id: String
    let name: String
    let subtitle: String
    let price: Int
    let tag: String?
    let glyph: String
}

struct CartLine: Identifiable, Hashable {
    let product: StoreProduct
    var quantity: Int
    var id: String { product.id }
    var total: Int { product.price * quantity }
}

// MARK: - Content

struct Tutorial: Identifiable, Hashable, Decodable {
    let id: String
    let title: String
    let subtitle: String
    let minutes: Int
    let level: String
    let points: [String]
}

struct NewsItem: Identifiable, Hashable, Decodable {
    let id: String
    let tag: String
    let title: String
    let body: String
    let date: String
}

struct SocialLink: Identifiable, Hashable, Decodable {
    let id: String
    let label: String
    let handle: String
    let glyph: String
    /// Direct destination. When nil the row copies the handle instead, which
    /// is the only option for channels that have no public URL.
    var url: String? = nil
}

// MARK: - Envelope

struct APIEnvelope<Payload: Decodable>: Decodable {
    let ok: Bool
    let code: String?
    let message: String?
    let data: Payload?
    let nonce: String?
    let signedAt: Int64?

    private enum CodingKeys: String, CodingKey {
        case ok, code, message, data, nonce
        case signedAt = "signed_at"
    }
}

struct LicensePayload: Decodable {
    let token: String?
    let state: String
    let key: String?
    let plan: String?
    let expires: Int64?
    let features: [String]?
    let serverTime: Int64?

    private enum CodingKeys: String, CodingKey {
        case token, state, key, plan, expires, features
        case serverTime = "server_time"
    }
}

struct PlayerPayload: Decodable {
    let profile: PlayerProfile?
    let career: CareerStats?
    let rankPoints: Int?
    let csPoints: Int?

    private enum CodingKeys: String, CodingKey {
        case profile, career
        case rankPoints = "rank_points"
        case csPoints = "cs_points"
    }
}
