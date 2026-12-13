import XCTest
import Foundation
@testable import Nexium

final class EscapeRouteTests: XCTestCase {
    func testCapabilityRange() {
        XCTAssertEqual(EscapeCapability.forVersion(major: 14, minor: 8, patch: 0), .none)
        XCTAssertEqual(EscapeCapability.forVersion(major: 15, minor: 0, patch: 0), .none)
        XCTAssertEqual(EscapeCapability.forVersion(major: 17, minor: 3, patch: 1), .kernel)
        XCTAssertEqual(EscapeCapability.forVersion(major: 18, minor: 7, patch: 1), .kernel)
        XCTAssertEqual(EscapeCapability.forVersion(major: 18, minor: 7, patch: 2), .none)
        XCTAssertEqual(EscapeCapability.forVersion(major: 26, minor: 6, patch: 2), .badQuery)
        XCTAssertEqual(EscapeCapability.forVersion(major: 26, minor: 7, patch: 3), .worseQuery)
        XCTAssertEqual(EscapeCapability.forVersion(major: 27, minor: 2, patch: 1), .worseQuery)
        XCTAssertEqual(EscapeCapability.forVersion(major: 27, minor: 3, patch: 0), .worseQuery)
        XCTAssertEqual(EscapeCapability.forVersion(major: 27, minor: 4, patch: 0), .none)
        XCTAssertEqual(EscapeCapability.forVersion(major: 28, minor: 0, patch: 0), .none)
    }

    func testCapabilityLabels() {
        XCTAssertTrue(EscapeCapability.kernel.label.contains("18.7.1"))
        XCTAssertTrue(EscapeCapability.badQuery.label.contains("26.6"))
        XCTAssertTrue(EscapeCapability.worseQuery.label.contains("27.3"))
        XCTAssertEqual(EscapeCapability.none.label, "sin ruta")
        XCTAssertFalse(EscapeCapability.none.isAvailable)
    }

    func testMetadataIdentifierParses() throws {
        let plist: [String: Any] = [
            "MCMMetadataIdentifier": "com.dts.freefiremax",
            "MCMMetadataInfo": ["MCMMetadataIdentifier": "com.dts.freefiremax"],
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        XCTAssertEqual(ContainerMetadata.identifier(from: data), "com.dts.freefiremax")
    }

    func testMetadataRejectsGarbage() {
        XCTAssertNil(ContainerMetadata.identifier(from: Data([0x00, 0x01, 0x02])))
        XCTAssertNil(ContainerMetadata.identifier(from: Data()))
    }

    func testBundleMatchIsExactAndCaseInsensitive() {
        XCTAssertTrue(
            ContainerMetadata.isMatch("com.dts.freefiremax", bundles: ["com.dts.freefiremax"])
        )
        XCTAssertTrue(
            ContainerMetadata.isMatch("COM.DTS.FREEFIREMAX", bundles: ["com.dts.freefiremax"])
        )
        XCTAssertFalse(
            ContainerMetadata.isMatch("com.dts.freefiremax.beta", bundles: ["com.dts.freefiremax"])
        )
        XCTAssertFalse(
            ContainerMetadata.isMatch("com.apple.mobilesafari", bundles: ["com.dts.freefiremax"])
        )
    }

    func testDeliveryPlanOrder() {
        let plan = DeliveryPlan.candidates(
            tryStoreContainer: "/private/var/mobile/Containers/Data/Application/AAA",
            targetContainer: "/private/var/mobile/Containers/Data/Application/BBB"
        )
        XCTAssertEqual(
            plan,
            [
                "/private/var/mobile/Containers/Data/Application/AAA/Documents/Inbox",
                "/private/var/mobile/Documents/TryStore",
                "/private/var/mobile/Containers/Data/Application/BBB/Documents/TryStore",
            ]
        )
    }

    func testDeliveryPlanWithoutLoader() {
        let plan = DeliveryPlan.candidates(tryStoreContainer: nil, targetContainer: nil)
        XCTAssertEqual(plan, ["/private/var/mobile/Documents/TryStore"])
    }

    func testDeliveryPlanIgnoresEmptyContainer() {
        let plan = DeliveryPlan.candidates(tryStoreContainer: "", targetContainer: "")
        XCTAssertEqual(plan, ["/private/var/mobile/Documents/TryStore"])
    }

    // MARK: - Audit

    func testAuditFindsUTF8Record() {
        let id = "668D6990-D407-439F-8846-2AC6E03498BA"
        let data = Data(("{\"patch\":\"" + id + "\"}").utf8)
        XCTAssertTrue(AuditScan.contains(id, in: data))
    }

    func testAuditFindsUTF16Record() {
        let id = "668D6990-D407-439F-8846-2AC6E03498BA"
        let data = AuditScan.utf16BigEndian("installed=" + id)
        XCTAssertTrue(AuditScan.contains(id, in: data))
    }

    func testAuditIsCaseInsensitive() {
        let data = Data("668d6990-d407-439f-8846-2ac6e03498ba".utf8)
        XCTAssertTrue(AuditScan.contains("668D6990-D407-439F-8846-2AC6E03498BA", in: data))
    }

    func testAuditIgnoresUnrelatedBytes() {
        let data = Data("com.dts.freefiremax".utf8)
        XCTAssertFalse(AuditScan.contains("668D6990-D407-439F-8846-2AC6E03498BA", in: data))
    }

    func testAuditCandidateFilter() {
        XCTAssertFalse(AuditScan.isCandidate(name: "head.NEXIUM", size: 48_213))
        XCTAssertFalse(AuditScan.isCandidate(name: "shot.png", size: 1_024))
        XCTAssertFalse(AuditScan.isCandidate(name: "big.plist", size: ActivationAudit.maxBytes + 1))
        XCTAssertTrue(AuditScan.isCandidate(name: "com.trystore.state.plist", size: 4_096))
        XCTAssertFalse(AuditScan.isCandidate(name: "legacy.trystore", size: 4_096))
    }
}
