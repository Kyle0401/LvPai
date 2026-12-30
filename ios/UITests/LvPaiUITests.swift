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
        // The transport buttons update immediately. A bar label requires
        // the audio renderer to have delivered a real tick.
        let bar = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "第 [0-9]+ 小节.*")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["开启调音"].exists)
        app.buttons["暂停节拍"].tap()
        XCTAssertTrue(app.buttons["继续节拍"].waitForExistence(timeout: 3))
        let pausedBar = bar.label
        app.buttons["继续节拍"].tap()
        let advanced = NSPredicate(format: "label MATCHES %@ AND label != %@", "第 [0-9]+ 小节.*", pausedBar)
        XCTAssertTrue(app.staticTexts.matching(advanced).firstMatch.waitForExistence(timeout: 8))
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
        XCTAssertEqual(field.value as? String, "137")
        let confirm = app.buttons["设置速度"]
        XCTAssertTrue(confirm.isEnabled)
        // Tapping a control with XCTest can first collapse the iPad keyboard,
        // moving the whole sheet between hit-testing and the touch event.
        let dismissKeyboard = app.keyboards.buttons["隐藏键盘"].firstMatch
        if dismissKeyboard.exists && dismissKeyboard.isHittable { dismissKeyboard.tap() }
        confirm.tap()
        let expected = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "tempo", "137 BPM")
        XCTAssertTrue(app.buttons.matching(expected).firstMatch.waitForExistence(timeout: 5))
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
    func testManualPitchModeSwitch() {
        let app = launch()
        XCTAssertTrue(app.buttons["单音"].exists)
        XCTAssertTrue(app.buttons["双音"].exists)
        XCTAssertTrue(app.staticTexts["开启后只识别一个音"].waitForExistence(timeout: 3))
        app.buttons["双音"].tap()
        XCTAssertTrue(app.staticTexts["开启后同时识别两个音"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["双刻度"].waitForExistence(timeout: 3))
        app.buttons["单音"].tap()
        XCTAssertTrue(app.staticTexts["开启后只识别一个音"].waitForExistence(timeout: 3))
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
