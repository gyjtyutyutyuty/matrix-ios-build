import XCTest
@testable import Nexium

final class LicenseVerifierTests: XCTestCase {
    /// Signed by the release key for device `fixture-device`, valid until 2100.
    private let fixture = "eyJkZXZpY2UiOiJmaXh0dXJlLWRldmljZSIsImV4cCI6NDEwMjQ0NDgwMCwiZmVhdHVyZXMiOlsicGFuZWwiLCJzdG9yZSIsInN0YXRzIl0sImlhdCI6MTc5NzAzMjU5MCwianRpIjoiZml4dHVyZS0wMDAxIiwia2V5IjoiTkVYTS1URVNULTAwMDAtMDAwMSIsInBsYW4iOiJFWFRFUk5BTCJ9.BD14_1zZDm8aeqreEY4CJb7mH1wqHgend6b2PBt4v7CZipz9jiKAy1GmZJgy-WogAUGNXhOL6d91VZjmnc8-Bg"

    func testValidToken() {
        let result = LicenseVerifier.verify(fixture, expectDevice: "fixture-device")
        XCTAssertTrue(result.isSuccess, result.message)
        XCTAssertEqual(result.token?.key, "NEXM-TEST-0000-0001")
        XCTAssertEqual(result.token?.plan, "EXTERNAL")
        XCTAssertEqual(result.token?.features.count, 3)
    }

    func testDeviceMismatch() {
        let result = LicenseVerifier.verify(fixture, expectDevice: "other-device")
        if case .deviceMismatch = result {} else {
            XCTFail("expected deviceMismatch, got \(result)")
        }
    }

    func testTamperedPayload() {
        var parts = fixture.split(separator: ".").map(String.init)
        let payload = CryptoBox.base64urlDecode(parts[0])!
        var text = String(decoding: payload, as: UTF8.self)
        text = text.replacingOccurrences(of: "EXTERNAL", with: "LIFETIME")
        parts[0] = CryptoBox.base64urlEncode(Data(text.utf8))
        let result = LicenseVerifier.verify(parts.joined(separator: "."), expectDevice: "fixture-device")
        if case .badSignature = result {} else {
            XCTFail("expected badSignature, got \(result)")
        }
    }

    func testGarbage() {
        XCTAssertEqual(LicenseVerifier.verify("not-a-token", expectDevice: "x").message, "Token ilegible.")
        XCTAssertEqual(LicenseVerifier.verify("a.b.c", expectDevice: "x").message, "Token ilegible.")
    }

    func testKeyNormalisation() {
        let service = LicenseService.shared
        XCTAssertEqual(service.normalize(" nexm-abcdef-ghijkl-mnopqr "), "NEXM-ABCDEF-GHIJKL-MNOPQR")
        XCTAssertTrue(service.isWellFormed("NEXM-ABCDEF-GHIJKL-MNOPQR"))
        XCTAssertFalse(service.isWellFormed("NEXM-ABC-EFGH-IJKL"))
        XCTAssertFalse(service.isWellFormed("APST-ABCDEF-GHIJKL-MNOPQR"))
    }
}

final class CryptoBoxTests: XCTestCase {
    func testBase64URLRoundTrip() {
        let data = CryptoBox.randomBytes(37)
        let encoded = CryptoBox.base64urlEncode(data)
        XCTAssertFalse(encoded.contains("+"))
        XCTAssertFalse(encoded.contains("/"))
        XCTAssertFalse(encoded.contains("="))
        XCTAssertEqual(CryptoBox.base64urlDecode(encoded), data)
    }

    func testHMACIsStable() {
        let key = Data("key".utf8)
        let message = Data("message".utf8)
        let first = CryptoBox.hmacSHA256(key: key, message: message)
        let second = CryptoBox.hmacSHA256(key: key, message: message)
        XCTAssertEqual(first, second)
        XCTAssertNotEqual(first, CryptoBox.hmacSHA256(key: key, message: Data("other".utf8)))
    }

    func testCanonicalJSONIsSorted() {
        let data = CryptoBox.canonicalJSON(["b": 1, "a": 2])!
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "{\"a\":2,\"b\":1}")
    }
}

final class CurtainTests: XCTestCase {
    func testDecoyDetection() {
        XCTAssertTrue(Curtain.isDecoy("/api/v1/license"))
        XCTAssertTrue(Curtain.isDecoy(Curtain.player))
        XCTAssertFalse(Curtain.isDecoy("/api/v2/license"))
    }
}

final class RankTests: XCTestCase {
    func testTierMapping() {
        XCTAssertEqual(RankTier.forPoints(0).name, "BRONCE")
        XCTAssertEqual(RankTier.forPoints(1200).name, "PLATA")
        XCTAssertEqual(RankTier.forPoints(7020).name, "HEROICO")
        XCTAssertEqual(RankTier.forPoints(6500).name, "GRAN MAESTRO")
        XCTAssertEqual(RankTier.forPoints(999_999).name, "HEROICO")
    }

    func testRankCodes() {
        XCTAssertEqual(RankTier.forRankCode(326).name, "HEROICO")
        XCTAssertEqual(RankTier.forRankCode(321).name, "HEROICO")
        XCTAssertEqual(RankTier.forRankCode(241).name, "GRAN MAESTRO")
        XCTAssertEqual(RankTier.forRankCode(161).name, "DIAMANTE")
        XCTAssertEqual(RankTier.forRankCode(41).name, "PLATA")
        XCTAssertEqual(RankTier.forRankCode(0).name, "BRONCE")
    }
}
