import XCTest
@testable import Nexium

final class AimPatchTests: XCTestCase {
    func testCatalogueIsComplete() {
        let patches = ContentData.aimPatches
        // Seven AIM packages plus the Holo Blue skin in the same catalogue.
        XCTAssertEqual(patches.count, 8)
        XCTAssertEqual(Set(patches.map(\.id)).count, patches.count)
        XCTAssertEqual(Set(patches.map(\.order)).count, patches.count)
        XCTAssertEqual(patches.filter { $0.isLoadout }.count, 4)
    }

    func testEveryPatchIsAddressedToFreeFireMax() {
        for patch in ContentData.aimPatches {
            XCTAssertEqual(patch.bundle, "com.dts.freefiremax", patch.id)
            XCTAssertEqual(patch.target, "Free Fire MAX", patch.id)
            XCTAssertEqual(patch.sha256.count, 64, patch.id)
            XCTAssertTrue(patch.sha256.allSatisfy { $0.isHexDigit }, patch.id)
            XCTAssertGreaterThan(patch.size, 0, patch.id)
            XCTAssertTrue(patch.file.hasSuffix(".NEXIUM"), patch.id)
        }
    }

    func testSizesRenderAsKilobytes() {
        let patch = AimPatch(
            id: "fixture",
            name: "FIXTURE",
            project: "FIXTURE",
            subtitle: "",
            detail: "",
            group: "loadout",
            badge: "LOADOUT",
            file: "fixture.NEXIUM",
            size: 48213,
            sha256: String(repeating: "a", count: 64),
            packageID: "00000000-0000-0000-0000-000000000000",
            target: "Free Fire MAX",
            bundle: "com.dts.freefiremax",
            version: "2026-10-30T01:04:54.592Z",
            order: 1
        )
        XCTAssertEqual(patch.sizeText, "48 KB")
        XCTAssertTrue(patch.isLoadout)
    }

    func testFeedPayloadDecodes() throws {
        let json = """
        {"revision":1,"patches":[{"id":"head","name":"HEAD","project":"HEAD","subtitle":"s",
        "detail":"d","group":"loadout","badge":"LOADOUT","file":"head.NEXIUM",
        "size":48213,"sha256":"bb221c6acb3ccde9d2684023cc194f00131a7d2bdd2fc2e8c7e97e32de46a175",
        "packageID":"668D6990-D407-439F-8846-2AC6E03498BA","target":"Free Fire MAX",
        "bundle":"com.dts.freefiremax","version":"2026-10-30T01:04:54.592Z","order":1}]}
        """
        let feed = try JSONDecoder().decode(RemoteFeed.self, from: Data(json.utf8))
        XCTAssertEqual(feed.patches?.count, 1)
        XCTAssertEqual(feed.patches?.first?.id, "head")
        XCTAssertEqual(feed.patches?.first?.size, 48213)
    }
}
