import XCTest
import Foundation
@testable import Nexium

final class EscapeRouteTests: XCTestCase {
    func testCapabilityRange() {
        XCTAssertEqual(EscapeCapability.forVersion(major: 14, minor: 8, patch: 0), .none)
        XCTAssertEqual(EscapeCapability.forVersion(major: 15, minor: 0, patch: 0), .hotd0g)
        XCTAssertEqual(EscapeCapability.forVersion(major: 17, minor: 3, patch: 1), .hotd0g)
        XCTAssertEqual(EscapeCapability.forVersion(major: 26, minor: 7, patch: 3), .hotd0g)
        XCTAssertEqual(EscapeCapability.forVersion(major: 27, minor: 2, patch: 1), .hotd0g)
        XCTAssertEqual(EscapeCapability.forVersion(major: 27, minor: 3, patch: 0), .hotd0g)
        XCTAssertEqual(EscapeCapability.forVersion(major: 27, minor: 4, patch: 0), .none)
        XCTAssertEqual(EscapeCapability.forVersion(major: 28, minor: 0, patch: 0), .none)
    }

    func testCapabilityLabels() {
        XCTAssertTrue(EscapeCapability.hotd0g.isAvailable)
        XCTAssertFalse(EscapeCapability.none.isAvailable)
        XCTAssertTrue(EscapeCapability.hotd0g.label.contains("27.3"))
        XCTAssertEqual(EscapeCapability.none.label, "sin ruta")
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
}
