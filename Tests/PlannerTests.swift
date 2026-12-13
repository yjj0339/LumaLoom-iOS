import XCTest
import CryptoKit
@testable import Loom

final class PlannerTests: XCTestCase {
    let monday = Day.cal.date(from:DateComponents(year:2026,month:12,day:7,hour:9))!

    func testRepeatedDatesAndCarry() {
        var a = Plan(title:"练习",date:monday,cycle:.weekdays)
        XCTAssertFalse(a.occurs(Day.add(-1,monday)))
        XCTAssertTrue(a.occurs(Day.add(4,monday)))
        XCTAssertFalse(a.occurs(Day.add(5,monday)))
        a.toggle(monday)
        XCTAssertTrue(a.done(monday))
        XCTAssertFalse(a.done(Day.add(1,monday)))
        a.cycle = .weekly
        XCTAssertTrue(a.occurs(Day.add(7,monday)))
        XCTAssertFalse(a.occurs(Day.add(2,monday)))
        var b = Plan(title:"速写",date:monday)
        let next = Day.add(1,monday)
        XCTAssertTrue(b.occurs(next,carry:true))
        XCTAssertFalse(b.occurs(next))
        b.toggle(next)
        XCTAssertTrue(b.done(next))
        XCTAssertFalse(b.occurs(Day.add(2,monday),carry:true))
        b.toggle(next)
        XCTAssertFalse(b.done(next))
    }
    func testPauseRestartAndSingleSettlement() throws {
        var p = Planner()
        let task = Plan(title:"看展",date:monday,minutes:5)
        p.plans = [task]
        p.start(task,now:monday)
        p.start(nil,now:monday)
        p.active?.pauseOrResume(monday.addingTimeInterval(70))
        let restart = monday.addingTimeInterval(3600)
        p = try Archive.decode(Archive.encode(Shelf(planner:p))).agenda
        XCTAssertEqual(p.active?.remaining(restart),230)
        XCTAssertNil(p.finish(now:restart))
        p.active?.pauseOrResume(restart)
        let end = restart.addingTimeInterval(230)
        let entry = try XCTUnwrap(p.finish(now:end.addingTimeInterval(500)))
        XCTAssertEqual(entry.seconds,300)
        XCTAssertEqual(entry.ended,end)
        XCTAssertEqual(entry.taskID,task.id)
        XCTAssertFalse(p.plans[0].done(monday))
        XCTAssertNil(p.finish(now:end))
        XCTAssertEqual(p.sessions.count,1)
    }
    func testEarlyFinishAndMidnight() {
        var p = Planner()
        let midnight = Day.add(1,monday)
        p.start(nil,now:midnight.addingTimeInterval(-45))
        let log = p.finish(now:midnight.addingTimeInterval(25),early:true)
        XCTAssertEqual(log?.seconds,70)
        XCTAssertEqual(p.seconds(monday),0)
        XCTAssertEqual(p.seconds(midnight),70)
        XCTAssertEqual(p.streak(Day.add(1,midnight)),1)
        XCTAssertEqual(p.streak(Day.add(2,midnight)),0)
    }
    func testReportWindow() {
        var p = Planner()
        for i in [0,1,6,7,13,14,15] {
            let day = Day.add(-i,monday)
            p.start(nil,now:day)
            p.finish(now:day.addingTimeInterval(600),early:true)
        }
        let s = Summary(p,monday,7)
        XCTAssertEqual(s.days.count,7)
        XCTAssertEqual(s.total,1800)
        XCTAssertEqual(s.prior,1200)
        XCTAssertEqual(s.fields[.free],1800)
        XCTAssertEqual(p.streak(monday),2)
        XCTAssertTrue(p.artwork(monday).valid)
        XCTAssertEqual(p.artwork(monday),p.artwork(monday))
    }
    @MainActor func testLegacyLibraryBecomesPlanner() throws {
        struct Legacy: Encodable { let draft: Art; let items:[Work]; let build:String }
        let old = Legacy(draft:.preset(2),items:[Work(art:.preset(4),title:"青萤")],build:"1.7.0")
        let bytes = try JSONEncoder().encode(old)
        let raw = try JSONEncoder().encode(Archive(format:1,payload:bytes,digest:Data(SHA256.hash(data:bytes))))
        let url = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
        try raw.write(to:url.appendingPathComponent("library.json"))
        let store = Vault(folder:url,version:"1.8.0")
        XCTAssertFalse(store.blocked)
        XCTAssertEqual(store.shelf.items,old.items)
        XCTAssertEqual(store.shelf.draft,old.draft)
        XCTAssertEqual(try Data(contentsOf:XCTUnwrap(store.copies.first)),raw)
        XCTAssertTrue(store.update { $0.plans = [Plan(title:"新计划")]; $0.start(nil,now:monday) })
        let again = Vault(folder:url,version:"1.9.0")
        XCTAssertEqual(again.shelf.agenda,store.shelf.agenda)
        XCTAssertEqual(again.shelf.items,old.items)
        let data = try Archive.encode(again.shelf)
        try again.restore(raw)
        XCTAssertTrue(again.shelf.agenda.plans.isEmpty)
        try again.restore(data)
        XCTAssertEqual(again.shelf.agenda.active?.started,monday)
    }
    func testTimeFitSkipsFutureAndCompleted() {
        let a = Plan(title:"甲",date:monday,minutes:21)
        let b = Plan(title:"乙",date:monday,minutes:15)
        let c = Plan(title:"丙",date:monday,minutes:14)
        let d = Plan(title:"丁",date:Day.add(1,monday),minutes:30,priority:true)
        var e = Plan(title:"戊",date:monday,minutes:30,priority:true)
        e.toggle(monday)
        let result = TimeFit.best([a,b,c,d,e],on:monday,limit:30)
        XCTAssertEqual(result.items,[b,c])
        XCTAssertEqual(result.minutes,29)
        XCTAssertTrue(TimeFit.best([a],on:monday,limit:10).items.isEmpty)
        XCTAssertEqual(TimeFit.best([b],on:monday,limit:45).items,[b])
    }
    func testTimeFitFavorsImportantAndOverdue() {
        let a = Plan(title:"完整时段",date:monday,minutes:30)
        let b = Plan(title:"已顺延",date:Day.add(-1,monday),minutes:20)
        let c = Plan(title:"优先",date:monday,minutes:15,priority:true)
        XCTAssertEqual(TimeFit.best([a,b,c],on:monday,limit:30).items,[c])
        XCTAssertEqual(TimeFit.best([a,b],on:monday,limit:30).items,[b])
    }
    func testHabitHistoryWithoutTimer() {
        var plan = Plan(title:"晨读",date:monday,cycle:.daily)
        plan.toggle(monday)
        plan.toggle(Day.add(2,monday))
        plan.stopped = Day.key(Day.add(4,monday))
        let days = Summary(Planner(),Day.add(6,monday),7).days
        let summary = HabitWeek(plan:plan,days:days)
        XCTAssertEqual(summary.checked,2)
        XCTAssertEqual(summary.planned,4)
        XCTAssertEqual(summary.states[6],.skipped)
        XCTAssertEqual(summary.states[0],.checked)
    }
    func testInvalidPlanRejected() throws {
        let p = Planner(plans:[Plan(title:"超出时长",minutes:800)])
        let bytes = try Archive.encode(Shelf(planner:p))
        XCTAssertThrowsError(try Archive.decode(bytes))
    }
}
