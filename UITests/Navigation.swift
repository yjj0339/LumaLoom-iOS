import XCTest

final class Navigation: XCTestCase {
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
