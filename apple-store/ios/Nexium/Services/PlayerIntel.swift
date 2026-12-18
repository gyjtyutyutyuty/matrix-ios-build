import Foundation

// MARK: - Models

/// Equipment slots the public profile exposes. The order drives the item grid.
enum PlayerOutfitSlot: String, CaseIterable, Codable, Identifiable {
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

    var title: String {
        switch self {
        case .hair: return "Cabello"
        case .face: return "Rostro"
        case .mask: return "Máscara"
        case .top: return "Torso"
        case .pants: return "Pantalón"
        case .shoes: return "Zapatos"
        case .pin: return "Pin"
        case .title: return "Título"
        case .other: return "Extra"
        }
    }

    var symbol: String {
        switch self {
        case .hair: return "comb.fill"
        case .face: return "face.smiling"
        case .mask: return "theatermasks.fill"
        case .top: return "tshirt.fill"
        case .pants: return "figure.walk"
        case .shoes: return "shoe.fill"
        case .pin: return "sparkle"
        case .title: return "textformat"
        case .other: return "square.grid.2x2"
        }
    }

    var sortIndex: Int {
        Self.allCases.firstIndex(of: self) ?? Self.allCases.count
    }
}

struct PlayerOutfitItem: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let name: String
    let slot: PlayerOutfitSlot
    let rarity: String
    let likes: Int
    let iconURL: URL?
    let modelURL: URL?
    let has3D: Bool
}

struct PlayerIntelProfile: Identifiable, Codable, Hashable, Sendable {
    let uid: String
    let nickname: String
    let region: String
    let level: Int
    let likes: Int
    let rank: String?
    let rankPoints: Int?
    let avatarURL: URL?
    /// The edge's assembled outfit GLB: avatar body, compatible clothing and
    /// face paint already merged and mirrored.
    let outfitURL: URL?
    let updatedAt: String?

    var id: String { uid }

    var rankSummary: String {
        guard let rank, !rank.isEmpty else { return "—" }
        guard let rankPoints else { return rank }
        return "\(rank) · \(rankPoints)"
    }
}

struct PlayerIntelSnapshot: Codable, Equatable, Sendable {
    let profile: PlayerIntelProfile
    let items: [PlayerOutfitItem]
}

/// One pushed snapshot from the edge watch stream plus the etag to resume
/// from on reconnect.
struct PlayerIntelUpdate: Sendable {
    let snapshot: PlayerIntelSnapshot
    let etag: String
}

/// Keeps the last resolved player for the selected UID so Home can paint the
/// cached outfit before the network answers. UID and region stay owned by Prefs.
enum PlayerIntelCache {
    private static let key = "matrix.player.intel.snapshot.v1"

    static func load(uid: String) -> PlayerIntelSnapshot? {
        guard
            let data = UserDefaults.standard.data(forKey: key),
            let snapshot = try? JSONDecoder().decode(PlayerIntelSnapshot.self, from: data),
            snapshot.profile.uid == uid
        else {
            return nil
        }
        return snapshot
    }

    static func save(_ snapshot: PlayerIntelSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}

// MARK: - Errors

enum PlayerIntelError: LocalizedError {
    case invalidID
    case notFound
    case outfitUnavailable
    case rateLimited
    case offline
    case service
    case unsupported
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .invalidID:
            return "UID inválido. Debe tener de 5 a 15 dígitos."
        case .notFound:
            return "No se encontró ese UID en Free Fire."
        case .outfitUnavailable:
            return "Ese jugador no tiene outfit disponible."
        case .rateLimited:
            return "El servicio está limitando consultas. Reintenta en un momento."
        case .offline:
            return "Sin conexión con el servicio de jugadores."
        case .service:
            return "El servicio de jugadores no respondió."
        case .unsupported:
            return "El servicio no soporta el seguimiento en vivo."
        case .invalidResponse:
            return "Respuesta ilegible del servicio de jugadores."
        }
    }
}

// MARK: - Lookup

