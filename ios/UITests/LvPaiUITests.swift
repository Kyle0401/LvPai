import XCTest

final class LvPaiUITests: XCTestCase {
    @MainActor
    private func launch(_ args: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"] + args
        app.launch()
        XCTAssertTrue(app.buttons["tempo"].waitForExistence(timeout: 12))
        return app
    }

    @MainActor
    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    @MainActor
    func testStartPauseResumeStop() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["调音未开启"].exists)
        capture("home")
        app.buttons["速度加一"].tap()
        XCTAssertTrue(app.buttons["tempo"].label.contains("81"))
        app.buttons["开始节拍"].tap()
        XCTAssertTrue(app.buttons["暂停节拍"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["开启调音"].exists)
        app.buttons["暂停节拍"].tap()
        XCTAssertTrue(app.buttons["继续节拍"].waitForExistence(timeout: 3))
        app.buttons["继续节拍"].tap()
        app.buttons["停止节拍"].tap()
        XCTAssertTrue(app.buttons["开始节拍"].exists)
        XCTAssertFalse(app.buttons["停止节拍"].exists)
    }

    @MainActor
    func testTypedTempoAndAccent() {
        let app = launch()
        app.buttons["tempo"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("13")
        XCTAssertFalse(app.buttons["设置速度"].isEnabled)
        field.typeText("7")
        app.buttons["设置速度"].tap()
        XCTAssertTrue(app.buttons["tempo"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["tempo"].label.contains("137"))
        app.buttons["第 1 拍，强"].tap()
        XCTAssertTrue(app.buttons["第 1 拍，次强"].exists)
    }

    @MainActor
    func testSyntheticDoubleStop() {
        let app = launch("-signal-check")
        XCTAssertTrue(app.staticTexts["偏宽 8.0 音分"].waitForExistence(timeout: 5))
        let labels = app.descendants(matching: .any)
        XCTAssertTrue(labels.matching(NSPredicate(format: "label CONTAINS %@", "偏低 3.0 音分")).firstMatch.exists)
        XCTAssertTrue(labels.matching(NSPredicate(format: "label CONTAINS %@", "偏高 5.0 音分")).firstMatch.exists)
        capture("double-stop")
        app.buttons["音程表盘"].tap()
        XCTAssertTrue(app.staticTexts["偏宽 8.0 音分"].exists)
        XCTAssertTrue(app.staticTexts["大三度  5∶4"].exists)
        capture("interval")
        app.buttons["双刻度"].tap()
        XCTAssertTrue(app.staticTexts["偏宽 8.0 音分"].exists)
    }

    @MainActor
    func testMeterAndTuning() {
        let app = launch()
        app.buttons["tuning"].tap()
        app.buttons["纯律"].tap()
        app.buttons["自然小调"].tap()
        app.buttons["D♭"].tap()
        app.buttons["完成"].tap()
        XCTAssertTrue(app.buttons["tuning"].label.contains("D♭"))
        app.buttons["节拍与训练设置"].tap()
        app.buttons["6/8"].tap()
        capture("meter")
        app.segmentedControls.buttons["训练"].tap()
        XCTAssertTrue(app.switches["渐进提速"].waitForExistence(timeout: 4))
        app.switches["渐进提速"].tap()
        app.switches["静音训练"].tap()
        capture("training")
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts["附点四分音符 / 拍"].waitForExistence(timeout: 4))
    }
}
