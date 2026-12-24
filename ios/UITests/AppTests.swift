import XCTest

/// Goes through the app as a person would, with sample answers.
@MainActor
final class AppTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(theme: String = "dark", language: String = "en", hasAgreed: Bool = true, reset: Bool = true, isMoving: Bool = false, more: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = [
            "-standIn", name.filter(\.isLetter), "-reset", reset ? "YES" : "NO", "-theme", theme, "-hasAgreed", hasAgreed ? "YES" : "NO",
            // A background that never rests makes every step slower.
            "-movingBackground", isMoving ? "YES" : "NO",
            "-AppleLanguages", "(\(language))", "-AppleLocale", language == "ar" ? "ar_KW" : "en_US",
        ] + more
        app.launch()
    }

    private func snap(_ title: String) {
        // Lets animations finish, and glass settle.
        Thread.sleep(forTimeInterval: 0.8)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = title
        shot.lifetime = .keepAlways
        add(shot)
    }

    private var message: XCUIElement { app.descendants(matching: .any).matching(identifier: "message").firstMatch }

    private func send(_ text: String, button: String = "Send message") {
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        message.tap()
        message.typeText(text)
        app.buttons[button].tap()
    }

    private func see(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let match = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 15), "Can't see “\(text)”", file: file, line: line)
    }

    /// Picks from an open menu. One tap has to be enough: on iOS 27 a menu once ignored them all.
    private func choose(_ item: String, line: UInt = #line) {
        app.buttons[item].tap()
        XCTAssertTrue(app.buttons[item].waitForNonExistence(timeout: 5), "“\(item)” did nothing", line: line)
    }

    private func waitUntilFinished(line: UInt = #line) {
        XCTAssertTrue(app.buttons["Stop reply"].waitForNonExistence(timeout: 20), "The reply never ended", line: line)
    }

    private func scrollUp() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
    }

    /// A short chat has to stay below the bar at the top.
    private func checkAnswerIsOnScreen(line: UInt = #line) {
        let answer = app.descendants(matching: .any).matching(identifier: "answer").firstMatch
        XCTAssertGreaterThan(answer.frame.minY, app.navigationBars.firstMatch.frame.maxY, "The reply is behind the top bar", line: line)
        // iOS 27 counts some room around the text.
        XCTAssertGreaterThanOrEqual(answer.frame.minX, 0, "The reply has moved sideways", line: line)
    }

    func testFirstMessageAsksToAgree() {
        launch(hasAgreed: false)
        see("How can I help?")
        snap("01 Home, dark")
        send("How do I make pour-over coffee?")
        see("Your messages go to Google")
        snap("02 Before you start")
        app.buttons["Not now"].tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        XCTAssertEqual(message.value as? String, "How do I make pour-over coffee?")
        app.buttons["Send message"].tap()
        app.buttons["I'm 18 or over, and I agree"].tap()
        see("Enjoy your")
        snap("03 Reply, end")
        scrollUp()
        scrollUp()
        snap("04 Reply, start")
    }

    func testStopEditAndVersions() {
        launch(theme: "light")
        see("How can I help?")
        snap("05 Home, light")
        send("Speak slowly")
        see("One word")
        checkAnswerIsOnScreen()
        snap("06 Streaming")
        app.buttons["Stop reply"].tap()
        see("This reply was stopped.")

        app.scrollViews.staticTexts["Speak slowly"].firstMatch.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Edit"].waitForExistence(timeout: 5))
        snap("07 Message menu")
        app.buttons["Edit"].tap()
        see("Edit message")
        snap("08 Editing")
        message.tap()
        message.typeText(", please: coffee")
        app.buttons["Cancel"].tap()
        send("coffee")
        see("Enjoy your")
        waitUntilFinished()
        app.buttons.matching(NSPredicate(format: "label == %@", "Try again")).allElementsBoundByIndex.last?.tap()
        waitUntilFinished()
        see("Version 2 of 2")
        let last = app.descendants(matching: .any).matching(identifier: "answer").allElementsBoundByIndex.last
        XCTAssertGreaterThanOrEqual(last?.frame.minX ?? -1, 0, "The reply has moved sideways")
        snap("09 Versions, light")
        app.buttons["Previous version"].firstMatch.tap()
        see("Version 1 of 2")
    }

    func testListOfChats() {
        launch()
        send("Plan a weekend trip to Failaka island")
        see("Enjoy your")
        app.navigationBars.buttons["Plan a weekend trip to Failaka island"].tap()
        XCTAssertTrue(app.buttons["Rename"].waitForExistence(timeout: 5))
        snap("09 Chat options")
        choose("Pin")
        app.navigationBars.buttons.firstMatch.tap()
        see("Pinned")
        snap("10 Chats")
        let row = app.staticTexts["Plan a weekend trip to Failaka island"].firstMatch
        row.swipeRight()
        app.buttons["Unpin"].firstMatch.tap()
        see("Today")

        let search = app.searchFields.firstMatch
        search.tap()
        search.typeText("circles")
        see("100 ml, in circles")
        snap("11 Search")
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "100 ml, in circles")).firstMatch.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        snap("12 Found in a chat")

        // Closing the app loses nothing.
        app.terminate()
        launch(reset: false)
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.swipeLeft()
        app.buttons["Delete"].firstMatch.tap()
        see("Chat deleted")
        snap("13 Undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    func testProblems() {
        launch()
        send("offline")
        see("Couldn't reach Almail AI")
        app.buttons["New chat"].firstMatch.tap()
        send("limit")
        see("Try again in 0:")
        snap("14 Limit")
        app.buttons["New chat"].firstMatch.tap()
        send("cut")
        see("This reply was interrupted.")
        checkAnswerIsOnScreen()
        snap("15 Interrupted")
        app.buttons["Continue"].tap()
        see("This is the first half, and this is the rest of it.")
    }

    func testThinkLongerAndTemporaryChat() {
        launch()
        XCTAssertTrue(app.buttons["Temporary chat"].waitForExistence(timeout: 20))
        app.buttons["Temporary chat"].tap()
        see("This chat won't be saved.")
        snap("16 Temporary chat")
        app.buttons["Add files and tools"].tap()
        XCTAssertTrue(app.buttons["Think longer"].waitForExistence(timeout: 5))
        snap("17 Add menu")
        choose("Think longer")
        XCTAssertTrue(app.buttons["Turn off Think longer"].waitForExistence(timeout: 5))
        send("A few words")
        see("Thinking longer")
        snap("18 Thinking longer")
        see("Enjoy your")
        see("Messages left today: 3")
        app.navigationBars.buttons.firstMatch.tap()
        see("Your chats will show up here.")
    }

    func testSettings() {
        launch()
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Haptics"].waitForExistence(timeout: 5))
        snap("19 Settings")
    }

    func testArabic() {
        launch(language: "ar", hasAgreed: false)
        see("كيف يمكنني مساعدتك؟")
        snap("20 Home, Arabic")
        send("كيف أحضّر القهوة؟", button: "إرسال الرسالة")
        see("رسائلك تُرسل إلى Google")
        snap("21 Before you start, Arabic")
        app.buttons["عمري 18 عامًا أو أكثر، وأوافق"].tap()
        see("متوسط")
        snap("22 Reply, Arabic")
        app.navigationBars.buttons.firstMatch.tap()
        see("البحث في المحادثات")
        snap("23 Chats, Arabic")
        app.buttons["الإعدادات"].tap()
        see("خلفية متحركة")
        snap("24 Settings, Arabic")
    }

    func testLargeText() {
        launch(theme: "light", more: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        see("How can I help?")
        snap("25 Home, large text")
        send("coffee")
        see("Enjoy your")
        snap("26 Reply, large text")
    }

    func testAccessibility() throws {
        launch()
        see("How can I help?")
        // Contrast can't be measured over moving glass, so it's judged by eye.
        try audit([.elementDetection, .hitRegion, .sufficientElementDescription, .trait])
        send("coffee")
        see("Enjoy your")
        try audit([.hitRegion, .sufficientElementDescription, .trait])
    }

    /// Finds every problem before failing, so they can be fixed together.
    private func audit(_ kinds: XCUIAccessibilityAuditType, line: UInt = #line) throws {
        var problems: [String] = []
        try app.performAccessibilityAudit(for: kinds) { issue in
            problems.append("\(issue.compactDescription): “\(issue.element?.label ?? "?")” \(issue.element?.frame ?? .zero)")
            return true
        }
        XCTAssertEqual(problems, [], line: line)
    }

    func testMovingBackgroundAndHomeScreen() {
        launch(isMoving: true)
        see("How can I help?")
        XCUIDevice.shared.press(.home)
        snap("27 Home Screen")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = springboard.icons["Almail AI"].firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
    }
}