/// Resolves a numeric Free Fire UID against the live player-intel edge. The
/// edge detects the region (BR -> SG -> IND), maps equipped item codes against
/// the FFHub catalogue and builds one assembled outfit GLB. Provider and
/// catalogue keys stay on the Worker; the client only carries public URLs.
actor PlayerIntelService {
    static let shared = PlayerIntelService()

    /// Built on demand so a malformed host/path table yields a reported
    /// service error instead of trapping during static initialisation.
    private static var profileEndpoint: URL? {
        URL(string: "https://\(S.playerIntelHost)\(S.playerIntelPath)")
    }

    private static var watchEndpoint: URL? {
        profileEndpoint?
            .deletingLastPathComponent()
            .appendingPathComponent("watch")
    }

    private static let gate = AsyncGate(value: 4)
    private let session: URLSession
    private let watchSession: URLSession

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        session = URLSession(configuration: configuration)

        let streaming = URLSessionConfiguration.ephemeral
        // The edge keeps the stream open for 45s with keepalives every 8s,
        // so the idle timeout must outlast one poll cycle.
        streaming.timeoutIntervalForRequest = 70
        streaming.timeoutIntervalForResource = 90
        streaming.requestCachePolicy = .reloadIgnoringLocalCacheData
        streaming.httpCookieAcceptPolicy = .never
        streaming.httpShouldSetCookies = false
        watchSession = URLSession(configuration: streaming)
    }

    func lookup(uid rawUID: String) async throws -> PlayerIntelSnapshot {
        let uid = rawUID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (5...15).contains(uid.count), uid.allSatisfy(Self.isDigit) else {
            throw PlayerIntelError.invalidID
        }

        let gate = Self.gate
        await gate.wait()
        defer { Task { await gate.signal() } }

        guard let endpoint = Self.profileEndpoint else {
            throw PlayerIntelError.service
        }
        guard var components = URLComponents(
            url: endpoint,
            resolvingAgainstBaseURL: false
        ) else {
            throw PlayerIntelError.service
        }
        components.queryItems = [URLQueryItem(name: "uid", value: uid)]
        guard let url = components.url else { throw PlayerIntelError.service }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("MATRIX-iOS/2.0", forHTTPHeaderField: "User-Agent")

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
        case 422:
            throw PlayerIntelError.outfitUnavailable
        case 429:
            throw PlayerIntelError.rateLimited
        default:
            throw PlayerIntelError.service
        }

        let payload: RemoteProfile
        do {
            payload = try JSONDecoder().decode(RemoteProfile.self, from: data)
        } catch {
            throw PlayerIntelError.invalidResponse
        }
        return Self.snapshot(from: payload, fallbackUID: uid)
    }

    /// Subscribes to the edge Server-Sent Events watcher. The Worker polls the
    /// provider while the connection is open and pushes a snapshot only when
    /// the equipped clothes (or profile) change. The stream closes after the
    /// Worker's ~45s lifetime; callers reconnect with the last etag.
    func watch(uid rawUID: String, since: String?) -> AsyncThrowingStream<PlayerIntelUpdate, Error> {
        AsyncThrowingStream { continuation in
            let task = Task { [weak self] in
                guard let self else {
                    continuation.finish()
                    return
                }
                do {
                    try await self.streamWatch(uid: rawUID, since: since) { update in
                        continuation.yield(update)
                    }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func streamWatch(
        uid rawUID: String,
        since: String?,
        onUpdate: @escaping @Sendable (PlayerIntelUpdate) -> Void
    ) async throws {
        let uid = rawUID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (5...15).contains(uid.count), uid.allSatisfy(Self.isDigit) else {
            throw PlayerIntelError.invalidID
        }
        guard let endpoint = Self.watchEndpoint else {
            throw PlayerIntelError.service
        }
        guard var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false) else {
            throw PlayerIntelError.service
        }
        var query = [URLQueryItem(name: "uid", value: uid)]
        let resumeETag = since?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !resumeETag.isEmpty {
            query.append(URLQueryItem(name: "since", value: resumeETag))
        }
        components.queryItems = query
        guard let url = components.url else { throw PlayerIntelError.service }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 70
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        request.setValue("MATRIX-iOS/2.0", forHTTPHeaderField: "User-Agent")
        if !resumeETag.isEmpty {
            request.setValue("\"\(resumeETag)\"", forHTTPHeaderField: "If-None-Match")
        }

        let bytes: URLSession.AsyncBytes
        let response: URLResponse
        do {
            (bytes, response) = try await watchSession.bytes(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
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
        case 404, 405:
            // An older edge without /watch: let the caller fall back to polling.
            throw PlayerIntelError.unsupported
        case 429:
            throw PlayerIntelError.rateLimited
        default:
            throw PlayerIntelError.service
        }

        let decoder = JSONDecoder()
        var event = ""
        var dataLines: [String] = []
        var lastEventID = ""

        func dispatch() throws {
            guard !dataLines.isEmpty else {
                event = ""
                return
            }
            let data = Data(dataLines.joined(separator: "\n").utf8)
            let currentEvent = event.isEmpty ? "message" : event
            let currentID = lastEventID
            event = ""
            dataLines = []

            switch currentEvent {
            case "profile":
                let payload = try decoder.decode(RemoteProfile.self, from: data)
                let snapshot = Self.snapshot(from: payload, fallbackUID: uid)
                let etag = payload.etag ?? currentID
                onUpdate(PlayerIntelUpdate(snapshot: snapshot, etag: etag))
            case "error":
                let payload = try? decoder.decode(WatchError.self, from: data)
                if payload?.status == 429 || payload?.error == "provider_rate_limited" {
                    throw PlayerIntelError.rateLimited
                }
                throw PlayerIntelError.service
            default:
                break
            }
        }

        do {
            for try await line in bytes.lines {
                if Task.isCancelled { throw CancellationError() }
                if line.isEmpty {
                    try dispatch()
                    continue
                }
                if line.hasPrefix(":") {
                    continue
                }
                let field: String
                let value: String
                if let colon = line.firstIndex(of: ":") {
                    field = String(line[..<colon])
                    var rest = String(line[line.index(after: colon)...])
                    if rest.hasPrefix(" ") { rest.removeFirst() }
                    value = rest
                } else {
                    field = line
                    value = ""
                }
                switch field {
                case "event":
                    event = value
                case "data":
                    dataLines.append(value)
                case "id":
                    lastEventID = value
                default:
                    break
                }
            }
            try dispatch()
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw error
        }
    }

    private struct WatchError: Decodable {
        let error: String?
        let status: Int?
    }

    private static func isDigit(_ character: Character) -> Bool {
        character.isASCII && character.isNumber
    }

    private static func snapshot(
        from payload: RemoteProfile,
        fallbackUID: String
    ) -> PlayerIntelSnapshot {
        let uid = payload.uid.flatMap { $0.isEmpty ? nil : $0 } ?? fallbackUID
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

        let items = (payload.items ?? [])
            .enumerated()
            .map { index, remote -> PlayerOutfitItem in
                let slot = PlayerOutfitSlot(rawValue: remote.slot ?? "other") ?? .other
                let modelURL = remote.model.flatMap(URL.init(string:))
                let identifier = remote.id.flatMap { $0.isEmpty ? nil : $0 } ?? "\(uid)-\(index)"
                return PlayerOutfitItem(
                    id: identifier,
                    name: remote.name ?? remote.id ?? identifier,
                    slot: slot,
                    rarity: remote.rarity ?? "",
                    likes: remote.likes ?? 0,
                    iconURL: remote.icon.flatMap(URL.init(string:)),
                    modelURL: modelURL,
                    has3D: remote.has3D ?? (modelURL != nil)
                )
            }
            .sorted { lhs, rhs in
                if lhs.slot.sortIndex != rhs.slot.sortIndex {
                    return lhs.slot.sortIndex < rhs.slot.sortIndex
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }

        return PlayerIntelSnapshot(profile: profile, items: items)
    }

    private struct RemoteProfile: Decodable {
        let uid: String?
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
        let etag: String?
        let items: [RemoteItem]?
    }

    private struct RemoteItem: Decodable {
        let id: String?
        let name: String?
        let slot: String?
        let rarity: String?
        let likes: Int?
        let icon: String?
        let model: String?
        let has3D: Bool?
    }
}

/// Small counting gate so a cold lookup or download does not open every
/// connection at once.
actor AsyncGate {
    private var available: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(value: Int) {
        available = max(1, value)
    }

    func wait() async {
        if available > 0 {
            available -= 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func signal() {
        if let waiter = waiters.first {
            waiters.removeFirst()
            waiter.resume()
        } else {
            available += 1
        }
    }
}
