import XCTest
@testable import Loom

final class Tests: XCTestCase {
    func testArt() throws {
        var results = Set<Data>()
        for i in 0..<6 {
            let art = Art.preset(i)
            let data = try XCTUnwrap(art.raster(180,260)?.dataProvider?.data) as Data
            XCTAssertEqual(data.count,180*260*4)
            XCTAssertTrue(results.insert(data).inserted)
            XCTAssertEqual(data,art.raster(180,260)?.dataProvider?.data as Data?)
        }
        XCTAssertEqual(Inspiration.rules("冰蓝蝴蝶").form,5)
        XCTAssertEqual(Inspiration.rules("紫色星云").palette,3)
    }
    @MainActor func testUpgradeAndRecovery() throws {
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let one = Vault(folder:url,version:"1")
        var shelf = one.shelf
        shelf.items.append(Work(art:.preset(2),title:"测试"))
        XCTAssertTrue(one.commit(shelf))
        let two = Vault(folder:url,version:"2")
        XCTAssertFalse(two.blocked)
        XCTAssertEqual(two.shelf.items,shelf.items)
        let copy = try XCTUnwrap(two.copies.first { $0.lastPathComponent.contains("-upgrade-") })
        let bytes = try Data(contentsOf:copy)
        XCTAssertEqual(try Archive.decode(bytes),shelf)
        let broken = Data("损坏".utf8)
        try broken.write(to:two.main)
        two.load()
        XCTAssertTrue(two.blocked)
        XCTAssertFalse(two.commit(Shelf()))
        XCTAssertThrowsError(try two.restore(broken))
        XCTAssertEqual(try Data(contentsOf:two.main),broken)
        try two.restore(bytes)
        XCTAssertEqual(two.shelf.items,shelf.items)
        try FileManager.default.removeItem(at:two.main)
        two.load()
        XCTAssertTrue(two.blocked)
    }
    func testBadParameters() throws {
        var art = Art()
        art.palette = -1
        XCTAssertThrowsError(try Archive.decode(Archive.encode(Shelf(draft:art))))
    }
}
