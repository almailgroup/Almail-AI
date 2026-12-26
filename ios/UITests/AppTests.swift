import XCTest

/// Goes through the app as a person would, with sample answers.
@MainActor
final class AppTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(theme: String = "dark", language: String = "en", hasAgreed: Bool = true, reset: Bool = true, isMoving: Bool = false, backdrop: String = "aurora", more: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = [
            "-standIn", name.filter(\.isLetter), "-reset", reset ? "YES" : "NO", "-theme", theme, "-hasAgreed", hasAgreed ? "YES" : "NO",
            // A background that never rests makes every step slower.
            "-movingBackground", isMoving ? "YES" : "NO", "-backdrop", backdrop,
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
        XCTAssertTrue(match.waitForExistence(timeout: 40), "Can't see “\(text)”", file: file, line: line)
    }

    /// Picks from an open menu. One tap has to be enough: on iOS 27 a menu once ignored them all.
    private func choose(_ item: String, line: UInt = #line) {
        app.buttons[item].tap()
        XCTAssertTrue(app.buttons[item].waitForNonExistence(timeout: 5), "“\(item)” did nothing", line: line)
    }

    private func waitUntilFinished(line: UInt = #line) {
        XCTAssertTrue(app.buttons["Stop reply"].waitForNonExistence(timeout: 40), "The reply never ended", line: line)
    }

    private func openSidebar(_ button: String = "Open sidebar") {
        app.buttons[button].tap()
        // Slides into place.
        Thread.sleep(forTimeInterval: 0.6)
    }

    /// The button in the bar. The closed sidebar has one too, and tests can see that.
    private func startNewChat() {
        app.navigationBars.buttons["New chat"].firstMatch.tap()
    }

    /// A short chat has to stay below the bar at the top.
    private func checkAnswerIsOnScreen(line: UInt = #line) {
        let answer = app.descendants(matching: .any).matching(identifier: "answer").firstMatch
        XCTAssertGreaterThan(answer.frame.minY, app.navigationBars.firstMatch.frame.maxY, "The reply is behind the top bar", line: line)
        // iOS 27 counts some room around the text.
        XCTAssertGreaterThanOrEqual(answer.frame.minX, 0, "The reply has moved sideways", line: line)
    }

    private func scrollToEnd() {
        let button = app.buttons["Scroll to latest message"]
        if button.waitForExistence(timeout: 2) { button.tap() }
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// A question that was just sent is near the top, with its reply right below it.
    private func checkQuestionIsAtTop(_ text: String, line: UInt = #line) {
        Thread.sleep(forTimeInterval: 1.2)
        let question = app.scrollViews.staticTexts[text].firstMatch.frame
        let answer = app.descendants(matching: .any).matching(identifier: "answer").allElementsBoundByIndex.last?.frame ?? .zero
        // Any higher, and it's hidden behind the bar. On an iPad the bar is a little higher.
        XCTAssertTrue((90...170).contains(question.minY), "“\(text)” isn't at the top: \(question)", line: line)
        XCTAssertTrue((question.maxY...question.maxY + 90).contains(answer.minY), "The reply isn't right below “\(text)”: \(answer)", line: line)
    }

    /// The plus and the microphone are level with the text, and equally far from the ends.
    private func checkMessageBar(line: UInt = #line) {
        let plus = app.buttons["Add files and tools"].frame, microphone = app.buttons["Voice typing"].frame
        XCTAssertEqual(plus.midY, message.frame.midY, accuracy: 1, "The plus isn't level with the text", line: line)
        XCTAssertEqual(microphone.midY, message.frame.midY, accuracy: 1, "The microphone isn't level with the text", line: line)
        // An iPad keeps the sidebar beside the page.
        let start: CGFloat = UIDevice.current.userInterfaceIdiom == .pad ? 320 : 0
        XCTAssertEqual(plus.midX - start, app.frame.width - microphone.midX, accuracy: 1, "The icons aren't equally far from the ends", line: line)
    }

    /// A tap anywhere above the message box puts the keyboard away.
    private func checkTapHidesKeyboard(line: UInt = #line) {
        message.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "No keyboard", line: line)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard stays up", line: line)
    }

    func testFirstMessageAsksToAgree() {
        launch(hasAgreed: false)
        see("How can I help?")
        checkMessageBar()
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
        waitUntilFinished()
        checkQuestionIsAtTop("How do I make pour-over coffee?")
        snap("03 Reply, start")
        scrollToEnd()
        snap("04 Reply, end")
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
        // Even though there's a chat above it.
        checkQuestionIsAtTop("coffee")
        snap("08b Second question")
        scrollToEnd()
        app.buttons.matching(NSPredicate(format: "label == %@", "Try again")).allElementsBoundByIndex.last?.tap()
        waitUntilFinished()
        see("Version 2 of 2")
        scrollToEnd()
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
        waitUntilFinished()
        app.buttons["Chat options"].tap()
        XCTAssertTrue(app.buttons["Rename"].waitForExistence(timeout: 5))
        snap("09 Chat options")
        choose("Pin")
        openSidebar()
        see("Pinned")
        snap("10 Sidebar")
        let row = app.buttons["Plan a weekend trip to Failaka island"].firstMatch
        row.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Unpin"].waitForExistence(timeout: 5))
        snap("10b Chat menu")
        app.buttons["Unpin"].tap()
        see("Recents")

        app.buttons["Search"].tap()
        let search = app.textFields["search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.typeText("circles")
        // The same words are in the chat beside the sidebar, so this looks for the row.
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "100 ml, in circles")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 5), "The result doesn't show what was found")
        snap("11 Search")
        result.tap()
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        snap("12 Found in a chat")

        // Closing the app loses nothing.
        app.terminate()
        launch(reset: false)
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        // A swipe opens the sidebar too.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.35)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.35)))
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Close sidebar"].firstMatch.waitForExistence(timeout: 5))
        row.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Delete"].waitForExistence(timeout: 5))
        app.buttons["Delete"].tap()
        see("Chat deleted")
        snap("13 Undo")
        app.buttons["Undo"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
    }

    func testProblems() {
        launch()
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        // The room beside a suggestion isn't part of it.
        XCTAssertLessThan(app.buttons["Write an email"].frame.maxX, app.frame.width * 0.7)
        checkTapHidesKeyboard()
        send("offline")
        see("Couldn't reach Almail AI")
        checkTapHidesKeyboard()
        startNewChat()
        send("limit")
        see("Try again in 0:")
        snap("14 Limit")
        startNewChat()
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
        openSidebar()
        see("Your chats will show up here.")
    }

    func testSettings() {
        launch()
        XCTAssertTrue(message.waitForExistence(timeout: 20))
        openSidebar()
        app.buttons["Settings"].tap()
        see("Privacy and data")
        snap("19 Settings")
        app.staticTexts["General"].firstMatch.tap()
        see("Haptics")
        snap("19b General")
        app.navigationBars["General"].buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        // The sidebar behind has one too, so look only in the list of settings.
        app.collectionViews.staticTexts["Customize"].firstMatch.tap()
        let christmas = app.buttons["Christmas"]
        XCTAssertTrue(christmas.waitForExistence(timeout: 5))
        snap("19c Customize")
        christmas.tap()
        XCTAssertTrue(christmas.isSelected, "Christmas wasn't chosen")
        XCTAssertFalse(app.buttons["Aurora"].isSelected)
        XCTAssertTrue(app.switches["Moving background"].exists)
        snap("19d Christmas chosen")
    }

    /// Links open on top of the chat, or in the browser if that was chosen.
    func testLinks() {
        for place in ["app", "browser"] {
            launch(more: ["-links", place])
            send("How do I make coffee?")
            waitUntilFinished()
            scrollToEnd()
            let line = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Enjoy your")).firstMatch
            XCTAssertTrue(line.waitForExistence(timeout: 10))
            let link = app.links["coffee"]
            if link.exists { link.tap() } else { line.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap() }
            guard place == "app" else {
                XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(for: .runningForeground, timeout: 20), "The browser didn't open")
                continue
            }
            let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "Done"])).firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 20), "The page didn't open in the app")
            Thread.sleep(forTimeInterval: 3)
            snap("26 Link in the app")
            print("BROWSER BUTTONS", app.buttons.allElementsBoundByIndex.map(\.label))
            XCTAssertEqual(app.state, .runningForeground)
            close.tap()
            XCTAssertTrue(message.waitForExistence(timeout: 10))
            XCTAssertTrue(line.isHittable, "The chat didn't come back")
        }
    }

    func testClosing() {
        for sheet in ["NO", "YES"] {
            for first in ["close", "safari"] {
                launch(more: ["-links", "app", "-pageAsSheet", sheet])
                send("How do I make coffee?")
                waitUntilFinished()
                scrollToEnd()
                app.links["coffee"].tap()
                let close = app.buttons["Close"]
                print("PROBE", sheet, first, "opened", close.waitForExistence(timeout: 20))
                Thread.sleep(forTimeInterval: 5)
                snap("Probe \(sheet) \(first)")
                if first == "safari" {
                    app.buttons["Open in Safari"].tap()
                    print("PROBE", sheet, "Safari opened", XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(for: .runningForeground, timeout: 12))
                    continue
                }
                let ways: [(String, () -> Void)] = [
                    ("tap", { close.tap() }),
                    ("tap again", { close.tap() }),
                    ("place", { self.app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: close.frame.midX, dy: close.frame.midY)).tap() }),
                    ("press", { close.press(forDuration: 0.25) }),
                    ("edge", { let w = self.app.windows.firstMatch; w.coordinate(withNormalizedOffset: CGVector(dx: 0.002, dy: 0.5)).press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5))) }),
                    ("down", { let w = self.app.windows.firstMatch; w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95))) }),
                ]
                for (name, act) in ways {
                    act()
                    let gone = close.waitForNonExistence(timeout: 4)
                    print("PROBE", sheet, name, "closed", gone, "chat", message.exists)
                    if gone { break }
                }
            }
        }
    }

    func testChristmasAndSearching() {
        launch(backdrop: "christmas")
        see("How can I help?")
        checkMessageBar()
        snap("19e Christmas")
        send("Look up coffee")
        see("Searching the web")
        snap("19f Searching")
        see("Enjoy your")
        checkQuestionIsAtTop("Look up coffee")
        snap("19g Christmas chat")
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
        openSidebar("فتح الشريط الجانبي")
        see("الأحدث")
        snap("23 Sidebar, Arabic")
        app.buttons["الإعدادات"].tap()
        see("الخصوصية والبيانات")
        snap("24 Settings, Arabic")
    }

    func testLargeText() {
        launch(theme: "light", more: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        see("How can I help?")
        checkMessageBar()
        XCTAssertLessThan(app.buttons["Write an email"].frame.maxX, app.frame.width, "It doesn't fit")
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
        if UIDevice.current.userInterfaceIdiom == .phone {
            XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5), "The keyboard hides the reply")
        }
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
        Thread.sleep(forTimeInterval: 2)
        let before = XCUIScreen.main.screenshot().image
        Thread.sleep(forTimeInterval: 5)
        let after = XCUIScreen.main.screenshot().image
        snap("26b Moving background")
        XCTAssertGreaterThan(difference(before, after), 1, "The background stands still")
        XCUIDevice.shared.press(.home)
        snap("27 Home Screen")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let icon = springboard.icons["Almail AI"].firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
    }

    /// How far apart two pictures are on average, from 0 to 255. The clock at the top is left out.
    private func difference(_ first: UIImage, _ second: UIImage) -> Double {
        let (width, height) = (60, 130)
        func dots(_ image: UIImage) -> [UInt8] {
            var dots = [UInt8](repeating: 0, count: width * height * 4)
            let context = CGContext(
                data: &dots, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            if let picture = image.cgImage { context?.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height)) }
            return Array(dots[(width * 4 * 15)...])
        }
        let (a, b) = (dots(first), dots(second))
        return zip(a, b).reduce(0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(a.count)
    }
}
