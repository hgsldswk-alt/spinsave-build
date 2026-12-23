import XCTest

final class FlowUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        executionTimeAllowance = 900
        app = XCUIApplication()
    }

    private func waitForShareSheet(timeout: TimeInterval = 10) -> Bool {
        let candidates: [XCUIElement] = [
            app.otherElements["ActivityListView"], app.otherElements["systemShare"],
            app.navigationBars["UIActivityContentView"], app.buttons["Copy"], app.buttons["拷贝"], app.buttons["复制"],
            app.cells["Copy"], app.cells["拷贝"]
        ]
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if candidates.contains(where: { $0.exists }) { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        return false
    }
    private func launch(_ extra: [String] = [], reset: Bool = true, onboarded: Bool = true,
                        allowFirstPaywall: Bool = false) {
        app.launchArguments = ["-ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
            + (extra.contains("-clipboard-code") ? [] : ["-hide-paste-hint"])
            + (allowFirstPaywall ? [] : ["-skip-first-paywall"])
            + (reset ? ["-reset"] : []) + (onboarded ? ["-onboarded"] : []) + extra
        app.launch()
        let marker: XCUIElement
        if !onboarded { marker = app.staticTexts["onboardingTitle"] }
        else if extra.contains("-import-code") { marker = app.alerts.firstMatch }
        else if extra.contains("-settings") { marker = app.buttons["closeWheelSettings"] }
        else if extra.contains("-share") { marker = app.buttons["closeShare"] }
        else if extra.contains("-paywall") { marker = app.buttons["closePaywall"] }
        else { marker = app.staticTexts["streakValue"] }
        XCTAssertTrue(marker.waitForExistence(timeout: 10))
    }

    private func relaunchUsingSavedData() {
        app.terminate()
        app.launchArguments.removeAll { $0 == "-reset" || $0 == "-onboarded" }
        app.launch()
    }

    private func shot(_ name: String) throws {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let env = ProcessInfo.processInfo.environment
        if let directory = env["SHOTS_DIR"] ?? env["TEST_RUNNER_SHOTS_DIR"], !directory.isEmpty {
            do {
                let folder = URL(fileURLWithPath: directory, isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try png.write(to: folder.appendingPathComponent(name + ".png"))
            } catch {
                let note = XCTAttachment(string: "Host screenshot path unavailable; use xcresult attachment: \(error)")
                note.lifetime = .keepAlways
                add(note)
            }
        }
    }

    private func tap(_ identifier: String, scroll: Bool = true) {
        let button = app.buttons[identifier].firstMatch
        if scroll { reveal(button) }
        XCTAssertTrue(button.waitForExistence(timeout: 10), identifier)
        if !button.isHittable && app.keyboards.firstMatch.exists { app.typeText("\n") }
        XCTAssertTrue(button.isHittable, identifier)
        button.tap()
    }
    private func dismissAlert() {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons.firstMatch.tap()
        XCTAssertTrue(wait { !alert.exists })
    }
    private func reveal(_ element: XCUIElement) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            app.swipeDown()
        }
    }

    private func scrollToManualEstimate(_ estimate: XCUIElement) {
        let viewport = app.frame
        for _ in 0..<8 {
            if estimate.exists {
                let frame = estimate.frame
                if !frame.isEmpty && viewport.contains(frame) { return }
            }
            app.swipeUp(velocity: .slow)
        }
        XCTFail("The manual estimate did not appear in the visible settings form")
    }

    private func wait(_ predicate: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in predicate() }, object: nil)
        return XCTWaiter.wait(for: [expectation], timeout: 8) == .completed
    }

    private func cents(_ identifier: String) -> Int {
        let text = app.staticTexts[identifier].label.replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "+", with: "")
        let parts = text.split(separator: ".")
        guard (1...2).contains(parts.count), let yuan = parts.first.flatMap({ Int($0) }) else {
            XCTFail("Invalid amount: \(text)"); return -1
        }
        let fraction = parts.count == 2 ? Int(parts[1]) ?? 0 : 0
        return yuan * 100 + fraction
    }

    private func replaceText(_ identifier: String, with text: String) {
        let field = app.textFields[identifier]
        reveal(field)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let old = (field.value as? String) ?? ""
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count + 2))
        field.typeText(text)
    }

    private func finishWheelSettingsEditing() {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return }
        tap("keyboardDone", scroll: false)
        XCTAssertTrue(wait { !keyboard.exists }, "The settings keyboard did not close")
    }

    private func configureTwenty() throws {
        tap("openSettings")
        XCTAssertTrue(app.textFields["minimumAmount"].waitForExistence(timeout: 5))
        try shot("04-wheel-settings-before")
        tap("preset-20")
        XCTAssertEqual(app.textFields["minimumAmount"].value as? String, "1")
        XCTAssertEqual(app.textFields["maximumAmount"].value as? String, "20")
        XCTAssertEqual(app.switches["integersOnly"].value as? String, "1")
        try shot("05-wheel-settings-1-to-20")
        tap("saveWheel")
        XCTAssertTrue(wait { !self.app.buttons["saveWheel"].exists })
        try shot("06-wheel-settings-saved")
    }

    func testFirstLaunchSpinSaveSettingsAndShare() throws {
        launch()
        XCTAssertEqual(app.staticTexts["streakValue"].label, "0")
        XCTAssertEqual(cents("totalValue"), 0)
        try shot("01-first-launch")
        tap("openShare")
        XCTAssertTrue(app.buttons["pasteCode"].waitForExistence(timeout: 5))
        tap("closeShare", scroll: false)
        tap("spinButton", scroll: false)
        XCTAssertTrue(app.buttons["shareToday"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["markSaved"].exists)
        let amount = cents("todayAmount")
        XCTAssertTrue((100...3000).contains(amount))
        XCTAssertEqual(amount % 100, 0)
        try shot("spun")
        XCTAssertTrue(wait { self.app.staticTexts["streakValue"].label == "1" })
        XCTAssertEqual(cents("totalValue"), amount)
        XCTAssertFalse(app.buttons["spinButton"].exists)
        try shot("03-saved")
        try configureTwenty()
        app.terminate()
        launch(reset: false)
        XCTAssertEqual(cents("todayAmount"), amount)
        XCTAssertEqual(cents("totalValue"), amount)
        XCTAssertFalse(app.buttons["spinButton"].exists)
        tap("openSettings")
        XCTAssertTrue(app.textFields["maximumAmount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["maximumAmount"].value as? String, "20.00")
        tap("closeWheelSettings", scroll: false)
        app.swipeDown()
        tap("openShare")
        XCTAssertTrue(app.images["sharePreview"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["copyShareCode"].exists)
        try shot("07-share-card")
        tap("copyShareCode")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        try shot("08-share-code-copied")
        dismissAlert()
    }

    func testImportCodePreservesTodayAndRecords() throws {
        launch(["-demo", "-spun"])
        XCTAssertEqual(app.staticTexts["streakValue"].label, "13")
        XCTAssertEqual(cents("totalValue"), 25650)
        let amount = cents("todayAmount")
        try shot("09-import-before")
        app.terminate()
        launch(["-import-code", Self.importCode], reset: false)
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        try shot("10-import-confirmation")
        dismissAlert()
        XCTAssertEqual(cents("todayAmount"), amount)
        XCTAssertEqual(cents("totalValue"), 25650)
        XCTAssertFalse(app.buttons["spinButton"].exists)
        tap("openSettings")
        XCTAssertTrue(app.textFields["maximumAmount"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["maximumAmount"].value as? String, "20.00")
        try shot("11-imported-wheel")
        tap("closeWheelSettings", scroll: false)
        tap("openGoals")
        XCTAssertTrue(app.textFields["goalName"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["goalName"].value as? String, "Imported goal")
        XCTAssertEqual(app.textFields["goalAmount"].value as? String, "1000.00")
        try shot("12-imported-goal")
    }

    func testGoalRangeApplyManualEstimateAndPersistence() throws {
        launch()
        tap("openSettings")
        replaceText("calculatorTarget", with: "100")
        finishWheelSettingsEditing()
        replaceText("calculatorDays", with: "10")
        finishWheelSettingsEditing()
        tap("applyGoalRange")
        let estimate = app.staticTexts["manualEstimate"]
        scrollToManualEstimate(estimate)
        XCTAssertTrue(estimate.waitForExistence(timeout: 5))
        XCTAssertTrue(estimate.label.contains("预计 10 天"), estimate.label)
        replaceText("maximumAmount", with: "1")
        finishWheelSettingsEditing()
        scrollToManualEstimate(estimate)
        XCTAssertTrue(wait { estimate.exists && estimate.label.contains("预计 100 天") })
        try shot("23-goal-range-manual-estimate")
        tap("saveWheel")
        XCTAssertTrue(wait { !self.app.buttons["closeWheelSettings"].exists }, "Wheel settings did not close after Save")
        tap("openGoals")
        XCTAssertEqual(app.textFields["goalAmount"].value as? String, "100.00")
        tap("closeGoals", scroll: false)
        app.terminate()
        launch(reset: false)
        tap("openSettings")
        XCTAssertEqual(app.textFields["calculatorTarget"].value as? String, "100.00")
        try shot("24-goal-plan-persisted")
    }

    func testFreeTierCanSaveAndSampleStatisticsOnce() throws {
        launch(["-demo", "-free-tier", "-paywall"])
        XCTAssertTrue(app.staticTexts["paywallTitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["trialRemaining"].exists)
        try shot("13-premium-paywall")
        tap("closePaywall", scroll: false)
        XCTAssertEqual(cents("totalValue"), 23650)
        tap("spinButton", scroll: false)
        XCTAssertTrue(app.buttons["shareToday"].waitForExistence(timeout: 8))
        let amount = cents("todayAmount")
        XCTAssertTrue(wait { self.app.staticTexts["streakValue"].label == "13" })
        XCTAssertEqual(cents("totalValue"), 23650 + amount)
        try shot("14-free-tier-saved")
        XCTAssertTrue(wait { !self.app.buttons["undoToday"].exists })
        tap("openStatistics")
        let sample = app.staticTexts["premiumSampleTitle"]
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        tap("cancelPremiumSample", scroll: false)
        XCTAssertTrue(wait { !sample.exists })
        tap("openStatistics")
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        tap("confirmPremiumSample", scroll: false)
        XCTAssertTrue(app.navigationBars["统计与年度回顾"].waitForExistence(timeout: 5))
        tap("closeStatistics", scroll: false)
        tap("openStatistics")
        XCTAssertTrue(app.staticTexts["paywallTitle"].waitForExistence(timeout: 5))
        try shot("15-premium-statistics-gate")
        tap("closePaywall", scroll: false)
        tap("openHistory")
        XCTAssertTrue(sample.waitForExistence(timeout: 5))
        tap("confirmPremiumSample", scroll: false)
        XCTAssertTrue(app.navigationBars["完整历史"].waitForExistence(timeout: 5))
    }

    func testFirstPaywallAppearsAfterOnboardingAndOnlyOnce() {
        launch(onboarded: false, allowFirstPaywall: true)
        tap("onboardingCasual", scroll: false)
        XCTAssertTrue(app.staticTexts["paywallTitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["trialRemaining"].exists)
        XCTAssertEqual(app.buttons["continueToHome"].label, "继续用免费版")
        tap("continueToHome", scroll: false)
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 5))
        relaunchUsingSavedData()
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 10), "The second launch should open the home screen")
        XCTAssertFalse(app.staticTexts["paywallTitle"].exists)
    }

    func testLegacyEntitlementAndPurchasedUsersSkipFirstPaywall() {
        launch(["-legacy-entitlement"], allowFirstPaywall: true)
        XCTAssertFalse(app.staticTexts["paywallTitle"].exists)
        tap("openPaywall")
        XCTAssertTrue(app.staticTexts["trialRemaining"].waitForExistence(timeout: 5))
        app.terminate()
        launch(["-purchased"], allowFirstPaywall: true)
        XCTAssertFalse(app.staticTexts["paywallTitle"].exists)
    }

    func testFreeGoalLimitAndSettingsUpgradeCard() {
        launch()
        tap("openGoals")
        tap("addGoal")
        XCTAssertTrue(app.staticTexts["paywallTitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        tap("closePaywall", scroll: false)
        tap("openSettings")
        XCTAssertTrue(app.buttons["settingsUpgrade"].waitForExistence(timeout: 5))
        reveal(app.switches["basicReminder"])
        XCTAssertTrue(app.switches["basicReminder"].isEnabled)
    }

    func testDeleteAndRestoreCannotReroll() throws {
        launch(["-demo", "-spun"])
        let amount = cents("todayAmount")
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let c = calendar.dateComponents([.year, .month, .day], from: Date())
        let today = String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
        tap("day-" + today)
        try shot("16-record-editor")
        tap("deleteRecord")
        tap("confirmDelete", scroll: false)
        XCTAssertTrue(app.buttons["restoreToday"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["spinButton"].exists)
        XCTAssertEqual(cents("totalValue"), 23650)
        try shot("17-record-deleted")
        tap("restoreToday")
        tap("saveRecord")
        XCTAssertTrue(wait { !self.app.buttons["saveRecord"].exists })
        if app.buttons["closeAchievement"].exists { tap("closeAchievement", scroll: false) }
        XCTAssertEqual(cents("todayAmount"), amount)
        XCTAssertEqual(cents("totalValue"), 23650 + amount)
        XCTAssertFalse(app.buttons["spinButton"].exists)
        try shot("18-record-restored")
    }

    func testEnvelopeChallengeDrawsFromGridWall() throws {
        launch()
        tap("openGoals")
        let kind = app.buttons["challenge.kind"].firstMatch
        reveal(kind)
        XCTAssertTrue(kind.waitForExistence(timeout: 5))
        kind.tap()
        let option = app.buttons["100 信封挑战"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        XCTAssertTrue(wait { self.app.staticTexts["challenge.total"].exists })
        XCTAssertTrue(app.staticTexts["challenge.total"].label.contains("5050"), app.staticTexts["challenge.total"].label)
        try shot("21-challenge-picker")
        tap("saveGoal")
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 5))
        tap("spinButton", scroll: false)
        XCTAssertTrue(app.buttons["shareToday"].waitForExistence(timeout: 8))
        let left = app.staticTexts["challenge.left"].firstMatch
        reveal(left)
        XCTAssertTrue(left.waitForExistence(timeout: 5))
        XCTAssertTrue(left.label.contains("99"), left.label)
        try shot("22-challenge-wall")
    }

    func testEditedAmountAndMultipleGoalsStayIndependent() throws {
        launch(["-demo", "-spun"])
        tap("openGoals")
        XCTAssertTrue(app.textFields["goalName"].waitForExistence(timeout: 5))
        let oldName = app.textFields["goalName"].value as? String
        tap("addGoal")
        reveal(app.textFields["goalName"])
        XCTAssertTrue(wait { self.app.textFields["goalName"].exists && (self.app.textFields["goalName"].value as? String) != oldName })
        replaceText("goalName", with: "Second goal")
        try shot("19-second-goal-editor")
        if app.keyboards.firstMatch.exists { app.typeText("\n") }
        tap("saveGoal")
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 5))
        XCTAssertEqual(cents("totalValue"), 0)
        tap("spinButton", scroll: false)
        XCTAssertTrue(app.buttons["shareToday"].waitForExistence(timeout: 8))
        let secondTotal = cents("totalValue")
        try shot("20-second-goal-saved")
        tap("openGoals")
        let firstGoal = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "selectGoal-")).element(boundBy: 0)
        XCTAssertTrue(firstGoal.waitForExistence(timeout: 5))
        firstGoal.tap()
        tap("closeGoals", scroll: false)
        XCTAssertEqual(cents("totalValue"), 25650)
        XCTAssertEqual(cents("todayAmount"), 2000)
        tap("editToday")
        replaceText("recordAmount", with: "12.34")
        tap("saveRecord")
        XCTAssertTrue(wait { !self.app.buttons["saveRecord"].exists })
        XCTAssertEqual(cents("todayAmount"), 1234)
        XCTAssertEqual(cents("totalValue"), 24884)
        try shot("21-corrected-amount")
        tap("openGoals")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "selectGoal-")).element(boundBy: 1).tap()
        tap("closeGoals", scroll: false)
        XCTAssertEqual(cents("totalValue"), secondTotal)
        try shot("22-independent-goal-records")
    }

    func testOnboardingCasualTakesTwoTapsAndPersists() throws {
        launch(onboarded: false)
        try shot("onboarding-1")
        tap("onboardingCasual", scroll: false) // Tap 1: the independent first-paywall flow is disabled for this test.
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 10), "Casual onboarding should open the wheel")
        let progress = app.staticTexts.matching(NSPredicate(format: "identifier IN %@", ["goalProgressInline", "goalProgressStacked"]))
        XCTAssertFalse(progress.firstMatch.exists)
        XCTAssertFalse(app.staticTexts["projectedCompletion"].exists)
        tap("spinButton", scroll: false) // Tap 2: the first deposit is saved automatically.
        XCTAssertTrue(app.buttons["shareToday"].waitForExistence(timeout: 8), "The first draw should save and show its result")
        let amount = cents("todayAmount")
        XCTAssertTrue((100...2000).contains(amount))
        XCTAssertEqual(cents("totalValue"), amount)
        XCTAssertFalse(app.buttons["markSaved"].exists)
        try shot("25-casual-saved")
        relaunchUsingSavedData()
        XCTAssertTrue(app.buttons["shareToday"].waitForExistence(timeout: 10), "Relaunch should restore the first deposit")
        XCTAssertFalse(app.staticTexts["onboardingTitle"].exists)
        XCTAssertFalse(app.buttons["spinButton"].exists)
        XCTAssertEqual(cents("totalValue"), amount)
        tap("openSettings")
        replaceText("calculatorTarget", with: "1000")
        finishWheelSettingsEditing()
        replaceText("calculatorDays", with: "30")
        finishWheelSettingsEditing()
        tap("applyGoalRange")
        tap("saveWheel")
        XCTAssertTrue(wait { !self.app.buttons["closeWheelSettings"].exists }, "Wheel settings did not close after Save")
        let savedProgress = progress.firstMatch
        XCTAssertTrue(wait { savedProgress.exists && savedProgress.label.contains(" / ¥1000.00") },
                      "Home should show the new ¥1000 target")
        XCTAssertEqual(cents("todayAmount"), amount)
    }

    func testOnboardingGoalTakesThreeTapsWithDefaults() throws {
        launch(onboarded: false)
        tap("onboardingGoal", scroll: false) // Tap 1.
        XCTAssertEqual(app.textFields["onboardingAmount"].value as? String, "5000")
        XCTAssertEqual(app.textFields["onboardingDays"].value as? String, "100")
        XCTAssertTrue(app.otherElements["onboardingEstimate"].exists || app.staticTexts["onboardingEstimate"].exists)
        try shot("onboarding-goal")
        tap("startSaving", scroll: false) // Tap 2.
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 5))
        tap("spinButton", scroll: false) // Tap 3.
        XCTAssertTrue(app.buttons["shareToday"].waitForExistence(timeout: 8))
        XCTAssertEqual(cents("totalValue"), cents("todayAmount"))
        tap("openGoals")
        XCTAssertEqual(app.textFields["goalAmount"].value as? String, "5000.00")
        try shot("26-onboarded-goal-persisted")
    }

    func testOnboardingBackAndCustomPlanValidation() throws {
        launch(onboarded: false)
        tap("onboardingGoal", scroll: false)
        tap("onboardingBack", scroll: false)
        XCTAssertTrue(app.buttons["onboardingCasual"].exists)
        tap("onboardingGoal", scroll: false)
        replaceText("onboardingAmount", with: "0")
        XCTAssertFalse(app.buttons["startSaving"].isEnabled)
        replaceText("onboardingAmount", with: "1000")
        replaceText("onboardingDays", with: "30")
        XCTAssertTrue(app.buttons["startSaving"].isEnabled)
        tap("startSaving", scroll: false)
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 5))
        tap("openGoals")
        XCTAssertEqual(app.textFields["goalAmount"].value as? String, "1000.00")
    }

    func testUndoCannotRerollAndCanSaveAgainAfterRestart() throws {
        launch()
        tap("spinButton", scroll: false)
        XCTAssertTrue(app.buttons["undoToday"].waitForExistence(timeout: 8))
        tap("undoToday", scroll: false)
        let amount = cents("todayAmount")
        XCTAssertTrue(app.buttons["markSaved"].waitForExistence(timeout: 5))
        XCTAssertEqual(cents("totalValue"), 0)
        XCTAssertFalse(app.buttons["spinButton"].exists)
        XCTAssertTrue(app.buttons["shareToday"].exists)
        try shot("27-undone-amount-retained")
        app.terminate()
        launch(reset: false)
        XCTAssertEqual(cents("todayAmount"), amount)
        XCTAssertEqual(cents("totalValue"), 0)
        XCTAssertFalse(app.buttons["spinButton"].exists)
        tap("markSaved", scroll: false)
        XCTAssertEqual(cents("totalValue"), amount)
        XCTAssertTrue(app.buttons["undoToday"].exists)
        XCTAssertTrue(wait { !self.app.buttons["undoToday"].exists })
        XCTAssertEqual(cents("totalValue"), amount)
        XCTAssertFalse(app.buttons["markSaved"].exists)
        try shot("28-resaved-notice-expired")
    }

    func testResultShareOpensSystemSheetInOneTap() throws {
        launch(["-demo", "-spun"])
        XCTAssertTrue(app.buttons["shareToday"].label.contains("幸运数字"))
        tap("shareToday", scroll: false)
        XCTAssertTrue(waitForShareSheet())
        XCTAssertFalse(app.buttons["shareImage"].exists)
        try shot("29-direct-system-share")
    }

    func testOrdinaryResultAlsoOffersDirectShare() throws {
        launch(["-demo", "-spun", "-ordinary"])
        XCTAssertTrue(app.buttons["shareToday"].label.contains("晒一下今天的数"))
        tap("shareToday", scroll: false)
        XCTAssertTrue(waitForShareSheet())
    }

    func testOnboardingImportsFriendsWheelInOneTap() throws {
        launch(["-clipboard-code", Self.importCode], onboarded: false)
        tap("onboardingPaste", scroll: false)
        XCTAssertTrue(app.buttons["spinButton"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(app.staticTexts["onboardingTitle"].exists)
        tap("openSettings")
        XCTAssertEqual(app.textFields["maximumAmount"].value as? String, "20.00")
        XCTAssertEqual(app.textFields["calculatorTarget"].value as? String, "1000.00")
        try shot("30-onboarding-friends-wheel")
    }

    private static let importCode = "#今天存多少#eJxNjjEOwjAQBL-CtnZBKN1SUcEXLLFKLPnO6HwmoCh_j4iEYMqZLXbBE3EI0CRExEUe1Zz3w1hTQYAnG-lnqjfE4fghYJ7IgrhAsmbp8ssBkl5_6rTvszpHWrtqeSO6dQaUOt-MrXXjV_nE_YNkdazrBhmFM2Q#"

    func testStoreJapanese() throws { try storeShots("ja", language: "ja", locale: "ja_JP") }
    func testStoreEnglish() throws { try storeShots("en", language: "en", locale: "en_US") }
    func testStoreTraditionalChinese() throws { try storeShots("zh-Hant", language: "zh-Hant", locale: "zh_TW") }

    private func storeShots(_ prefix: String, language: String, locale: String) throws {
        for (name, extra) in [("home", [String]()), ("spun", ["-spun"]), ("share", ["-spun", "-share"]), ("settings", ["-settings"])] {
            app.terminate()
            app.launchArguments = ["-demo", "-hide-paste-hint", "-AppleLanguages", "(\(language))", "-AppleLocale", locale] + extra
            app.launch()
            sleep(4)
            try shot("store-\(prefix)-" + name)
        }
    }
}
