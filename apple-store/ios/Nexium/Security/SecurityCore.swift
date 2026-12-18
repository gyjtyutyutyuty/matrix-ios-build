import Foundation
import UIKit

/// One place that decides whether this process is trustworthy.
///
/// Nothing here terminates the app. The core produces a verdict, the UI
/// reacts to it, and the server refuses activation independently — so a
/// patched client that skips the verdict still cannot mint a license.
struct ThreatSignal: Identifiable, Hashable {
    let code: String
    let weight: Int
    let detail: String
    var id: String { code }
}

struct ThreatReport {
    enum Verdict: String {
        case clean
        case suspicious
        case hostile
    }

    var score: Int
    var signals: [ThreatSignal]
    var integrity: IntegrityGuard.Report
    var pinning: String
    var cryptid: UInt32?
    var generatedAt: Int64

    var verdict: Verdict {
        if score >= 70 { return .hostile }
        if score >= 35 { return .suspicious }
        return .clean
    }

    var summary: String {
        switch verdict {
        case .clean: return "Entorno verificado"
        case .suspicious: return "Entorno parcialmente verificado"
        case .hostile: return "Entorno no verificado"
        }
    }

    var isBlocking: Bool { verdict == .hostile }

    var encoded: String {
        var payload: [String: Any] = [
            "score": score,
            "verdict": verdict.rawValue,
            "signals": signals.map { "\($0.code):\($0.weight)" },
            "integrity": integrity.valid ? "ok" : "drift",
            "integrityFailures": integrity.failures,
            "pinning": pinning,
            "ts": generatedAt,
            "device": DeviceIdentity.short,
            "build": BuildInfo.version,
        ]
        if let cryptid { payload["cryptid"] = Int(cryptid) }
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys]) else {
            return ""
        }
        return data.base64EncodedString()
    }
}

enum SecurityCore {
    static func evaluate() -> ThreatReport {
        PrologueGuard.capture()

        var tamper: [ThreatSignal] = []
        var environmentSignals: [ThreatSignal] = []

        if ClockGuard.observe() {
            tamper.append(ThreatSignal(code: "clock.rollback", weight: 35,
                                       detail: "device clock moved backwards"))
        }

        for signal in AntiDebug.signals() {
            tamper.append(ThreatSignal(code: signal.code, weight: signal.weight, detail: signal.detail))
        }
        for finding in Sentinel.findings() {
            tamper.append(ThreatSignal(code: finding.code, weight: finding.weight, detail: finding.detail))
        }
        for signal in JailbreakDetector.signals() {
            environmentSignals.append(ThreatSignal(code: signal.code, weight: signal.weight, detail: signal.detail))
        }
        if JailbreakDetector.fridaDaemonListening() {
            environmentSignals.append(ThreatSignal(code: "jb.frida.port", weight: 60, detail: "frida agent port open"))
        }

        let integrity = Entitlement.integrity()
        if !integrity.valid {
            // Reported, never scored. Sideload and decrypt tools rewrite the
            // Mach-O, so a text-digest mismatch is normal on an honest install;
            // the signed token and the edge are the real gate.
            environmentSignals.append(ThreatSignal(code: "integrity", weight: 0,
                                                   detail: integrity.failures.joined(separator: "; ")))
        }

        // FairPlay state is reported, never scored: an unsigned build carries
        // cryptid 0 by definition, and that is the only way this app ships.
        var cryptidNote: UInt32?
        if let cryptid = integrity.cryptid {
            cryptidNote = cryptid
        }

        var pinningNote = "unpinned"
        switch PinnedSessionDelegate.lastVerdict {
        case .pinned: pinningNote = "pinned"
        case .unpinnedHost: pinningNote = "host-not-pinned"
        case .mismatch(let digest): pinningNote = "mismatch:\(digest.prefix(12))"
        case .noTrust: pinningNote = "not-trusted"
        }

        // A loader or jailbreak is the delivery environment for patches, not
        // tampering by itself. Environment signals can raise the score into
        // "suspicious" but never block activation; binary drift still does.
        let environmentWeight = min(environmentSignals.reduce(0) { $0 + $1.weight }, 34)
        let total = tamper.reduce(0) { $0 + $1.weight } + environmentWeight

        return ThreatReport(
            score: min(total, 200),
            signals: tamper + environmentSignals,
            integrity: integrity,
            pinning: pinningNote,
            cryptid: cryptidNote,
            generatedAt: Int64(Date().timeIntervalSince1970)
        )
    }
}

/// Per-request HMAC envelope.
///
/// The key is derived from the device fingerprint, the license key and a
/// compiled-in pepper. It is not a protocol secret (a determined attacker can
/// extract the pepper), but it makes naive request replay and hand-rolled
/// MITM tooling fail, and it lets the server tie every call to a bound device.
enum RequestSigner {
    private static let pepper = Data([
        0x9C, 0x1F, 0x44, 0xA2, 0x0B, 0x76, 0xD5, 0x38, 0xEE, 0x51, 0x27, 0xB9,
        0x63, 0x0A, 0xF4, 0x8D, 0x12, 0xC7, 0x5B, 0x93, 0x2E, 0x68, 0xAB, 0x05,
        0x71, 0xDD, 0x3C, 0x86, 0x9F, 0x40, 0x7A, 0xE1,
    ])

    static func deriveKey(licenseKey: String) -> Data {
        let material = Data("\(DeviceIdentity.fingerprint)|\(licenseKey.uppercased())".utf8)
        return CryptoBox.hkdf(
            ikm: material,
            salt: pepper,
            info: Data("nexium.request.v2".utf8),
            length: 32
        )
    }

    static func sign(method: String, path: String, body: Data, timestamp: Int64, nonce: String, licenseKey: String) -> String {
        let bodyDigest = CryptoBox.sha256Hex(body)
        let canonical = "\(method.uppercased())\n\(path)\n\(timestamp)\n\(nonce)\n\(bodyDigest)"
        let mac = CryptoBox.hmacSHA256(key: deriveKey(licenseKey: licenseKey), message: Data(canonical.utf8))
        return CryptoBox.base64urlEncode(mac)
    }

    static func headers(method: String, path: String, body: Data, licenseKey: String) -> [String: String] {
        let timestamp = Int64(Date().timeIntervalSince1970)
        let nonce = CryptoBox.base64urlEncode(CryptoBox.randomBytes(12))
        let signature = sign(
            method: method,
            path: path,
            body: body,
            timestamp: timestamp,
            nonce: nonce,
            licenseKey: licenseKey
        )
        return [
            S.sigHeader: signature,
            S.nonceHeader: nonce,
            S.tsHeader: String(timestamp),
            S.deviceHeader: DeviceIdentity.fingerprint,
            S.buildHeader: BuildInfo.version,
            "Accept": "application/json",
        ]
    }
}

enum BuildInfo {
    static var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        return "\(short)(\(build))"
    }

    /// Deliberately not a browser string. Cloudflare's browser check accepts
    /// the URLSession shape and refuses bare script clients.
    static var userAgent: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.0.0"
        return "MATRIX/\(short) CFNetwork/1498.700.2 Darwin/23.6.0"
    }

    static var isDebug: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }
}
