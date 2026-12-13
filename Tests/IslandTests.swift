import XCTest
import UIKit
@testable import Loom

final class IslandTests: XCTestCase {
    @MainActor func testUpgradePlannerThenDecorate() throws {
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let old = Vault(folder:url,version:"1.10.0")
        XCTAssertTrue(old.update { $0.plans.append(Plan(title:"保留原计划")) })
        let original = try Data(contentsOf:old.main)
        let current = Vault(folder:url,version:"2")
        XCTAssertFalse(current.blocked)
        XCTAssertEqual(current.shelf.agenda.plans.first?.title,"保留原计划")
        let copy = try XCTUnwrap(current.copies.first { $0.lastPathComponent.contains("-upgrade-") })
        XCTAssertEqual(try Data(contentsOf:copy),original)
        XCTAssertTrue(current.decorate { $0.collect(0x3434ff); $0.quotes.append(Offer()); $0.memory = "候鸟" })
        let backup = try Data(contentsOf:current.main)
        let saved = try Archive.decode(backup)
        XCTAssertEqual(saved.growth,2)
        XCTAssertEqual(saved.agenda.plans,old.shelf.agenda.plans)
        try current.restore(original)
        XCTAssertEqual(current.shelf.harbor,Harbor())
        try current.restore(backup)
        XCTAssertEqual(current.shelf,saved)
        var corrupt = saved
        corrupt.islandState?.season = 11
        XCTAssertThrowsError(try Archive.decode(Archive.encode(corrupt)))
    }
    func testOfferMarginAndCustomerCopy() throws {
        var q = Offer()
        let total = try XCTUnwrap(q.total)
        XCTAssertEqual(total.cost,450)
        XCTAssertEqual(total.price,600)
        XCTAssertEqual(total.balance,150)
        XCTAssertTrue(q.external.contains("600"))
        for hidden in ["450","120","150","利润","小时","25%"] { XCTAssertFalse(q.external.contains(hidden)) }
        q.margin = "13.5"
        XCTAssertEqual(q.total?.price,521)
        for bad in ["-1","1e2","0.123","96","100","%",""] {
            q.margin = bad
            XCTAssertNil(q.total)
        }
        q.margin = "0"; q.hours = "1.5"; q.rate = "10.25"; q.expenses = "0"
        XCTAssertEqual(q.total?.price,16)
    }
    func testOptIn() {
        var shelf = Shelf()
        var state = Harbor()
        state.visit(.price)
        XCTAssertTrue(state.visits.isEmpty)
        state.personal = true
        state.visit(.price); state.visit(.photo); state.visit(.price)
        shelf.islandState = state
        XCTAssertEqual(Navigator.reply("给点建议",shelf,Date()).tool,.price)
        state.personal = false
        XCTAssertNil(state.favorite)
        state.memory = "我喜欢看星空"
        shelf.islandState = state
        XCTAssertEqual(Navigator.reply("给点建议",shelf,Date()).tool,.photo)
        XCTAssertEqual(Navigator.reply("想看星空",shelf,Date()).tool,.sky)
    }
    func testPhotoSeriesScheduling() throws {
        let today = Day.start(Date())
        var plans = [Plan]()
        for i in 0...2 {
            let group = PhotoSeries.pending(i,plans,from:today)
            XCTAssertEqual(group.count,7)
            XCTAssertEqual(group.last?.date,Day.add(6,today))
            XCTAssertTrue(group.allSatisfy { $0.valid && !$0.note.isEmpty && $0.minutes == 15 })
            plans += group
            XCTAssertTrue(PhotoSeries.pending(i,plans,from:today).isEmpty)
        }
        XCTAssertEqual(Set(plans.compactMap(\.photoLesson)).count,21)
        plans.removeFirst()
        let additions = PhotoSeries.pending(0,plans,from:today)
        XCTAssertEqual(additions.count,1)
        XCTAssertEqual(additions.first?.photoLesson,0)
        let saved = try Archive.decode(Archive.encode(Shelf(planner:Planner(plans:plans))))
        XCTAssertEqual(saved.agenda.plans,plans)
    }
    func testMoon() {
        XCTAssertEqual(Lunation(Lunation.start).lit,0,accuracy:0.00001)
        XCTAssertEqual(Lunation(Lunation.start.addingTimeInterval(43200*Lunation.period)).lit,1,accuracy:0.00001)
        XCTAssertEqual(Lunation(Lunation.start.addingTimeInterval(-21600*Lunation.period)).label,"下弦月")
    }
    func testIslandRendersAndChanges() throws {
        var frames = Set<Data>()
        for i in 0...3 {
            let output = try XCTUnwrap(IslandFrame.make(width:280,yaw:0,pitch:0.45,zoom:1,time:0,state:Harbor(season:i),flowers:i))
            XCTAssertEqual(output.points.count,5)
            XCTAssertTrue(output.points.allSatisfy { $0.x > 0 && $0.x < 1 && $0.y > 0 && $0.y < 1 })
            let data = try XCTUnwrap(output.image.dataProvider?.data) as Data
            XCTAssertEqual(data.count,280*350*4)
            XCTAssertTrue(frames.insert(data).inserted)
            XCTAssertGreaterThan(Pigments.colors(output.image).count,3)
        }
    }
    @MainActor func testTwoColorPhotoAndText() throws {
        let image = UIGraphicsImageRenderer(size:CGSize(width:600,height:220)).image { c in
            UIColor.white.setFill()
            c.fill(CGRect(x:0,y:0,width:600,height:220))
            UIColor.blue.setFill()
            c.fill(CGRect(x:0,y:0,width:100,height:220))
            ("LUMALOOM" as NSString).draw(at:CGPoint(x:125,y:58),withAttributes:[.font:UIFont.boldSystemFont(ofSize:70),.foregroundColor:UIColor.black])
        }
        let preview = try XCTUnwrap(Pigments.thumbnail(image.pngData()!))
        XCTAssertGreaterThanOrEqual(Pigments.colors(preview).count,3)
        XCTAssertFalse(try Pigments.read(preview).isEmpty)
    }
}
