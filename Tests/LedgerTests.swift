import XCTest
import SwiftData
@testable import Loom

private final class ModelStub: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url else { return }
        let claude = url.path.hasSuffix("/messages")
        let raw = claude ? #"{"content":[{"type":"text","text":"确认"}]}"# : #"{"choices":[{"message":{"content":"确认"}}]}"#
        let response = HTTPURLResponse(url:url,statusCode:200,httpVersion:nil,headerFields:["Content-Type":"application/json"])!
        client?.urlProtocol(self,didReceive:response,cacheStoragePolicy:.notAllowed)
        client?.urlProtocol(self,didLoad:Data(raw.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

final class LedgerTests: XCTestCase {
    private func temporary() throws -> ModelContainer {
        let schema = Schema(allModels)
        return try ModelContainer(for:schema,configurations:ModelConfiguration(schema:schema,isStoredInMemoryOnly:true))
    }
    @MainActor func testAllTablesAndRepeatImport() throws {
        let source = try temporary(), dest = try temporary()
        let c = source.mainContext
        let date = Day.start(Date())
        c.insert(Entry(cents:1550,isIncome:false,category:"food",note:"测试",date:date))
        c.insert(TodoItem(title:"看展",due:date))
        let h = Habit(name:"喝水",symbol:"drop",colorIndex:1,order:0)
        c.insert(h)
        c.insert(HabitLog(habitID:h.id,day:date))
        c.insert(FocusSession(start:date,minutes:15,label:"练习"))
        c.insert(Countdown(title:"旅行",date:date))
        c.insert(FoodLog(name:"米饭",kcal:120,grams:110,protein:2,fat:0.3,carb:26,meal:"lunch",date:date))
        c.insert(WeightLog(day:date,kg:60))
        try c.save()
        var file = try Backup.snapshot(c)
        let transfer = try XCTUnwrap(Backup.encode(file))
        let imported = try XCTUnwrap(Backup.decode(transfer))
        XCTAssertEqual(Backup.restore(imported,into:dest.mainContext),8)
        XCTAssertEqual(Backup.restore(imported,into:dest.mainContext),0)
        XCTAssertEqual(try Backup.snapshot(dest.mainContext).total,8)
        file.app = "其他"
        XCTAssertNil(Backup.decode(try XCTUnwrap(Backup.encode(file))))
        XCTAssertNil(Backup.decode(Data(transfer.dropLast(40))))
    }
    @MainActor func testLedgerUpgradeAndMissingDatabase() throws {
        let dir = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        let schema = Schema(allModels)
        let file = dir.appendingPathComponent("book.store")
        XCTAssertThrowsError(try StoreGuard.open(file,schema:schema,version:"B",previous:"A"))
        XCTAssertFalse(FileManager.default.fileExists(atPath:file.path))
        try autoreleasepool {
            let first = try StoreGuard.open(file,schema:schema,version:"A",previous:nil)
            let context = ModelContext(first)
            context.insert(TodoItem(title:"升级前的任务"))
            try context.save()
        }
        let next = try StoreGuard.open(file,schema:schema,version:"B",previous:"A")
        XCTAssertEqual(try next.mainContext.fetchCount(FetchDescriptor<TodoItem>()),1)
        XCTAssertTrue(StoreGuard.backups().contains { $0.total == 1 })
    }
    @MainActor func testCaptureAndDuplicates() throws {
        let container = try temporary()
        let ctx = container.mainContext
        let items = SmartParser.parse("午饭三十五，打车十八块")
        XCTAssertEqual(items.filter { $0.kind == .expense }.reduce(0) { $0+$1.cents },5300)
        var shot = try XCTUnwrap(items.first)
        shot.fingerprint = "generated-transaction"
        XCTAssertEqual(Saver.save([shot],ctx:ctx).saved,1)
        XCTAssertEqual(Saver.save([shot],ctx:ctx).saved,0)
        XCTAssertFalse(FoodParser.parse("早餐两个包子一杯豆浆").isEmpty)
    }
    func testProviderRoutesWithoutNetwork() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ModelStub.self]
        let transport = URLSession(configuration:config)
        defer { transport.invalidateAndCancel() }
        XCTAssertEqual(Presets.all.count,25)
        for spec in Presets.all {
            var p = CloudProvider.from(spec)
            if spec.id.hasPrefix("custom") { p.baseURL = "https://example.invalid/v1"; p.model = "sample" }
            let msg = [ChatMsg(role:"user",content:"确认")]
            let request = try CloudClient.request(p,system:"中文",messages:msg,maxTokens:40,temperature:0.1,stream:true,timeout:5,testKey:"")
            XCTAssertEqual(request.httpMethod,"POST")
            XCTAssertNotNil(CloudClient.modelsURL(p))
            XCTAssertTrue(request.url!.path.hasSuffix(p.proto == .openai ? "/chat/completions" : "/messages"))
            let result = try await CloudClient.complete(p,system:"中文",messages:msg,testKey:"",transport:transport)
            XCTAssertEqual(result,"确认",spec.id)
        }
    }
    func testProviderSafetyAndModelCatalog() throws {
        var provider = CloudProvider.from(try XCTUnwrap(Presets.get("deepseek")))
        provider.baseURL = "http://example.invalid"
        XCTAssertFalse(provider.validEndpoint)
        provider.baseURL = "https://example.invalid?key=value"
        XCTAssertFalse(provider.validEndpoint)
        XCTAssertEqual(LocalModelSpec.all.map(\.id),["qwen3-4b","qwen3-1.7b"])
        for spec in LocalModelSpec.all {
            XCTAssertTrue(spec.files.contains { $0.0 == "model.safetensors" && $0.1 > 900000000 })
        }
        let prior = AIStore.shared.strategy
        defer { AIStore.shared.strategy = prior }
        AIStore.shared.strategy = .rulesOnly
        XCTAssertTrue(AI.chain(.chat).isEmpty)
        AIStore.shared.strategy = .localOnly
        XCTAssertTrue(AI.chain(.chat).allSatisfy { !$0.isCloud })
        XCTAssertTrue(AI.permittedVision.isEmpty)
    }
}
