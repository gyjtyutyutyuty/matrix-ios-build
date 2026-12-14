import XCTest
@testable import Nexium

/// The worker and the Telegram bot mint `NEXM-XXXX-XXXX-XXXX`. A validator
/// that expected groups of six rejected every real key on the activation
/// screen, so the shape is pinned here.
final class KeyFormatTests: XCTestCase {
    private let service = LicenseService.shared

    func testCurrentFormatIsAccepted() {
        XCTAssertTrue(service.isWellFormed("NEXM-AB12-CD34-EF56"))
        XCTAssertTrue(service.isWellFormed("NEXM-DEMO-2026-0001"))
        XCTAssertTrue(service.isWellFormed("NEXM-0000-0000-0000"))
    }

    func testOtherGroupSizesAreAccepted() {
        XCTAssertTrue(service.isWellFormed("NEXM-AB12CD-34EF56-789012"))
        XCTAssertTrue(service.isWellFormed("NEXM-AB123-CD456-EF789"))
    }

    func testShortOrForeignKeysAreRefused() {
        XCTAssertFalse(service.isWellFormed("NEXM-AB12-CD34"))
        XCTAssertFalse(service.isWellFormed("MTX-AB12-CD34-EF56"))
        XCTAssertFalse(service.isWellFormed("NEXM-AB12-CD34-EF56-78"))
        XCTAssertFalse(service.isWellFormed("NEXM-ABC-CD34-EF56"))
        XCTAssertFalse(service.isWellFormed(""))
    }

    func testNormalizeStripsAndUppercases() {
        XCTAssertEqual(service.normalize(" nexm-ab12-cd34-ef56\n"), "NEXM-AB12-CD34-EF56")
        XCTAssertEqual(service.normalize("NEXM-AB12-CD34-EF56 ok"), "NEXM-AB12-CD34-EF56")
    }

    func testNormalizeFindsTheKeyInsideBotText() {
        XCTAssertEqual(service.normalize("Key: NEXM-AB12-CD34-EF56"), "NEXM-AB12-CD34-EF56")
        XCTAssertEqual(
            service.normalize("MATRIX IOS\nTu key: nexm-ab12-cd34-ef56\nVence: 14-01-2027"),
            "NEXM-AB12-CD34-EF56"
        )
    }
}
