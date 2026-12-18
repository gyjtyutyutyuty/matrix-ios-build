import Foundation

enum APIError: LocalizedError {
    case transport(String)
    case http(Int)
    case envelope(String)
    case decoding(String)
    case signature
    case blocked

    var errorDescription: String? {
        switch self {
        case .transport(let detail): return "Sin conexión con el servidor. \(detail)"
        case .http(let code): return "El servidor respondió \(code)."
        case .envelope(let code): return code
        case .decoding(let detail): return "Respuesta ilegible. \(detail)"
        case .signature: return "Firma de respuesta inválida."
        case .blocked: return "Entorno no verificado. Activación rechazada."
        }
    }
}

/// HTTPS client with pinning, request signing and envelope checking.
final class APIClient {
    static let shared = APIClient()

    private let base: URL?
    private let session: URLSession
    private let replayLock = NSLock()
    private var seenNonces: [String] = []

    private init() {
        // The host never ships as plaintext; `S.apiHost` is decoded from its
        // salted literal in Obfs.swift.
        base = URL(string: "https://\(S.apiHost)")
        session = PinnedSessionDelegate.makeSession()
    }

    var host: String { base?.host ?? S.apiHost }

    func request<T: Decodable>(
        path: String,
        method: String = "GET",
        body: Data? = nil,
        licenseKey: String = ""
    ) async throws -> T {
        guard let baseURL = base, let url = URL(string: path, relativeTo: baseURL) else {
            throw APIError.transport("URL inválida")
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(BuildInfo.userAgent, forHTTPHeaderField: "User-Agent")

        let headers = RequestSigner.headers(
            method: method,
            path: url.path,
            body: body ?? Data(),
            licenseKey: licenseKey
        )
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw APIError.transport(error.localizedDescription)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport("respuesta no HTTP")
        }

        if http.statusCode >= 400 {
            // The body still carries a human readable reason for 4xx.
            if let problem = try? JSONDecoder().decode(APIProblem.self, from: data),
               let message = problem.message, !message.isEmpty {
                throw APIError.envelope(message)
            }
            throw APIError.http(http.statusCode)
        }

        if !licenseKey.isEmpty {
            // A signed request must have a signed answer. The old guard skipped
            // verification when the header was absent, so a proxy could strip
            // it and hand the app any body it wanted.
            guard let signature = http.value(forHTTPHeaderField: S.sigHeader),
                  !signature.isEmpty else {
                throw APIError.signature
            }
            let key = RequestSigner.deriveKey(licenseKey: licenseKey)
            let mac = CryptoBox.hmacSHA256(key: key, message: data)
            guard let claimed = CryptoBox.base64urlDecode(signature),
                  CryptoBox.constantTimeEquals(Data(mac), claimed) else {
                throw APIError.signature
            }
        }

        let envelope: APIEnvelope<T>
        do {
            envelope = try decodeEnvelope(data)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }

        if let nonce = envelope.nonce {
            guard claimNonce(nonce) else { throw APIError.signature }
        }

        guard envelope.ok, let payload = envelope.data else {
            throw APIError.envelope(envelope.message ?? "Operación rechazada.")
        }
        return payload
    }

    /// Raw body plus headers, for resources verified by detached signature
    /// (the feed) instead of by envelope HMAC.
    func raw(path: String) async throws -> (Data, HTTPURLResponse) {
        guard let baseURL = base, let url = URL(string: path, relativeTo: baseURL) else {
            throw APIError.transport("URL inválida")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(BuildInfo.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(DeviceIdentity.fingerprint, forHTTPHeaderField: S.deviceHeader)
        request.setValue(BuildInfo.version, forHTTPHeaderField: S.buildHeader)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport("respuesta no HTTP")
        }
        guard http.statusCode < 400 else { throw APIError.http(http.statusCode) }
        return (data, http)
    }

    /// Signed GET for binary resources (banner image). Same envelope as
    /// `request`, but the server answers with the raw media bytes.
    func signedData(path: String, licenseKey: String) async throws -> Data {
        guard let baseURL = base, let url = URL(string: path, relativeTo: baseURL) else {
            throw APIError.transport("URL inválida")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let headers = RequestSigner.headers(method: "GET", path: url.path, body: Data(), licenseKey: licenseKey)
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        request.setValue(BuildInfo.userAgent, forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport("respuesta no HTTP")
        }
        guard http.statusCode < 400 else { throw APIError.http(http.statusCode) }
        return data
    }

    private func decodeEnvelope<T: Decodable>(_ data: Data) throws -> APIEnvelope<T> {
        do {
            return try JSONDecoder().decode(APIEnvelope<T>.self, from: data)
        } catch {
            throw APIError.decoding(error.localizedDescription)
        }
    }

    /// Envelope nonces must never repeat inside one process lifetime. A replay
    /// of a captured 200 response is rejected here.
    private func claimNonce(_ nonce: String) -> Bool {
        replayLock.lock()
        defer { replayLock.unlock() }
        if seenNonces.contains(nonce) { return false }
        seenNonces.append(nonce)
        if seenNonces.count > 256 {
            seenNonces.removeFirst(seenNonces.count - 256)
        }
        return true
    }
}

/// Failure bodies carry no typed payload, so this stays non-generic.
private struct APIProblem: Decodable {
    let code: String?
    let message: String?
}
