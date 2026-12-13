import XCTest

final class Navigation: XCTestCase {
    @MainActor func testHomeAndLedger() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-preview","welcome"]
        app.launch()
        let book = app.buttons["day-book"]
        XCTAssertTrue(book.waitForExistence(timeout:40))
        book.tap()
        let close = app.buttons["back-to-loom"]
        XCTAssertTrue(close.waitForExistence(timeout:30))
        XCTAssertTrue(app.tabBars.buttons["账本"].waitForExistence(timeout:12))
        app.tabBars.buttons["账本"].tap()
        XCTAssertTrue(app.tabBars.buttons["账本"].isSelected)
        close.tap()
        XCTAssertTrue(app.buttons["day-capture"].waitForExistence(timeout:25))
    }
    @MainActor func testPickColorAndRenderCard() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-preview","photo"]
        app.launch()
        let collect = app.buttons["collect"]
        XCTAssertTrue(collect.waitForExistence(timeout:35))
        collect.tap()
        XCTAssertFalse(collect.isEnabled)
        let button = app.buttons["make-card"]
        XCTAssertTrue(button.waitForExistence(timeout:12))
        if !button.isHittable { app.swipeUp() }
        button.tap()
        XCTAssertTrue(app.descendants(matching:.any)["share-card"].firstMatch.waitForExistence(timeout:25))
    }
    @MainActor func testFromIslandToQuoteToPlan() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-preview","island"]
        app.launch()
        let open = app.buttons["open-price"]
        XCTAssertTrue(open.waitForExistence(timeout:35))
        open.tap()
        let save = app.buttons["save-quote"]
        XCTAssertTrue(save.waitForExistence(timeout:20))
        if !save.isHittable { app.swipeUp() }
        save.tap()
        let send = app.buttons["send-plan"]
        XCTAssertTrue(send.waitForExistence(timeout:15))
        if !send.isHittable { app.swipeUp() }
        send.tap()
        XCTAssertTrue(app.tabBars.buttons["今天"].waitForExistence(timeout:20))
        XCTAssertTrue(app.tabBars.buttons["今天"].isSelected)
        XCTAssertTrue(app.buttons["todo"].firstMatch.waitForExistence(timeout:20))
    }
    @MainActor func testCreateFitFocusAndReview() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages","(zh-Hans)","-AppleLocale","zh_CN","-preview","first"]
        app.launch()
        func tap(_ item: XCUIElement) {
            XCTAssertTrue(item.waitForExistence(timeout:35), "未找到 \(item)")
            item.tap()
        }
        tap(app.buttons["start-阅读"])
        tap(app.buttons["savePlan"])
        tap(app.tabBars.buttons["计划"])
        XCTAssertTrue(app.buttons["focusPlan"].waitForExistence(timeout:25))
        tap(app.tabBars.buttons["今天"])
        tap(app.buttons["suggest"])
        tap(app.buttons["startSuggested"])
        XCTAssertTrue(app.buttons["pause"].waitForExistence(timeout:30))
        Thread.sleep(forTimeInterval:2)
        tap(app.buttons["pause"])
        tap(app.buttons["resume"])
        tap(app.buttons["endRound"])
        tap(app.buttons["保存实际时长并结束"])
        tap(app.buttons["todo"])
        XCTAssertTrue(app.buttons["done"].waitForExistence(timeout:15))
        tap(app.tabBars.buttons["回顾"])
        app.swipeUp()
        XCTAssertTrue(app.buttons["historyRow"].waitForExistence(timeout:25))
    }
}
