import XCTest
import CryptoKit
@testable import Nexium

final class PatchActivationTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("nexium-patch-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let folder {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    func testValidPackageParses() throws {
        let url = try writePackage(schema: 2)
        let package = try PatchPackage.inspect(url)
        XCTAssertEqual(package.schema, 2)
        XCTAssertEqual(package.packageID, "668D6990-D407-439F-8846-2AC6E03498BA")
        XCTAssertFalse(package.encrypted)
        XCTAssertGreaterThan(package.byteCount, 16)
        XCTAssertEqual(package.payloadBytes, 3)
    }

    func testWrongMagicIsRejected() throws {
        let url = try writePackage(schema: 2, magic: "NEXIUM\0\0\0")
        XCTAssertThrowsError(try PatchPackage.inspect(url)) { error in
            guard let packageError = error as? PatchPackageError, case .magic = packageError else {
                return XCTFail("expected magic error, got \(error)")
            }
        }
    }

    func testSchemaOneIsAccepted() throws {
        let url = try writePackage(schema: 1)
        let package = try PatchPackage.inspect(url)
        XCTAssertEqual(package.schema, 1)
    }

    func testUnknownSchemaIsRejected() throws {
        let url = try writePackage(schema: 0)
        XCTAssertThrowsError(try PatchPackage.inspect(url)) { error in
            guard let packageError = error as? PatchPackageError,
                  case .schema(let value) = packageError else {
                return XCTFail("expected schema error, got \(error)")
            }
            XCTAssertEqual(value, 0)
        }
    }

    func testEmptyPayloadIsRejected() throws {
        let url = try writePackage(schema: 2, payload: nil)
        XCTAssertThrowsError(try PatchPackage.inspect(url)) { error in
            guard let packageError = error as? PatchPackageError, case .payload = packageError else {
                return XCTFail("expected payload error, got \(error)")
            }
        }
    }

    func testTruncatedFileIsRejected() throws {
        let url = folder.appendingPathComponent("short.NEXIUM")
        try Data("3105".utf8).write(to: url)
        XCTAssertThrowsError(try PatchPackage.inspect(url)) { error in
            guard let packageError = error as? PatchPackageError, case .truncated = packageError else {
                return XCTFail("expected truncated error, got \(error)")
            }
        }
    }

    @MainActor
    func testNonNexiumFileIsRefused() async throws {
        let url = folder.appendingPathComponent("head.zip")
        try Data([0x00]).write(to: url)

        let outcome = await PatchActivationStore.activate(fixture, packageURL: url, environment: stockEnvironment)
        guard case .failed = outcome else {
            return XCTFail("expected the extension guard to refuse")
        }
    }

    @MainActor
    func testVerifiedPackageFallsBackToShareSheetOnStock() async throws {
        let url = try writePackage(schema: 2)
        let patch = makeFixture(hash: digest(of: url))
        let outcome = await PatchActivationStore.activate(patch, packageURL: url, environment: stockEnvironment)
        guard case .share(let shared, _) = outcome else {
            return XCTFail("expected a share-sheet fallback")
        }
        XCTAssertEqual(shared, url)
    }

    @MainActor
    func testHashMismatchIsRefused() async throws {
        let url = try writePackage(schema: 2)
        let outcome = await PatchActivationStore.activate(fixture, packageURL: url, environment: stockEnvironment)
        guard case .failed(let message) = outcome else {
            return XCTFail("expected the digest guard to refuse")
        }
        XCTAssertTrue(message.contains("SHA-256"))
    }

    func testActivationStateRoundTrip() {
        let cases: [PatchActivationState] = [
            .idle,
            .verified,
            .applied("/tmp/a.NEXIUM"),
            .installed("/tmp/a.NEXIUM"),
            .delivered("/tmp/b.NEXIUM"),
            .active("/tmp/c.plist"),
            .failed("Cabecera dañada"),
        ]
        for state in cases {
            XCTAssertEqual(PatchActivationState(encoded: state.encoded), state)
        }
    }

    func testSlotIsBoundToHash() {
        XCTAssertEqual(PatchActivationStore.slot(fixture), "fixture#aaaaaaaaaaaa")

        let rotated = AimPatch(
            id: fixture.id,
            name: fixture.name,
            project: fixture.project,
            subtitle: fixture.subtitle,
            detail: fixture.detail,
            group: fixture.group,
            badge: fixture.badge,
            file: fixture.file,
            size: fixture.size,
            sha256: String(repeating: "b", count: 64),
            packageID: fixture.packageID,
            target: fixture.target,
            bundle: fixture.bundle,
            version: fixture.version,
            order: fixture.order
        )
        XCTAssertNotEqual(PatchActivationStore.slot(fixture), PatchActivationStore.slot(rotated))
    }

    // MARK: - Fixtures

    private func writePackage(
        schema: Int,
        magic: String = "3105PATCH\u{0}",
        payload: Data? = Data([0x00, 0x01, 0x02])
    ) throws -> URL {
        var plist: [String: Any] = [
            "schemaVersion": schema,
            "packageID": "668D6990-D407-439F-8846-2AC6E03498BA",
            "isPasswordProtected": false,
        ]
        if let payload {
            plist["encryptedPayload"] = payload
        }
        let body = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        var data = Data(magic.utf8)
        data.append(body)

        let url = folder.appendingPathComponent("fixture.NEXIUM")
        try data.write(to: url)
        return url
    }

    private var stockEnvironment: RuntimeEnvironment {
        RuntimeEnvironment(
            osVersion: "18.0",
            major: 18,
            minor: 0,
            installer: .unknown,
            jailbroken: false,
            rootless: false,
            sandboxWritable: false,
            loaderScheme: nil,
            note: "stock"
        )
    }

    private var fixture: AimPatch {
        makeFixture(hash: String(repeating: "a", count: 64))
    }

    private func digest(of url: URL) -> String {
        let data = (try? Data(contentsOf: url)) ?? Data()
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private func makeFixture(hash: String) -> AimPatch {
        AimPatch(
            id: "fixture",
            name: "FIXTURE",
            project: "FIXTURE",
            subtitle: "",
            detail: "",
            group: "loadout",
            badge: "LOADOUT",
            file: "fixture.NEXIUM",
            size: 48213,
            sha256: hash,
            packageID: "00000000-0000-0000-0000-000000000000",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-10-30T01:04:54.592Z",
            order: 1
        )
    }
}
