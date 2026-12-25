import XCTest
import StoreKitTest
import UIKit

final class AlongUITests: XCTestCase {
    private var app: XCUIApplication!
    private var journalSession = UUID()

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        journalSession = UUID()
    }

    override func tearDownWithError() throws {
        if (testRun?.failureCount ?? 0) > 0 {
            capture("failure-\(name)")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "Failure hierarchy"; hierarchy.lifetime = .keepAlways; add(hierarchy)
        }
        app.terminate()
        app = nil
    }

    /// The four shipping tabs. Profile & settings opens from the monogram avatar on Today.
    private func navigationTab(_ title: String) -> XCUIElement {
        let name = title == "Home" ? "Today" : title
        if UIDevice.current.userInterfaceIdiom != .pad { return app.tabBars.buttons[name] }
        // iPadOS presents the system tabs as top-bar buttons, not a TabBar.
        let icons = [
            "Today": "sun.max.fill",
            "Protocol": "list.clipboard.fill",
            "Progress": "chart.bar.fill",
            "Vault": "cross.vial.fill"
        ]
        return app.buttons.matching(identifier: icons[name] ?? name).matching(NSPredicate(format: "label == %@", name)).firstMatch
    }

    /// Opens the Profile & settings sheet from the monogram avatar on Today.
    private func openSettings(file: StaticString = #filePath, line: UInt = #line) {
        let today = navigationTab("Today")
        if today.exists { today.tap() }
        tap("today.settings", file: file, line: line)
        XCTAssertTrue(element("settings.done").waitForExistence(timeout: 5), "Profile sheet must open from Today", file: file, line: line)
    }

    /// Dismisses the Profile & settings sheet so a tab can be reached again.
    private func closeSettings(file: StaticString = #filePath, line: UInt = #line) {
        tap("settings.done", file: file, line: line)
        XCTAssertTrue(navigationTab("Today").waitForExistence(timeout: 5), file: file, line: line)
    }

    /// Every launch, including persistence checks, stays in the UI-test data directory.
    private func launchSandbox(reset: Bool = true, arguments: [String] = []) {
        app.launchArguments = ["--ui-testing", "--test-journal", journalSession.uuidString] + (reset ? ["--reset-demo"] : []) + arguments
        app.launch()
    }

    private func capture(_ name: String) {
        if !name.hasPrefix("failure-") {
            // SwiftUI updates the accessibility tree before its slide and sheet transitions finish.
            let toast = element("journal.toast")
            if toast.exists { _ = toast.waitForNonExistence(timeout: 4) }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.8))
        }
        // Capture the composited screen, including native bars and safe areas.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Primary buttons pinned over the scrolling page.
    private static let pinnedActions = [
        "setup.continue", "setup.subscribe", "setup.weight.save", "peptide.save", "dose.save", "note.save", "feeling.save",
        "feelings.day.continue", "progress.day.log", "progress.weight.save", "plan.start", "profile.name.save", "membership.subscribe",
        "protocol.break.save", "health.import", "transfer.add", "vault.add.save", "vault.alert.save", "vault.amount.save",
        "vault.edit.save", "vault.mix.save", "vault.open.save", "vault.stock.save", "vault.used.date.save"
    ]

    /// XCTest calls a control hittable while it sits under a pinned footer or the
    /// floating tab bar, and the tap then lands on whatever covers it.
    private func isReachable(_ element: XCUIElement) -> Bool {
        guard element.exists, element.isHittable else { return false }
        let frame = element.frame, center = CGPoint(x: frame.midX, y: frame.midY)
        guard app.frame.contains(center) else { return false }
        let pinned = app.buttons.matching(NSPredicate(format: "identifier IN %@ AND identifier != %@", Self.pinnedActions, element.identifier))
        for action in pinned.allElementsBoundByIndex where action.isHittable {
            if action.frame.intersects(frame.insetBy(dx: 1, dy: 1)) { return false }
            // The footer runs on to the bottom edge, so it also covers page content lower than its button.
            if center.y > action.frame.minY && isInPage(element) && !isInPage(action) { return false }
        }
        let tabs = app.tabBars.firstMatch
        return !(tabs.exists && tabs.isHittable && tabs.frame.contains(center))
    }

    /// Whether a control scrolls with the page rather than belonging to a bar pinned over it.
    private func isInPage(_ element: XCUIElement) -> Bool {
        let same = NSPredicate(format: "identifier == %@ AND label == %@", element.identifier, element.label)
        return app.scrollViews.descendants(matching: element.elementType).matching(same).firstMatch.exists
    }

    private func reveal(_ element: XCUIElement, centerInScroll: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<12 {
            if !centerInScroll && isReachable(element) { return }
            // Keep the gesture inside visible content. At large text sizes the
            // fixed footer occupies much more of the screen; a keyboard also
            // makes screen-relative swipes miss the scroll view entirely.
            // The page is the tallest one on top: a row of chips scrolls too.
            let scroll = app.scrollViews.allElementsBoundByIndex.filter(\.isHittable).reversed()
                .max { $0.frame.height < $1.frame.height } ?? app.scrollViews.firstMatch
            let visible = scroll.exists ? scroll.frame.intersection(app.frame) : app.frame
            let bounds = visible.isEmpty ? app.frame : visible
            let top = max(bounds.minY + 16, app.frame.minY + 100)
            var bottom = min(bounds.maxY - 16, app.frame.maxY - 100)
            if app.keyboards.firstMatch.exists { bottom = min(bottom, app.keyboards.firstMatch.frame.minY - 12) }
            for action in app.buttons.matching(NSPredicate(format: "identifier IN %@", Self.pinnedActions)).allElementsBoundByIndex
            where action.isHittable { bottom = min(bottom, action.frame.minY - 16) }
            // At the largest text sizes, the pinned membership disclosure
            // occupies several lines above the purchase button.
            if app.buttons["setup.subscribe"].exists {
                let disclosure = app.staticTexts["membership.charge"]
                if disclosure.exists { bottom = min(bottom, disclosure.frame.minY - 16) }
            }
            if centerInScroll && element.exists && element.isHittable && element.frame.midY > top && element.frame.midY < bottom { return }
            let height = max(80, bottom - top)
            let above = element.exists && element.frame.midY < top
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: app.frame.width * 0.5, dy: top + height * (above ? 0.25 : 0.85)))
            let end = origin.withOffset(CGVector(dx: app.frame.width * 0.5, dy: top + height * (above ? 0.85 : 0.25)))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        if centerInScroll { XCTFail("Expected control centre inside scrollable content: \(element)", file: file, line: line); return }
        XCTAssertTrue(element.exists && element.isHittable, "Expected visible control: \(element)", file: file, line: line)
    }

    private func tap(_ identifier: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[identifier]
        // A lazy Form may not mount an offscreen row until it scrolls into view.
        // Waiting for existence before scrolling would fail on a valid control.
        reveal(button, file: file, line: line)
        XCTAssertTrue(button.exists, "Missing button after scrolling: \(identifier)", file: file, line: line)
        XCTAssertTrue(button.isEnabled, "Disabled button: \(identifier)", file: file, line: line)
        button.tap()
    }

    private func assertSetupStep(_ step: String, file: StaticString = #filePath, line: UInt = #line) {
        let screen = app.descendants(matching: .any).matching(identifier: "setup.screen.\(step)").firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "Expected setup screen \(step)", file: file, line: line)
        XCTAssertFalse(navigationTab("Today").exists, "Setup must not unlock the app", file: file, line: line)
    }

    private func selectIfPresent(_ identifier: String) {
        let button = app.buttons[identifier]
        if button.exists && !button.isSelected {
            reveal(button, centerInScroll: true)
            button.tap()
        }
    }

    private func chooseBirthday(age: Int) {
        let year = app.pickerWheels.element(boundBy: 2)
        XCTAssertTrue(year.waitForExistence(timeout: 5))
        reveal(year)
        year.adjust(toPickerWheelValue: String(Calendar.current.component(.year, from: Date()) - age))
    }

    private func confirmBirthday() {
        chooseBirthday(age: 30)
        tap("setup.continue")
        XCTAssertTrue(app.buttons["setup.age.confirm"].waitForExistence(timeout: 5))
        tap("setup.age.confirm")
    }

    /// Answers whatever the current screen asks, then continues.
    private func answerAndContinue(_ step: String) {
        switch step {
        case "welcome": tap("setup.continue"); return
        case "birthday": confirmBirthday(); return
        case "experience": selectIfPresent("setup.experience.planning")
        case "goals":
            selectIfPresent("setup.goal.weightLoss")
            selectIfPresent("setup.goal.recovery")
        case "focus": selectIfPresent("setup.focus.family")
        case "showcase": tap("setup.example.try")
        case "horizon": selectIfPresent("setup.horizon.history")
        case "compounds": selectIfPresent("setup.compound.BPC-157")
        case "frequency": selectIfPresent("setup.frequency.fewPerWeek")
        case "doseTime":
            selectIfPresent("setup.weekday.2")
            selectIfPresent("setup.weekday.4")
        case "obstacles": selectIfPresent("setup.obstacle.forgetting")
        default: break
        }
        if step == "reminders" { tap("setup.reminders.skip") } else { tap("setup.continue") }
    }

    private let setupOrder = ["welcome", "birthday", "experience", "goals", "focus", "obstacles",
                              "showcase", "horizon", "weight", "target", "commitment", "compounds", "shelf", "frequency",
                              "doseTime", "trust", "reminders"]

    /// Follow guided setup from the welcome screen to the membership offer.
    private func advanceThroughSetup(until last: String = "paywall") {
        for step in setupOrder {
            if step == last { assertSetupStep(step); return }
            assertSetupStep(step)
            if step == "goals" { capture("setup-\(step)") }
            answerAndContinue(step)
        }
        assertSetupStep("plan")
        if last == "plan" { return }
        tap("setup.continue")
        assertSetupStep("account")
        fillAccountAndContinue()
        assertSetupStep("paywall")
    }

    private func fillAccountAndContinue() {
        let email = app.textFields["setup.account.email"]
        if !email.exists {
            XCTAssertTrue(app.buttons["setup.continue"].label.contains("this iPhone"))
            tap("setup.continue")
            return
        }
        reveal(email)
        email.tap()
        email.typeText("uitest@along.dev")
        let password = app.secureTextFields["setup.account.password"]
        if password.exists {
            reveal(password)
            password.tap()
            password.typeText("along-test-password")
        }
        tap("setup.continue")
    }

    /// Setup ends on the first-run tour, which covers Today until it's skipped.
    private func skipTour(file: StaticString = #filePath, line: UInt = #line) {
        let skip = app.buttons["tutorial.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10), "Finishing setup starts the first-run tour", file: file, line: line)
        skip.tap()
        XCTAssertTrue(skip.waitForNonExistence(timeout: 4), file: file, line: line)
    }

    private func launchSampleJourney() {
        launchSandbox(arguments: ["--sample-journey"])
        XCTAssertTrue(navigationTab("Today").waitForExistence(timeout: 10))
        XCTAssertTrue(element("today.title").waitForExistence(timeout: 5))
    }

    private func recordedDays() -> Int {
        let value = app.staticTexts["journey.daysRecorded"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        reveal(value)
        let count = Int(value.label)
        XCTAssertNotNil(count, "The recorded-days metric should expose its numeric value")
        return count ?? -1
    }

    func testCompanionDesignReview() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        for (name, arguments) in [("light", [String]()), ("dark", ["--dark-review"]), ("large", ["--dark-review", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])] {
            launchSandbox(arguments: ["--sample-journey", "--pip-preview-days", "7"] + arguments)
            XCTAssertTrue(navigationTab("Today").waitForExistence(timeout: 5))
            capture("today-\(name)")
            tap("How’s today feeling?")
            reveal(app.buttons["Save this moment"])
            app.buttons["Close"].tap()
            navigationTab("Pip").tap()
            capture("pip-\(name)")
            tap("companion.accessory.scarf")
            XCTAssertTrue(app.buttons["companion.accessory.scarf"].isSelected)
            app.terminate()
        }
    }

    func testRoomOpensCompanionAndKeepsakePersists() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSandbox(arguments: ["--sample-journey", "--pip-preview-days", "3"])
        XCTAssertTrue(navigationTab("Today").waitForExistence(timeout: 10))
        tap("today.companion")
        XCTAssertTrue(navigationTab("Pip").isSelected)
        tap("companion.accessory.scarf")
        XCTAssertTrue(app.buttons["companion.accessory.scarf"].isSelected)
        app.terminate()
        launchSandbox(reset: false)
        tap("today.companion")
        let scarf = app.buttons["companion.accessory.scarf"]
        reveal(scarf)
        XCTAssertTrue(scarf.isSelected, "Chosen keepsake must survive restarting the app")
        capture("pip-selected-scarf")
    }

    func testPipPettingStoriesAndDiscoveryPersistence() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        tap("pet.greet")
        XCTAssertEqual(app.buttons["pet.greet"].value as? String, "Hello, little friend.")
        capture("pip-petting")
        tap("today.companion")
        tap("pet.story.open")
        capture("pip-story-question")
        tap("pet.story.rain")
        XCTAssertTrue(app.staticTexts["Rainy-day rhythms"].waitForExistence(timeout: 5))
        capture("pip-story-discovery")
        tap("Back to Pip")
        let discovery = app.buttons["pet.discovery.window"]
        reveal(discovery)
        XCTAssertTrue(discovery.exists)
        app.terminate()
        launchSandbox(reset: false)
        navigationTab("Pip").tap()
        reveal(app.buttons["pet.discovery.window"])
        XCTAssertTrue(app.buttons["pet.discovery.window"].exists)
    }

    func testRealRoutineEarnsKeepsakeAndPersistsWithoutFakeCheckIn() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        tap("today.companion")
        XCTAssertEqual(app.staticTexts["pet.progress.count"].label, "0 recorded days", "Samples cannot earn progress")
        tap("companion.accessory.scarf")
        XCTAssertFalse(app.buttons["companion.accessory.scarf"].isSelected, "Locked keepsakes only preview")
        navigationTab("Today").tap()
        tap("today.routine.movement")
        XCTAssertTrue(app.buttons["today.routine.movement"].label.contains("recorded today"))
        XCTAssertTrue(app.buttons["today.checkIn"].label.contains("How’s today feeling?"), "Routine logging cannot invent a check-in")
        tap("pet.reward.ready")
        capture("release-first-keepsake")
        tap("pet.reward.claim")
        XCTAssertTrue(app.staticTexts["At home in your room"].waitForExistence(timeout: 5))
        tap("Back to my day")
        tap("today.routine.movement")
        app.terminate()
        launchSandbox(reset: false)
        tap("today.companion")
        XCTAssertEqual(app.staticTexts["pet.progress.count"].label, "1 recorded day")
        reveal(app.buttons["pet.room.notebook"])
        XCTAssertTrue(app.buttons["pet.room.notebook"].label.contains("In your room"))
        capture("release-earned-notebook")
    }

    func testRoutineHistoryCanBeEditedAndFound() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        tap("today.routine.movement")
        navigationTab("Journey").tap()
        let search = app.textFields["journey.search"]
        reveal(search, centerInScroll: true); search.tap(); search.typeText("Moved\n")
        app.swipeUp()
        tap("journey.routineRecord")
        XCTAssertTrue(app.navigationBars["Your routines"].waitForExistence(timeout: 5))
        capture("release-routine-record")
        tap("Moved in my own way")
        tap("Update routines")
        navigationTab("Pip").tap()
        XCTAssertEqual(app.staticTexts["pet.progress.count"].label, "1 recorded day", "Editing routine history preserves cumulative progress")
    }

    func testBackupAndReminderScreensAreAvailableInPreview() {
        launchSampleJourney()
        openSettings()
        tap("settings.reminders")
        reveal(app.staticTexts["reminders.status"])
        XCTAssertTrue(app.staticTexts["reminders.status"].label.contains("disabled"))
        XCTAssertFalse(app.switches["reminders.enabled"].firstMatch.isEnabled, "Preview must never schedule real notifications")
        capture("release-reminder-controls")
        app.navigationBars["Reminders"].buttons.firstMatch.tap()
        tap("settings.backup")
        XCTAssertTrue(app.navigationBars["Backup & restore"].waitForExistence(timeout: 5))
        reveal(app.buttons["backup.export"])
        capture("release-backup-controls")
        XCTAssertTrue(app.buttons["backup.export"].isEnabled)
        app.navigationBars["Backup & restore"].buttons.firstMatch.tap()
        XCTAssertTrue(element("settings.done").exists, "Backup returns to Settings")
    }

    func testDevLabCanPreviewEarnedRoomAndStories() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSandbox()
        tap("dev.open")
        tap("dev.scenario.allKeepsakes")
        XCTAssertTrue(navigationTab("Pip").waitForExistence(timeout: 5))
        navigationTab("Pip").tap()
        XCTAssertEqual(app.staticTexts["pet.progress.count"].label, "60 recorded days")
        for item in ["notebook", "plant", "lantern", "stars"] {
            tap("pet.room.\(item)")
            tap("pet.reward.claim")
            tap("Back to my day")
        }
        for _ in 0..<5 { app.swipeDown() }
        capture("release-pip-room-complete")
        tap("pet.story.open")
        XCTAssertTrue(app.buttons["pet.story.rain"].waitForExistence(timeout: 5))
    }

    func testUnpaidDataControlsRemainAvailable() {
        launchSandbox(arguments: ["--setup-step", "paywall"])
        assertSetupStep("paywall")
        tap("setup.local-data")
        XCTAssertTrue(app.navigationBars["Your data & reminders"].waitForExistence(timeout: 5))
        capture("release-unpaid-data-controls")
        tap("Backup & restore")
        XCTAssertTrue(app.navigationBars["Backup & restore"].waitForExistence(timeout: 5))
        app.navigationBars["Backup & restore"].buttons["Done"].tap()
        tap("Delete all local data")
        let confirm = app.sheets.buttons["Delete all local data"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5)); confirm.tap()
        assertSetupStep("welcome")
    }

    func testEditingPoundsDoesNotConvertTwice() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        openSettings()
        let showWeight = app.switches["settings.hideWeight"]
        reveal(showWeight, centerInScroll: true)
        if showWeight.value as? String == "1" { showWeight.tap() }
        tap("lb")
        navigationTab("Journey").tap()
        let search = app.textFields["journey.search"]
        reveal(search, centerInScroll: true); search.tap(); search.typeText("Weight\n")
        let record = app.buttons.matching(identifier: "journey.weightRecord").firstMatch
        reveal(record, centerInScroll: true); record.tap()
        let value = app.textFields["Weight value"]
        XCTAssertTrue(value.waitForExistence(timeout: 5))
        XCTAssertEqual(value.value as? String, "206.8", "93.8 kg should initialize once as pounds")
        capture("release-edit-weight-pounds")
        tap("Save weight record")
        reveal(record, centerInScroll: true); record.tap()
        XCTAssertEqual(app.textFields["Weight value"].value as? String, "206.8", "Saving an untouched converted value must preserve the original measurement")
    }

    func testWholeAppStyleReview() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        capture("style-today")
        for tab in ["Progress", "Settings"] {
            navigationTab(tab).tap()
            capture("style-\(tab.lowercased())")
        }
        tap("Privacy & your journal")
        capture("style-privacy")
        tap("Done")
        tap("Membership & purchases")
        capture("style-membership")
        tap("Terms")
        capture("style-terms")
    }

    func testDevLabSetupShortcuts() {
        launchSandbox()
        assertSetupStep("welcome")
        tap("dev.open")
        XCTAssertTrue(app.navigationBars["Dev Lab"].waitForExistence(timeout: 5))
        capture("dev-lab-menu")
        for (scenario, step) in [("fresh", "welcome"), ("resume", "compounds"), ("paywall", "paywall")] {
            tap("dev.scenario.\(scenario)")
            assertSetupStep(step)
            XCTAssertTrue(app.staticTexts["dev.sandbox.banner"].exists)
            capture("dev-setup-\(scenario)")
            tap("dev.sandbox.close")
        }
        tap("dev.close")
        assertSetupStep("welcome")
    }

    func testDevLabScenariosDoNotChangeOriginalOnboarding() throws {
        throw XCTSkip("Legacy Pip/Journey scenarios superseded by Daybook protocol Dev Lab")
    }

    func testDevLabOnboardingCatalogueLeavesOriginalJourneyUntouched() {
        launchSandbox()
        assertSetupStep("welcome")
        tap("dev.open")
        XCTAssertTrue(app.navigationBars["Dev Lab"].waitForExistence(timeout: 5))
        tap("dev.onboarding")
        XCTAssertTrue(app.navigationBars["Design review"].waitForExistence(timeout: 5))
        tap("dev.onboarding.paywall")
        assertSetupStep("paywall")
        XCTAssertTrue(app.buttons["setup.subscribe"].exists)
        capture("dev-onboarding-catalogue-paywall")

        tap("dev.onboarding.close")
        let catalogue = app.navigationBars["Design review"]
        XCTAssertTrue(catalogue.waitForExistence(timeout: 5))
        tap("dev.onboarding.catalogue.close")
        XCTAssertTrue(app.navigationBars["Dev Lab"].waitForExistence(timeout: 5))
        tap("dev.close")
        assertSetupStep("welcome")
    }

    func testDevLabFeatureShortcutAndSavedSessionSurviveRestart() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSandbox()
        tap("dev.open")
        tap("dev.feature.tab0")
        tap("Pretty good")
        XCTAssertTrue(app.buttons["Pretty good"].isSelected)
        tap("Comfortable")
        XCTAssertTrue(app.buttons["Comfortable"].isSelected)
        capture("dev-check-in-answered")
        reveal(app.buttons["Save this moment"], centerInScroll: true)
        tap("Save this moment")
        capture("dev-check-in-after-save")
        tap("Back to my day")
        navigationTab("Journey").tap()
        XCTAssertEqual(recordedDays(), 9, "The shortcut must save into its sample sandbox")
        tap("dev.sandbox.controls")
        tap("dev.reloadSaved")
        XCTAssertEqual(recordedDays(), 9, "Reloading from disk must preserve the new entry")
        tap("dev.sandbox.close")
        tap("dev.close")
        assertSetupStep("welcome")

        app.terminate()
        launchSandbox(reset: false)
        assertSetupStep("welcome")
        tap("dev.open")
        tap("dev.resumeLast")
        navigationTab("Journey").tap()
        XCTAssertEqual(recordedDays(), 9, "Resume must reopen saved edits rather than regenerate the fixture")
        capture("dev-resumed-sandbox")
        tap("dev.sandbox.close")
        tap("dev.close")
        assertSetupStep("welcome")
    }

    func testSetupConfirmationLayoutStaysAligned() {
        var baseline: (heading: CGRect, action: CGRect)?
        for (step, identifier) in [("commitment", "setup.goal-calendar"), ("trust", "setup.privacy")] {
            launchSandbox(arguments: ["--setup-step", step])
            assertSetupStep(step)
            let heading = element(identifier)
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            let action = app.buttons["setup.continue"]
            capture("setup-alignment-" + step)
            if let baseline {
                XCTAssertEqual(heading.frame.minY, baseline.heading.minY, accuracy: 1)
                XCTAssertEqual(heading.frame.midX, baseline.heading.midX, accuracy: 1)
                XCTAssertEqual(action.frame, baseline.action)
            } else {
                baseline = (heading.frame, action.frame)
            }
            app.terminate()
        }
    }

    func testEverySetupScreenHasReviewScreenshots() {
        let screens = setupOrder + ["plan", "account", "paywall"]
        for (index, step) in screens.enumerated() {
            if index > 0 { app.terminate() }
            launchSandbox(arguments: ["--setup-step", step])
            assertSetupStep(step)
            capture(String(format: "setup-%02d-%@", index + 1, step))
            if step == "plan" {
                tap("setup.preview.progress")
                capture("setup-plan-progress")
                tap("setup.preview.vault")
                capture("setup-plan-vault")
            }
            if step == "paywall" {
                app.swipeUp()
                capture("setup-paywall-details")
            }
        }
    }

    func testSetupHeadingGrowsBeyondFirstAccessibilitySize() {
        func headingHeight(at category: String) -> CGFloat {
            launchSandbox(arguments: ["--setup-step", "goals", "-UIPreferredContentSizeCategoryName", category])
            let heading = app.staticTexts["What are your peptides for?"].firstMatch
            XCTAssertTrue(heading.waitForExistence(timeout: 5))
            return heading.frame.height
        }
        let first = headingHeight(at: "UICTContentSizeCategoryAccessibilityM")
        app.terminate()
        let largest = headingHeight(at: "UICTContentSizeCategoryAccessibilityXXXL")
        XCTAssertGreaterThan(largest, first, "Setup headings must keep growing past the first accessibility size")
    }

    func testSetupSupportsDarkModeAndLargestAccessibilityText() {
        for (index, step) in ["goals", "compounds", "paywall"].enumerated() {
            if index > 0 { app.terminate() }
            launchSandbox(arguments: [
                "--setup-step", step,
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
                "--dark-review"
            ])
            assertSetupStep(step)
            capture("setup-\(step)-dark-xxxl-top")

            if step == "paywall" {
                for plan in ["annual", "monthly"] {
                    let control = app.buttons["setup.plan.\(plan)"]
                    reveal(control, centerInScroll: true)
                    control.tap()
                    XCTAssertTrue(control.isSelected, "The \(plan) plan must be selectable with large text")
                    capture("setup-paywall-dark-xxxl-\(plan)")
                }
            }

            let cta = app.buttons[step == "paywall" ? "setup.subscribe" : "setup.continue"]
            XCTAssertTrue(cta.exists && cta.isHittable, "The primary action stays pinned on screen at every text size")
            if step == "paywall" { XCTAssertFalse(cta.isEnabled, "Unconfigured purchases must stay disabled at every text size") }
            else { XCTAssertTrue(cta.isEnabled, "The primary action must remain usable with large text") }
            XCTAssertFalse(navigationTab("Today").exists, "Review fixtures must remain outside the app")
        }
    }

    func testBirthdayRequiresAnAdultAndExplicitConfirmation() {
        launchSandbox()
        tap("setup.quick")
        assertSetupStep("birthday")
        XCTAssertFalse(app.buttons["setup.continue"].isEnabled)
        chooseBirthday(age: 17)
        XCTAssertTrue(element("setup.birthday.ineligible").waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["setup.continue"].isEnabled)
        chooseBirthday(age: 30)
        capture("birthday-selected")
        tap("setup.continue")
        XCTAssertTrue(element("setup.age.question").waitForExistence(timeout: 5))
        XCTAssertTrue(element("setup.age.question").label.contains("30"))
        capture("birthday-confirm")
        tap("setup.age.edit")
        assertSetupStep("birthday")
        XCTAssertTrue(app.buttons["setup.continue"].isEnabled)
        chooseBirthday(age: 31)
        tap("setup.continue")
        XCTAssertTrue(element("setup.age.question").waitForExistence(timeout: 5))
        XCTAssertTrue(element("setup.age.question").label.contains("31"))
        tap("setup.age.close")
        app.terminate()
        launchSandbox(reset: false)
        assertSetupStep("birthday")
        XCTAssertFalse(app.buttons["setup.continue"].isEnabled, "Unconfirmed birthdays must not persist")
        confirmBirthday()
        assertSetupStep("compounds")
    }

    func testChosenTargetShowsCalendarAndOffersReflectionOnPlan() {
        launchSandbox(arguments: ["--setup-step", "target"])
        tap("setup.continue")
        assertSetupStep("commitment")
        XCTAssertTrue(element("setup.goal-calendar").label.contains("80"))
        XCTAssertEqual(app.buttons["setup.continue"].label, "Continue")
        tap("setup.continue")
        assertSetupStep("compounds")
        app.terminate()
        launchSandbox(arguments: ["--setup-step", "plan"])
        let option = app.switches["setup.plan.reflection"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        let control = option.descendants(matching: .switch).firstMatch
        XCTAssertTrue(control.waitForExistence(timeout: 5))
        XCTAssertEqual(control.value as? String, "1")
        control.tap()
        let off = NSPredicate(format: "value == %@", "0")
        expectation(for: off, evaluatedWith: control)
        waitForExpectations(timeout: 5)
        tap("setup.continue")
        assertSetupStep("account")
        tap("setup.back")
        assertSetupStep("plan")
        XCTAssertEqual(option.value as? String, "0")
    }

    func testSkippingTargetSkipsGoalCalendar() {
        launchSandbox(arguments: ["--setup-step", "target"])
        tap("setup.target.skip")
        assertSetupStep("compounds")
    }

    func testRetiredNotesStepsAdvanceToTrust() {
        launchSandbox(arguments: ["--setup-step", "letter"])
        assertSetupStep("trust")
        tap("setup.back")
        assertSetupStep("doseTime")
    }

    func testQuickSetupReviewsAWeeklyScheduleBeforeAccount() {
        launchSandbox()
        assertSetupStep("welcome")
        capture("setup-quick-welcome")
        tap("setup.quick")
        assertSetupStep("birthday")
        XCTAssertFalse(app.buttons["setup.continue"].isEnabled)
        capture("setup-quick-age")
        confirmBirthday()
        assertSetupStep("compounds")
        tap("setup.compound.BPC-157")
        capture("setup-quick-compounds")
        tap("setup.continue")
        assertSetupStep("shelf")
        XCTAssertEqual(app.buttons["setup.continue"].label, "Skip for now", "Adding a vial during setup is optional")
        tap("setup.continue")
        tap("setup.frequency.weekly")
        capture("setup-quick-frequency")
        tap("setup.continue")
        assertSetupStep("doseTime")
        XCTAssertFalse(app.buttons["setup.continue"].isEnabled)
        tap("setup.weekday.2")
        let mondaySelected = NSPredicate(format: "selected == true")
        expectation(for: mondaySelected, evaluatedWith: app.buttons["setup.weekday.2"])
        waitForExpectations(timeout: 3)
        XCTAssertTrue(app.buttons["setup.continue"].isEnabled)
        capture("setup-quick-days")
        tap("setup.continue")
        assertSetupStep("reminders")
        capture("setup-quick-reminders")
        tap("setup.reminders.skip")
        assertSetupStep("plan")
        XCTAssertTrue(element("setup.next.BPC-157").waitForExistence(timeout: 5))
        capture("setup-quick-plan")
        tap("setup.edit-schedule")
        tap("setup.frequency.later")
        tap("setup.continue")
        assertSetupStep("plan")
        XCTAssertFalse(element("setup.next.BPC-157").exists)
        XCTAssertTrue(app.staticTexts["No schedule yet"].exists)
        capture("setup-quick-no-schedule")
        app.terminate()
        launchSandbox(reset: false)
        assertSetupStep("plan")
        tap("setup.continue")
        assertSetupStep("account")
        capture("setup-quick-account")
        fillAccountAndContinue()
        assertSetupStep("paywall")
        capture("setup-quick-paywall")
    }

    func testSetupFieldsStayAboveTheKeyboard() {
        launchSandbox(arguments: ["--setup-step", "shelf"])
        assertSetupStep("shelf")
        let field = app.textFields["setup.shelf.lot.BPC-157"], done = app.buttons["keyboard.done"]
        reveal(field)
        field.tap()
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        let clear = expectation(for: NSPredicate { _, _ in field.frame.maxY < done.frame.minY && done.frame.minY < keyboard.frame.maxY }, evaluatedWith: nil)
        wait(for: [clear], timeout: 4)
        capture("setup-shelf-typing")

        // A sheet opened from setup has its own keyboard button, so the page's stays away.
        launchSandbox(arguments: ["--setup-step", "weight"])
        assertSetupStep("weight")
        tap("setup.weight.type")
        XCTAssertTrue(app.textFields["setup.weight.field"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        XCTAssertEqual(app.buttons.matching(identifier: "keyboard.done").count, 1)
    }

    func testQuickSetupCanDeferAddingAPeptide() {
        launchSandbox(arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "--dark-review"])
        tap("setup.quick")
        assertSetupStep("birthday")
        confirmBirthday()
        assertSetupStep("compounds")
        XCTAssertEqual(app.buttons["setup.continue"].label, "Add a peptide later")
        tap("setup.continue")
        assertSetupStep("plan")
        tap("setup.back")
        assertSetupStep("compounds")
        tap("setup.continue")
        assertSetupStep("plan")
        tap("setup.continue")
        assertSetupStep("account")
        fillAccountAndContinue()
        assertSetupStep("paywall")
    }

    func testFullSetupStopsAtPaywallAndCanOpenExplicitDesignPreview() {
        launchSandbox()
        advanceThroughSetup()
        XCTAssertTrue(app.buttons["setup.subscribe"].exists)
        XCTAssertTrue(app.buttons["setup.restore"].exists)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label CONTAINS[cd] %@", "trial")).count, 0,
                       "The paywall must not contain a trial CTA")
        XCTAssertTrue(app.buttons["setup.skip-paywall"].waitForExistence(timeout: 3), "The development build offers an explicit preview")
        capture("setup-completed-paywall")
        tap("setup.skip-paywall")
        XCTAssertTrue(element("journal.preview").waitForExistence(timeout: 10))
        skipTour()
        tap("today.log-extra")
        tap("dose.save")
        navigationTab("Progress").tap()
        tap("progress.segment.history")
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "progress.entry.")).firstMatch
        reveal(entry)
        XCTAssertTrue(entry.label.contains("BPC-157"))
        entry.tap()
        XCTAssertTrue(app.buttons["dose.delete"].exists)
        let note = element("dose.note")
        reveal(note)
        note.tap()
        let editor = app.textFields["dose.note"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 4))
        reveal(editor, centerInScroll: true)
        editor.tap()
        editor.typeText("Walkthrough record")
        tap("dose.save")
        XCTAssertTrue(entry.label.contains("Walkthrough record"))
        capture("progress-edited-history")
        app.terminate()
        launchSandbox(reset: false)
        navigationTab("Progress").tap()
        tap("progress.segment.history")
        reveal(entry)
        XCTAssertTrue(entry.label.contains("Walkthrough record"))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "progress.entry.")).count, 1)

    }

    func testSetupWithoutWeightGoalSkipsWeightScreens() {
        launchSandbox()
        for step in ["welcome", "birthday", "experience"] { assertSetupStep(step); answerAndContinue(step) }
        assertSetupStep("goals")
        // Goals start empty. Pick a non-weight goal and leave weight loss unselected.
        XCTAssertFalse(app.buttons["setup.goal.weightLoss"].isSelected, "No goal is preselected")
        selectIfPresent("setup.goal.skin")
        tap("setup.continue")
        for step in ["focus", "obstacles", "showcase", "horizon"] { assertSetupStep(step); answerAndContinue(step) }
        assertSetupStep("compounds")
        tap("setup.back")
        assertSetupStep("horizon")
    }

    func testLocalStoreKitCheckoutAndRelaunch() throws {
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Along", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer { session.clearTransactions() }

        launchSandbox(arguments: ["--setup-step", "paywall", "--local-storekit-test"])
        assertSetupStep("paywall")
        let subscribe = app.buttons["setup.subscribe"]
        let loaded = expectation(for: NSPredicate(format: "enabled == true"), evaluatedWith: subscribe)
        wait(for: [loaded], timeout: 25)
        tap("setup.subscribe")
        XCTAssertTrue(navigationTab("Today").waitForExistence(timeout: 30))
        XCTAssertFalse(element("journal.preview").exists)
        XCTAssertEqual(session.allTransactions().first?.productIdentifier, "dev.along.membership.annual")
        skipTour()
        openSettings()
        capture("local-storekit-membership")
        app.terminate()
        launchSandbox(reset: false, arguments: ["--local-storekit-test"])
        XCTAssertTrue(navigationTab("Today").waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["setup.subscribe"].exists)
    }

    /// Uses only the loopback Firebase emulators and Xcode's local StoreKit session.
    @MainActor func testAccountCheckoutBackupAndDeletion() async throws {
        let fixtureKey = "A" + String(repeating: "0", count: 38)
        let authURL = URL(string: "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=\(fixtureKey)")!
        let documentRoot = "http://127.0.0.1:8080/v1/projects/demo-along-uitest/databases/(default)/documents/users/"
        guard (try? await URLSession.shared.data(from: URL(string: "http://127.0.0.1:9099/")!)) != nil else {
            throw XCTSkip("Start the Along account emulators to exercise cloud backup and deletion.")
        }
        let file = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Along", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        defer { session.clearTransactions() }
        let email = "walkthrough-\(UUID().uuidString.lowercased())@example.invalid"
        let password = "along-local-fixture"
        launchSandbox(arguments: ["--setup-step", "account", "--local-storekit-test", "--local-account-test"])
        let emailField = app.textFields["setup.account.email"]
        guard emailField.waitForExistence(timeout: 8) else { return XCTFail("The account form must appear after launch") }
        reveal(emailField)
        emailField.tap()
        emailField.typeText(email)
        let passwordField = app.secureTextFields["setup.account.password"]
        reveal(passwordField)
        passwordField.tap()
        passwordField.typeText(password + "\n")
        let action = app.buttons["setup.subscribe"]
        guard action.waitForExistence(timeout: 8) else { return XCTFail("The account form must lead to checkout") }
        // Passwords can offer to save the login when the secure field disappears, before or after checkout.
        let prompt = app.sheets["Save Password?"]
        if prompt.waitForExistence(timeout: 8) { prompt.buttons["Not Now"].tap() }
        for _ in 0..<30 {
            if prompt.exists { prompt.buttons["Not Now"].tap() }
            if action.isEnabled && action.isHittable { break }
            try await Task.sleep(for: .seconds(1))
        }
        guard action.isEnabled && action.isHittable else { return XCTFail("Checkout must be ready to open") }
        action.tap()
        let today = navigationTab("Today"), tour = app.buttons["tutorial.skip"]
        for _ in 0..<40 {
            if prompt.exists { prompt.buttons["Not Now"].tap() }
            if tour.exists && tour.isHittable { break }
            try await Task.sleep(for: .seconds(1))
        }
        skipTour()
        guard today.exists && today.isHittable else { return XCTFail("Checkout must open Today") }
        if prompt.waitForExistence(timeout: 2) { prompt.buttons["Not Now"].tap() }
        let extra = app.buttons["today.log-extra"]
        guard extra.isHittable else { return XCTFail("The logged-in journal must offer an extra dose") }
        extra.tap()
        XCTAssertFalse(app.buttons["dose.save"].isEnabled)
        tap("dose.peptide.BPC-157")
        tap("dose.save")

        var signIn = URLRequest(url: authURL)
        signIn.httpMethod = "POST"
        signIn.setValue("application/json", forHTTPHeaderField: "Content-Type")
        signIn.httpBody = try JSONSerialization.data(withJSONObject: ["email": email, "password": password, "returnSecureToken": true] as [String: Any])
        let (identityData, identityResponse) = try await URLSession.shared.data(for: signIn)
        XCTAssertEqual((identityResponse as? HTTPURLResponse)?.statusCode, 200)
        let identity = try XCTUnwrap(JSONSerialization.jsonObject(with: identityData) as? [String: Any])
        let uid = try XCTUnwrap(identity["localId"] as? String)
        var document = URLRequest(url: URL(string: documentRoot + uid + "/app/state")!)
        document.setValue("Bearer " + (try XCTUnwrap(identity["idToken"] as? String)), forHTTPHeaderField: "Authorization")
        var savedLogs = 0
        for _ in 0..<30 {
            let (data, _) = try await URLSession.shared.data(for: document)
            let response = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let fields = response?["fields"] as? [String: [String: Any]]
            if let base64 = fields?["journalBase64"]?["stringValue"] as? String, let bytes = Data(base64Encoded: base64),
               let journal = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
                savedLogs = (journal["doseLogs"] as? [[String: Any]])?.count ?? 0
            }
            if savedLogs == 1 { break }
            try await Task.sleep(for: .seconds(1))
        }
        XCTAssertEqual(savedLogs, 1, "The authenticated backup contains the dose recorded in Today")

        // A new iPhone: nothing saved, signed out, then the same account.
        app.terminate()
        journalSession = UUID()
        launchSandbox(arguments: ["--local-storekit-test", "--local-account-test"])
        tap("setup.sign-in")
        tap("setup.sign-in.email")
        let returningEmail = app.textFields["setup.sign-in.email.field"]
        reveal(returningEmail)
        returningEmail.tap()
        returningEmail.typeText(email + "\n")
        let returningPassword = app.secureTextFields["setup.sign-in.password.field"]
        reveal(returningPassword)
        returningPassword.tap()
        returningPassword.typeText(password + "\n")
        for _ in 0..<30 {
            if prompt.exists { prompt.buttons["Not Now"].tap() }
            if today.exists && today.isHittable { break }
            try await Task.sleep(for: .seconds(1))
        }
        guard today.exists && today.isHittable else { return XCTFail("Signing in on a new iPhone must open the backed-up journal") }
        if prompt.waitForExistence(timeout: 2) { prompt.buttons["Not Now"].tap() }
        openSettings()
        let summary = element("profile.summary")
        XCTAssertTrue(summary.waitForExistence(timeout: 5) && summary.label.contains("1 dose logged"), "The dose must come back with the backup")
        tap("settings.account")
        let delete = app.buttons["Delete account"]
        reveal(delete)
        delete.tap()
        let confirmation = app.secureTextFields["account.delete.password"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        confirmation.typeText(password)
        tap("account.delete.confirm")
        XCTAssertTrue(element("setup.screen.welcome").waitForExistence(timeout: 25))
        let (_, deletedIdentity) = try await URLSession.shared.data(for: signIn)
        XCTAssertEqual((deletedIdentity as? HTTPURLResponse)?.statusCode, 400)
        // The emulator's owner token lets the test inspect the document after the UID is gone.
        document.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        let (_, removedBackup) = try await URLSession.shared.data(for: document)
        XCTAssertEqual((removedBackup as? HTTPURLResponse)?.statusCode, 404)
    }

    @MainActor func testReturningAccountCanRecoverPasswordAndSignIn() async throws {
        let host = "http://127.0.0.1:9099"
        guard (try? await URLSession.shared.data(from: URL(string: host)!)) != nil else {
            throw XCTSkip("Start the local Auth emulator to exercise password recovery.")
        }
        let email = "recover-\(UUID().uuidString.lowercased())@example.invalid"
        let key = "A" + String(repeating: "0", count: 38)
        func accountRequest(_ action: String, _ data: [String: String]) async throws {
            var request = URLRequest(url: URL(string: host + "/identitytoolkit.googleapis.com/v1/accounts:" + action + "?key=" + key)!)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: data)
            let (_, response) = try await URLSession.shared.data(for: request)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        }
        try await accountRequest("signUp", ["email": email, "password": "original-local-password"])
        launchSandbox(arguments: ["--local-account-test"])
        tap("setup.sign-in")
        tap("setup.sign-in.email")
        let address = app.textFields["setup.sign-in.email.field"]
        reveal(address)
        address.tap()
        address.typeText(email + "\n")
        tap("setup.sign-in.reset-password")
        let notice = app.staticTexts["setup.sign-in.notice"]
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertTrue(notice.label.contains("reset link"), notice.label)

        let codes = URL(string: host + "/emulator/v1/projects/demo-along-uitest/oobCodes")!
        let (data, _) = try await URLSession.shared.data(from: codes)
        let inbox = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let messages = try XCTUnwrap(inbox["oobCodes"] as? [[String: Any]])
        let reset = try XCTUnwrap(messages.first { $0["email"] as? String == email && $0["requestType"] as? String == "PASSWORD_RESET" })
        let password = "new-local-password"
        try await accountRequest("resetPassword", ["oobCode": try XCTUnwrap(reset["oobCode"] as? String), "newPassword": password])
        let field = app.secureTextFields["setup.sign-in.password.field"]
        reveal(field)
        field.tap()
        field.typeText(password + "\n")
        XCTAssertTrue(app.buttons["Sign out"].waitForExistence(timeout: 15))
        XCTAssertFalse(navigationTab("Today").exists)
    }

    func testUnconnectedPurchaseAndRestoreNeverUnlockApp() {
        launchSandbox(arguments: ["--setup-step", "paywall"])
        assertSetupStep("paywall")

        for plan in ["setup.plan.monthly", "setup.plan.annual"] {
            tap(plan)
            XCTAssertTrue(app.buttons[plan].isSelected)
            XCTAssertFalse(app.buttons["setup.subscribe"].isEnabled, "No configured products means no checkout")
            XCTAssertFalse(navigationTab("Today").exists)
        }

        tap("setup.restore")
        XCTAssertTrue(app.staticTexts["setup.billing-notice"].waitForExistence(timeout: 5))
        XCTAssertFalse(navigationTab("Today").exists)
        assertSetupStep("paywall")

        app.terminate()
        launchSandbox(reset: false)
        assertSetupStep("paywall")
        // Back from the paywall passes through the account gate before the plan.
        tap("setup.back")
        assertSetupStep("account")
        tap("setup.back")
        assertSetupStep("plan")
        tap("setup.back")
        assertSetupStep("reminders")
        tap("setup.reminders.skip")
        assertSetupStep("plan")
        tap("setup.continue")
        assertSetupStep("account")
        fillAccountAndContinue()
        assertSetupStep("paywall")
    }

    private func assertSignInPlaceholder(_ identifier: String) {
        let placeholder = app.buttons[identifier]
        XCTAssertTrue(placeholder.waitForExistence(timeout: 5))
        XCTAssertFalse(placeholder.isEnabled)
        XCTAssertFalse(app.buttons["setup.sign-in.close"].exists)
        XCTAssertFalse(app.secureTextFields["setup.sign-in.password.field"].exists)
    }

    func testSignInPlaceholderOnAccountStepAndProfile() {
        launchSandbox(arguments: ["--setup-step", "account"])
        assertSetupStep("account")
        assertSignInPlaceholder("setup.sign-in")
        tap("setup.restore-backup")
        XCTAssertTrue(app.navigationBars["Backup & restore"].waitForExistence(timeout: 5))
        app.navigationBars["Backup & restore"].buttons["Done"].tap()
        assertSetupStep("account")
        app.terminate()
        launchSandbox(arguments: ["--setup-complete"])
        openSettings()
        assertSignInPlaceholder("settings.sign-in")
        tap("settings.backup")
        XCTAssertTrue(app.navigationBars["Backup & restore"].waitForExistence(timeout: 5))
    }

    func testWelcomeSignInPlaceholderAndSeparateRestore() {
        launchSandbox()
        assertSetupStep("welcome")
        assertSignInPlaceholder("setup.sign-in")
        XCTAssertFalse(app.buttons["setup.sign-in.apple"].exists)
        XCTAssertFalse(navigationTab("Today").exists)
        capture("setup-sign-in")
        tap("setup.restore-backup")
        XCTAssertTrue(app.navigationBars["Backup & restore"].waitForExistence(timeout: 5))
        app.navigationBars["Backup & restore"].buttons["Done"].tap()
        assertSetupStep("welcome")
    }

    func testPeptideSearchAddsLibraryAndCustomPeptides() {
        launchSandbox(arguments: ["--setup-step", "compounds"])
        assertSetupStep("compounds")
        let search = app.textFields["setup.compounds.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("tesa")
        tap("setup.compound.Tesamorelin")
        XCTAssertTrue(app.buttons["setup.compound.Tesamorelin"].waitForExistence(timeout: 5) && app.buttons["setup.compound.Tesamorelin"].isSelected,
                      "A searched peptide joins the selection")
        search.tap()
        search.typeText("My blend")
        tap("peptide.request")
        XCTAssertEqual(element("peptide.request.status").label, "Request saved on this device.")
        XCTAssertFalse(app.buttons["peptide.request"].isEnabled)
        tap("setup.compounds.add")
        let custom = app.buttons["setup.compound.My blend"]
        XCTAssertTrue(custom.waitForExistence(timeout: 5) && custom.isSelected, "A custom peptide can be added from search")
        capture("setup-compounds-custom")
        tap("setup.continue")
        assertSetupStep("shelf")
        tap("setup.continue")
        assertSetupStep("frequency")
    }

    func testIncompleteSetupResumesAtSavedStep() {
        launchSandbox()
        advanceThroughSetup(until: "showcase")
        app.terminate()
        launchSandbox(reset: false)
        assertSetupStep("showcase")
        tap("setup.back")
        assertSetupStep("obstacles")
        XCTAssertTrue(app.buttons["setup.obstacle.forgetting"].isSelected)
        tap("setup.back")
        assertSetupStep("focus")
        XCTAssertTrue(app.buttons["setup.focus.family"].isSelected, "Answers survive a relaunch")
    }

    func testSampleJourneyCheckInAndPersistence() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        navigationTab("Journey").tap()
        let previousCount = recordedDays()
        navigationTab("Today").tap()
        tap("How’s today feeling?")
        tap("Pretty good")
        tap("Comfortable")
        tap("Made time for food")
        tap("Save this moment")
        XCTAssertTrue(app.buttons["Back to my day"].waitForExistence(timeout: 5))
        capture("journal-moment-saved")
        tap("Back to my day")
        navigationTab("Journey").tap()
        XCTAssertTrue(app.staticTexts["Your last seven days"].waitForExistence(timeout: 5))
        XCTAssertEqual(recordedDays(), previousCount + 1)
        capture("journal-after-check-in")
        navigationTab("Pip").tap()
        XCTAssertTrue(app.staticTexts["A little friend\nfor the everyday."].waitForExistence(timeout: 5))
        capture("journal-companion")

        app.terminate()
        launchSandbox(reset: false)
        XCTAssertTrue(app.buttons["View today’s check-in"].waitForExistence(timeout: 8), "Saved check-in must survive relaunch")
        tap("View today’s check-in")
        tap("Update this moment")
        tap("Back to my day")
        navigationTab("Journey").tap()
        XCTAssertEqual(recordedDays(), previousCount + 1, "Editing must not add a duplicate recorded day")
    }

    func testBlankJournalAndMilestone() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        openSettings()
        tap("Start a blank journal")
        tap("Replace journal")
        navigationTab("Journey").tap()
        XCTAssertTrue(app.staticTexts["Your story starts here"].waitForExistence(timeout: 5))
        tap("Add to your journey")
        tap("Personal milestone")
        let title = app.textFields["milestone.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("A walk with Sam")
        XCTAssertEqual(title.value as? String, "A walk with Sam")
        if app.buttons["milestone.keyboardDone"].exists { tap("milestone.keyboardDone") }
        tap("Keep this moment")
        reveal(app.staticTexts["A walk with Sam"])
        XCTAssertTrue(app.staticTexts["A walk with Sam"].exists)
        capture("journal-first-milestone")
    }

    func testWeightAndDataReset() {
        launchSampleJourney()
        openSettings()
        let showWeightToggle = app.switches["settings.hideWeight"]
        XCTAssertTrue(showWeightToggle.waitForExistence(timeout: 5))
        reveal(showWeightToggle)
        // Affirmative “Weight in Progress” — ensure it is on before logging.
        if (showWeightToggle.value as? String) != "1" {
            showWeightToggle.tap()
        }
        closeSettings()

        navigationTab("Progress").tap()
        tap("progress.segment.weight")
        tap("progress.weight.log")
        let weight = app.textFields["progress.weight.value"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        weight.tap()
        weight.typeText("90.5")
        capture("journal-weight-form")
        tap("progress.weight.save")
        XCTAssertTrue(element("progress.weight.chart").waitForExistence(timeout: 8), "Saving weight should return to the Weight tab")
        capture("journal-weight-records")

        openSettings()
        let deleteRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Delete")).firstMatch
        reveal(deleteRow)
        deleteRow.tap()
        let confirmation = app.sheets.buttons["Delete everything"].exists
            ? app.sheets.buttons["Delete everything"]
            : app.buttons["Delete everything"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.tap()
        assertSetupStep("welcome")
        app.terminate()
        launchSandbox(reset: false)
        assertSetupStep("welcome")
    }

    func testWeeklyReflection() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        navigationTab("Journey").tap()
        tap("Read your weekly reflection")
        XCTAssertTrue(app.navigationBars["Your weekly reflection"].waitForExistence(timeout: 5))
        let period = app.staticTexts["reflection.period"]
        let originalPeriod = period.label
        tap("reflection.earlier")
        XCTAssertNotEqual(period.label, originalPeriod)
        tap("reflection.later")
        XCTAssertEqual(period.label, originalPeriod)
        reveal(app.staticTexts["2 moments you kept"])
        capture("journal-weekly-reflection")
        tap("Done")
        XCTAssertTrue(app.navigationBars["Your journey"].waitForExistence(timeout: 5))
    }

    func testPreferencesSaveAndCancel() throws {
        throw XCTSkip("Retired with the Pip journal UI")

        launchSampleJourney()
        openSettings()
        tap("Your preferences")
        let wording = app.textFields["preferences.routine.movement"].exists ? app.textFields["preferences.routine.movement"] : app.textViews["preferences.routine.movement"]
        reveal(wording, centerInScroll: true); wording.tap(); wording.typeText("A gentle walk")
        tap("preferences.keyboardDone")
        tap("preferences.encouragement.straightforward")
        tap("preferences.save")
        navigationTab("Today").tap()
        let routine = app.buttons["today.routine.movement"]
        reveal(routine)
        XCTAssertTrue(routine.label.contains("A gentle walk"))
        app.terminate(); launchSandbox(reset: false)
        openSettings(); tap("Your preferences")
        XCTAssertTrue(app.buttons["preferences.encouragement.straightforward"].isSelected)
        tap("preferences.encouragement.celebratory")
        tap("preferences.cancel")
        tap("Your preferences")
        XCTAssertTrue(app.buttons["preferences.encouragement.straightforward"].isSelected, "Cancel must preserve the saved preference")
        capture("release-preferences")
    }

    // MARK: Protocol tracker

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    func testHealthDashboardShowsComposition() throws {
        throw XCTSkip("Health tab removed from the shipping tab bar")
    }

    func testTodayAddPeptideOpensProtocolSheet() {
        launchSandbox(arguments: ["--setup-complete"])
        openPeptideList()
        XCTAssertTrue(element("protocol.peptide.BPC-157").waitForExistence(timeout: 4)
                      || app.buttons["protocol.empty-add"].waitForExistence(timeout: 2))
        navigationTab("Today").tap()
        // Today offers its add-peptide action only while the protocol is empty.
        if app.buttons["today.add-peptide"].waitForExistence(timeout: 3) {
            tap("today.add-peptide")
            XCTAssertTrue(app.navigationBars["Protocol"].waitForExistence(timeout: 4)
                          || element("peptide.search").waitForExistence(timeout: 4)
                          || app.buttons["protocol.empty-add"].waitForExistence(timeout: 2)
                          || app.buttons["protocol.add"].waitForExistence(timeout: 2))
            capture("today-add-peptide-sheet")
        }
    }

    func testAskAlongRepliesAndClearsWhenClosed() {
        // Ask & help lives in Settings; Today no longer has an inline Ask button.
        launchSampleJourney()
        openSettings()
        tap("settings.help")
        tap("ask.suggest.lastLogged")
        XCTAssertTrue(app.staticTexts["ask.reply"].firstMatch.waitForExistence(timeout: 20))
        let question = app.textFields["ask.question"].exists ? app.textFields["ask.question"] : app.textViews["ask.question"]
        question.tap()
        question.typeText("How much should I inject?")
        tap("ask.send")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "pharmacist or prescriber")).firstMatch.waitForExistence(timeout: 10))
        tap("ask.close")
        tap("settings.help")
        XCTAssertTrue(app.buttons["ask.suggest.lastLogged"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["ask.reply"].exists)
    }

    func testNextDoseOpensItsPlannedDay() {
        launchSandbox(arguments: ["--setup-complete"])
        tap("today.dose.BPC-157.toggle")
        tap("today.dose.Tirzepatide.toggle")
        tap("today.next")
        let summary = element("today.summary")
        XCTAssertTrue(summary.label.contains("Tomorrow") && summary.label.contains("planned"), summary.label)
        XCTAssertFalse(app.buttons["today.dose.BPC-157.toggle"].exists)
        XCTAssertFalse(app.buttons["today.log-extra"].exists)
        capture("next-planned-day")
    }

    func testOneTapDoseShowsActualTimeAndAppearsInCalendarWithoutANote() {
        launchSandbox(arguments: ["--setup-complete"])
        let before = Date.now
        tap("today.dose.BPC-157.toggle")
        let after = Date.now
        let row = element("today.dose.BPC-157")
        XCTAssertTrue([before, after].contains { row.label.contains("Taken at \($0.formatted(date: .omitted, time: .shortened))") }, row.label)
        navigationTab("Progress").tap()
        tap("progress.segment.history")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        tap("progress.day.\(formatter.string(from: after))")
        let entry = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "progress.day-entry.", "BPC-157")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertTrue(entry.label.contains("Taken"))
        entry.tap()
        XCTAssertTrue(app.buttons["dose.save"].waitForExistence(timeout: 5))
        let note = element("dose.note")
        reveal(note)
        note.tap()
        let editor = app.textFields["dose.note"].firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 4))
        reveal(editor, centerInScroll: true)
        editor.tap()
        editor.typeText("Calendar correction")
        tap("dose.save")
        XCTAssertTrue(entry.label.contains("Calendar correction"))
        capture("calendar-corrected-dose")
    }

    func testPlanPreviewsStayInSetup() {
        launchSandbox(arguments: ["--setup-step", "plan"])
        assertSetupStep("plan")
        for tab in ["progress", "vault", "today"] {
            let identifier = "setup.preview.\(tab)"
            tap(identifier)
            XCTAssertTrue(app.buttons[identifier].isSelected)
            assertSetupStep("plan")
        }
    }

    func testWeightInvitationAndHiding() {
        launchSandbox(arguments: ["--setup-complete", "--quick-no-weight"])
        navigationTab("Progress").tap()
        XCTAssertTrue(app.buttons["progress.segment.weight"].waitForExistence(timeout: 5))
        tap("recap.weight.add")
        tap("progress.weight.close")
        tap("recap.weight.dismiss")
        XCTAssertTrue(app.buttons["recap.weight.add"].waitForNonExistence(timeout: 3))
        launchSandbox(reset: false)
        navigationTab("Progress").tap()
        XCTAssertFalse(app.buttons["recap.weight.add"].exists)
        tap("progress.segment.weight")
        tap("progress.weight.log")
        let field = app.textFields["progress.weight.value"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText("76")
        tap("progress.weight.save")
        tap("progress.segment.recap")
        XCTAssertTrue(app.buttons["recap.weight"].waitForExistence(timeout: 4))
        for hide in [true, false] {
            openSettings()
            let setting = app.switches["settings.hideWeight"].firstMatch
            reveal(setting, centerInScroll: true)
            setting.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            closeSettings()
            navigationTab("Progress").tap()
            XCTAssertTrue(app.buttons["progress.segment.recap"].waitForExistence(timeout: 4))
            XCTAssertEqual(app.buttons["progress.segment.weight"].exists, !hide)
            XCTAssertEqual(app.buttons["recap.weight"].exists, !hide)
        }
    }

    func testVaultActivityOpensItem() {
        launchSandbox(arguments: ["--sample-journey"])
        navigationTab("Vault").tap()
        tap("vault.activity")
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vault.event.' AND label CONTAINS 'A2219'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6))
        XCTAssertFalse(row.label.contains("#"))
        XCTAssertFalse(row.label.contains("Sample"))
        row.tap()
        XCTAssertTrue(element("vault.item.id").waitForExistence(timeout: 5))
        XCTAssertTrue(app.navigationBars["Vial details"].exists)
        app.navigationBars["Vial details"].buttons.firstMatch.tap()
        let water = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vault.event.' AND label CONTAINS 'BAC water'")).firstMatch
        reveal(water)
        water.tap()
        XCTAssertTrue(app.navigationBars["Bottle details"].waitForExistence(timeout: 5))
    }

    func testStockAlertWithEmptyShelf() {
        launchSandbox(arguments: ["--setup-complete", "--empty-shelf"])
        navigationTab("Vault").tap()
        tap("vault.activity")
        tap("vault.alerts")
        tap("vault.alert.BPC-157")
        tap("vault.alert.save")
        XCTAssertTrue(app.navigationBars["Vial alerts"].waitForExistence(timeout: 4))
        app.navigationBars["Vial alerts"].buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["BPC-157 · 0 on hand · Alert at 1 or fewer"].waitForExistence(timeout: 5))
        capture("vault-alert-empty-shelf")
    }

    func testCalendarBreakNeedsDatesAndPeptide() {
        launchSandbox(arguments: ["--setup-complete"])
        navigationTab("Protocol").tap()
        tap("protocol.calendar")
        tap("protocol.break.add")
        let save = app.buttons["protocol.break.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(save.isEnabled)
        let day = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'protocol.day.'")).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: 5))
        day.tap()
        day.tap()
        XCTAssertFalse(save.isEnabled)
        tap("protocol.break.peptide")
        app.buttons["BPC-157"].firstMatch.tap()
        tap("protocol.break.save")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'protocol.break.edit.'")).firstMatch.waitForExistence(timeout: 5))
        capture("calendar-saved-break")
    }

    func testCheckInAppearsInRecapAndHistory() {
        launchSandbox(arguments: ["--setup-complete"])
        tap("feeling.today")
        let none = app.switches["feeling.none"].firstMatch
        XCTAssertTrue(none.waitForExistence(timeout: 4))
        reveal(none, centerInScroll: true)
        none.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.5)).tap()
        tap("feeling.save")
        navigationTab("Progress").tap()
        let card = app.buttons["recap.feelings"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        XCTAssertTrue(card.label.contains("No symptoms"), card.label)
        tap("recap.feelings")
        XCTAssertTrue(app.navigationBars["How you felt"].waitForExistence(timeout: 5))
        capture("feelings-history")
    }

    func testMaintenancePlanKeepsWeightHistory() {
        launchSandbox(arguments: ["--setup-complete"])
        navigationTab("Progress").tap()
        tap("recap.weight")
        tap("progress.weight.plan")
        tap("plan.kind.range")
        for (id, text) in [("plan.low", "78"), ("plan.high", "82")] {
            let field = app.textFields[id]
            XCTAssertTrue(field.waitForExistence(timeout: 4))
            field.tap()
            field.typeText(text)
        }
        tap("plan.start")
        let save = app.buttons["Save plan"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 3))
        save.tap()
        XCTAssertTrue(element("plan.range").waitForExistence(timeout: 5))
        XCTAssertTrue(element("progress.weight.entries").exists)
        capture("weight-maintenance")
    }

    func testReviewReportBeforeSharing() {
        launchSandbox(arguments: ["--setup-complete"])
        tap("today.dose.BPC-157.toggle")
        navigationTab("Progress").tap()
        tap("progress.share-summary")
        tap("summary.reports")
        tap("transfer.share")
        XCTAssertTrue(app.navigationBars["Review records"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["report.pdf.ready"].waitForExistence(timeout: 5))
        capture("report-review")
    }

    func testMedalsUnlockAndShowDetails() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        tap("today.dose.BPC-157.toggle")
        let earned = element("journal.toast")
        XCTAssertTrue(earned.waitForExistence(timeout: 3))
        XCTAssertTrue(earned.label.contains("First page"), earned.label)
        XCTAssertFalse(app.buttons["today.medals"].exists)
        navigationTab("Progress").tap()
        XCTAssertTrue(element("recap.weight").waitForExistence(timeout: 5))
        tap("recap.weight")
        XCTAssertTrue(element("progress.weight.goal").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["progress.segment.weight"].isSelected)
        tap("progress.marks")
        tap("medals.days1")
        XCTAssertTrue(element("medals.earned").waitForExistence(timeout: 4))
        tap("medals.pin")
        XCTAssertTrue(app.buttons["medals.days3"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.buttons["medals.days3"].value as? String, "1 of 3 journal days")
        tap("medals.days3")
        XCTAssertFalse(element("medals.earned").exists)
        tap("medals.detail.done")
        navigationTab("Today").tap()
        let pin = app.buttons["today.medals"]
        XCTAssertTrue(pin.waitForExistence(timeout: 4))
        XCTAssertTrue(pin.label.contains("First page"))
        tap("today.medals")
        tap("medals.pin")
        XCTAssertTrue(pin.waitForNonExistence(timeout: 4))
    }

    func testTodayLogsDosesAndDoseSheetSavesDetails() {
        launchSandbox(arguments: ["--setup-complete"])
        let summary = element("today.summary")
        XCTAssertTrue(summary.waitForExistence(timeout: 8))
        XCTAssertTrue(summary.label.contains("0") && summary.label.contains("2"), summary.label)
        let title = element("today.title"), banner = element("journal.preview")
        XCTAssertTrue(title.exists && banner.exists)
        XCTAssertGreaterThanOrEqual(title.frame.minY, banner.frame.maxY, "The preview banner must leave the app title visible")
        capture("today-fresh")

        tap("today.dose.BPC-157.toggle")
        XCTAssertTrue(element("today.dose.BPC-157").value as? String == "Taken")
        tap("today.dose.BPC-157.toggle")
        XCTAssertTrue(element("today.dose.BPC-157").value as? String == "Not logged", "A second tap undoes the log")

        element("today.dose.Tirzepatide").tap()
        let amount = app.textFields["dose.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 4))
        XCTAssertEqual(amount.value as? String, "Amount", "Setup never prefills a dose amount")
        amount.tap(); amount.typeText("2.5")
        app.buttons["Done"].firstMatch.tap()
        tap("dose.site.choose")
        tap("site.area.abdomen")
        let spot = app.buttons["site.spot.abdomen.left.lower.1"]
        XCTAssertTrue(spot.waitForExistence(timeout: 6), "Zooming into the abdomen shows its spots")
        spot.tap()
        XCTAssertTrue(app.staticTexts["site.card.title"].label.contains("Lower left"))
        capture("site-picker")
        tap("site.use")
        tap("dose.note")
        let note = app.textFields["dose.note"]
        XCTAssertTrue(note.waitForExistence(timeout: 4))
        reveal(note, centerInScroll: true)
        note.tap()
        note.typeText("First one. Felt fine.")
        capture("dose-sheet")
        tap("dose.save")
        XCTAssertTrue(element("today.dose.Tirzepatide").waitForExistence(timeout: 4))
        XCTAssertTrue(element("today.dose.Tirzepatide").label.contains("2.5"), element("today.dose.Tirzepatide").label)
        XCTAssertTrue(element("today.dose.Tirzepatide").label.contains("L abdomen"))
        XCTAssertEqual(element("today.dose.Tirzepatide").value as? String, "Taken")

        element("today.dose.Tirzepatide").tap()
        XCTAssertTrue(app.staticTexts["Last: L abdomen"].waitForExistence(timeout: 4) == false, "The record being edited is not its own last site")
        app.buttons["dose.close"].tap()

        tap("today.log-extra")
        XCTAssertTrue(app.buttons["dose.peptide.BPC-157"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["dose.save"].isEnabled, "An extra dose needs a named peptide when several are tracked")
        app.buttons["dose.peptide.BPC-157"].tap()
        XCTAssertTrue(app.buttons["dose.save"].isEnabled, "Choosing a peptide stays on the dose sheet and enables saving")
        XCTAssertFalse(app.buttons["site.skip"].exists, "Choosing a peptide must not auto-open the 3D site picker")
        tap("dose.site.choose")
        XCTAssertTrue(app.buttons["site.skip"].waitForExistence(timeout: 4), "Tapping Choose on the body opens the 3D site picker")
        capture("site-picker-whole-body")
        tap("site.skip")
        capture("dose-extra")
        tap("dose.save")
        XCTAssertTrue(element("today.dose.BPC-157").waitForExistence(timeout: 4))

        app.terminate()
        launchSandbox(reset: false)
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        XCTAssertTrue(element("today.summary").label.contains("1"), "Logs persist across launches")
    }

    func testSyringePrototypeConvertsSampleAndRespondsToDrag() {
        launchSandbox()
        tap("dev.open")
        tap("dev.feature.syringe")
        let amount = app.textFields["syringe.amount"]
        XCTAssertTrue(amount.waitForExistence(timeout: 5))
        amount.tap()
        amount.typeText("0.5")
        XCTAssertEqual(element("syringe.readout").label, "10 units")
        tap("Done typing")
        let scale = element("syringe.plunger")
        let centre = scale.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        scale.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5)).press(forDuration: 0.1, thenDragTo: centre)
        XCTAssertEqual(element("syringe.readout").label, "25 units")
        XCTAssertEqual(amount.value as? String, "1.25")
    }

    func testProtocolAddsAndEditsPeptide() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        openPeptideList()
        capture("protocol-list")
        XCTAssertTrue(element("protocol.add").waitForExistence(timeout: 4))

        tap("protocol.add")
        XCTAssertTrue(element("peptide.search").waitForExistence(timeout: 4))
        tap("peptide.pick.GHK-Cu")
        let amount = app.textFields["peptide.amount"]
        amount.tap(); amount.typeText("1")
        app.buttons["Done"].firstMatch.tap()
        tap("peptide.schedule.weekdays")
        tap("peptide.weekday.2")
        capture("peptide-editor")
        tap("peptide.save")
        XCTAssertTrue(element("protocol.peptide.GHK-Cu").waitForExistence(timeout: 4))

        editPeptide("GHK-Cu")
        let pause = app.switches["peptide.pause"].firstMatch
        reveal(pause, centerInScroll: true)
        pause.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        tap("peptide.save")
        leavePeptidePage()
        XCTAssertTrue(element("protocol.peptide.GHK-Cu").label.contains("Paused"), element("protocol.peptide.GHK-Cu").label)
    }

    /// Protocol is a tab of its own.
    private func openPeptideList() {
        navigationTab("Protocol").tap()
        XCTAssertTrue(element("protocol.peptide.BPC-157").waitForExistence(timeout: 4))
    }

    /// A protocol row opens the peptide's own page; editing starts there.
    private func editPeptide(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let row = element("protocol.peptide.\(name)")
        XCTAssertTrue(row.waitForExistence(timeout: 4), file: file, line: line)
        row.tap()
        XCTAssertTrue(app.buttons["peptide.detail.edit"].waitForExistence(timeout: 4), "\(name) has a page of its own", file: file, line: line)
        tap("peptide.detail.edit", file: file, line: line)
        XCTAssertTrue(app.buttons["peptide.save"].waitForExistence(timeout: 4), file: file, line: line)
    }

    private func leavePeptidePage() {
        XCTAssertTrue(app.buttons["peptide.detail.edit"].waitForExistence(timeout: 4))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["protocol.add"].waitForExistence(timeout: 4))
    }

    func testPeptideColourPersistsAfterEditing() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        openPeptideList()

        editPeptide("BPC-157")
        let green = app.buttons["peptide.color.green"], teal = app.buttons["peptide.color.teal"]
        reveal(green, centerInScroll: true)
        XCTAssertTrue(green.isSelected && !teal.isSelected, "An untouched peptide shows its category colour")
        XCTAssertEqual(teal.label, "Teal")
        reveal(teal, centerInScroll: true)
        teal.tap()
        XCTAssertTrue(teal.isSelected && !green.isSelected)
        tap("peptide.save")
        XCTAssertTrue(app.buttons["peptide.detail.edit"].waitForExistence(timeout: 4), "Saving returns to the peptide's page")
        tap("peptide.detail.edit")
        reveal(teal, centerInScroll: true)
        XCTAssertTrue(teal.isSelected && !green.isSelected, "The chosen colour is kept when editing again")
        tap("peptide.close")

        app.terminate()
        launchSandbox(reset: false)
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        openPeptideList()
        editPeptide("BPC-157")
        reveal(teal, centerInScroll: true)
        XCTAssertTrue(teal.isSelected, "The chosen colour persists across launches")
    }

    /// Review captures for the colour feature. Tirzepatide is left untouched,
    /// so it shows exactly the colour it had before colours were editable.
    func testPeptideColoursReview() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        openPeptideList()

        editPeptide("BPC-157")
        tap("peptide.color.teal")
        tap("peptide.save")
        leavePeptidePage()

        tap("protocol.add")
        tap("peptide.pick.GHK-Cu")
        XCTAssertTrue(app.buttons["peptide.color.pink"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["peptide.color.pink"].isSelected, "A new peptide follows its category until a swatch is tapped")
        tap("peptide.color.red")
        tap("peptide.schedule.daily")
        capture("colour-editor")
        tap("peptide.save")
        XCTAssertTrue(element("protocol.peptide.GHK-Cu").waitForExistence(timeout: 4))
        capture("colour-protocol-list")

        navigationTab("Today").tap()
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 4))
        capture("colour-today")
        for name in ["BPC-157", "Tirzepatide", "GHK-Cu"] { tap("today.dose.\(name).toggle") }

        tap("today.log-extra")
        XCTAssertTrue(app.buttons["dose.peptide.GHK-Cu"].waitForExistence(timeout: 4))
        capture("colour-dose-sheet")
        app.buttons["dose.close"].tap()

        navigationTab("Progress").tap()
        tap("progress.segment.history")
        // The filter chips carry each colour beside its name, so they are the key.
        for name in ["BPC-157", "Tirzepatide", "GHK-Cu"] {
            XCTAssertTrue(app.buttons["progress.history.filter.\(name)"].exists, "\(name) is named beside its colour")
        }
        let todayCell = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH %@", "Tirzepatide, BPC-157, GHK-Cu taken")).firstMatch
        XCTAssertTrue(todayCell.exists, "The day reads the peptides taken, in protocol order")
        capture("colour-progress-calendar")
    }

    // MARK: Vault

    private func vaultControl(prefix: String, suffix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", prefix, suffix)).firstMatch
    }

    private func replaceText(_ field: XCUIElement, with text: String) {
        reveal(field)
        // Tapping the middle of a centered decimal can put the caret before its digits.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count + 2) + text)
    }

    /// Adds vials of the first protocol peptide and mixes one with 2 ml of bac water.
    private func addAndMixVials(count: Int) {
        navigationTab("Vault").tap()
        tap("vault.add")
        XCTAssertTrue(app.buttons["vault.add.save"].waitForExistence(timeout: 4))
        tap("vault.add.peptide.BPC-157")
        replaceText(app.textFields["vault.add.amount"], with: "10")
        // The page moves as the keyboard leaves, so let it go before tapping by position.
        app.buttons["keyboard.done"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 4))
        for _ in 1..<count { tap("vault.add.count-Increment") }
        XCTAssertTrue(element("vault.add.summary").label.contains("\(count) new"), element("vault.add.summary").label)
        capture("vault-add-vials")
        tap("vault.add.save")
        XCTAssertTrue(app.buttons["vault.mix"].waitForExistence(timeout: 4), "Unmixed vials show a Mix one button")
        tap("vault.mix")
        replaceText(app.textFields["vault.mix.water"], with: "2")
        capture("vault-mix")
        tap("vault.mix.save")
        app.buttons["vault.mix.confirm"].firstMatch.tap()
        XCTAssertTrue(vaultControl(prefix: "vault.vial.", suffix: ".update").waitForExistence(timeout: 4), "A mixed vial shows its card")
    }

    private func mixedCardLabel() -> String {
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'vault.vial.' AND NOT (identifier CONTAINS '.update') AND NOT (identifier CONTAINS '.finish')")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 4))
        return card.label
    }

    func testVialLinkFromDoseToHistory() {
        launchSandbox(arguments: ["--sample-journey"])
        XCTAssertTrue(navigationTab("Today").waitForExistence(timeout: 8))
        tap("today.log-extra")
        tap("dose.peptide.BPC-157")
        let picker = element("dose.vial")
        reveal(picker)
        picker.tap()
        let lot = app.buttons.matching(NSPredicate(format: "label CONTAINS 'A2219'")).firstMatch
        XCTAssertTrue(lot.waitForExistence(timeout: 4))
        lot.tap()
        tap("dose.save")
        navigationTab("Progress").tap()
        tap("progress.segment.history")
        let search = app.textFields["progress.ask.field"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.tap()
        search.typeText("A2219")
        let linked = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.entry.' AND label CONTAINS 'A2219'")).firstMatch
        XCTAssertTrue(linked.waitForExistence(timeout: 4))
        capture("linked-vial")
    }

    func testCalendarRecordsOriginalSlot() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        navigationTab("Progress").tap()
        tap("progress.segment.history")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        tap("progress.day.\(formatter.string(from: .now))")
        let slots = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.unlogged.'"))
        XCTAssertTrue(slots.firstMatch.waitForExistence(timeout: 4))
        XCTAssertEqual(slots.count, 2)
        slots.firstMatch.tap()
        XCTAssertTrue(app.buttons["dose.status.taken"].waitForExistence(timeout: 4))
        tap("dose.save")
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'progress.day-entry.'")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 4))
        XCTAssertFalse(entry.label.contains("Extra"))
        XCTAssertEqual(slots.count, 1)
    }

    func testVaultLotSearchAndSummaryPrivacy() {
        launchSandbox(arguments: ["--sample-journey"])
        XCTAssertTrue(navigationTab("Vault").waitForExistence(timeout: 8))
        navigationTab("Vault").tap()
        tap("vault.search")
        let search = app.textFields["vault.search.field"]
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.tap()
        search.typeText("a2219")
        XCTAssertTrue(mixedCardLabel().contains("Lot A2219"))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vault.vial.' AND identifier ENDSWITH '.update'")).count, 1)
        tap("vault.search")
        navigationTab("Progress").tap()
        tap("progress.share-summary")
        tap("summary.days.30")
        let notes = app.switches["progress.weekly-summary.include-notes"].firstMatch
        XCTAssertTrue(notes.waitForExistence(timeout: 4))
        XCTAssertEqual(notes.value as? String, "0")
        XCTAssertEqual(app.switches["summary.timeline"].firstMatch.value as? String, "0")
        capture("private-summary")
        tap("progress.weekly-summary.done")
    }

    func testVaultAddsMixesUpdatesAndFinishesAVial() {
        launchSandbox(arguments: ["--setup-complete", "--empty-shelf"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        navigationTab("Vault").tap()
        XCTAssertTrue(element("vault.empty").waitForExistence(timeout: 4), "An empty Vault explains itself")
        capture("vault-empty")
        addAndMixVials(count: 3)
        XCTAssertTrue(mixedCardLabel().contains("2 millilitres left of 2"), mixedCardLabel())
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "BPC-157, 2 unmixed vials")).firstMatch.exists, "The other two vials stay unmixed")
        capture("vault-peptides")

        vaultControl(prefix: "vault.vial.", suffix: ".update").tap()
        let field = app.textFields["vault.amount.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        XCTAssertEqual(field.value as? String, "2", "The sheet starts at the last entry")
        tap("vault.amount.minus")
        XCTAssertEqual(field.value as? String, "1.9", "Minus steps by 0.1 ml")
        replaceText(field, with: "3")
        XCTAssertFalse(app.buttons["vault.amount.save"].isEnabled, "Amounts above the mixed total can't be saved")
        replaceText(field, with: "1,2")
        capture("vault-update-amount")
        tap("vault.amount.save")
        XCTAssertTrue(mixedCardLabel().contains("1.2 millilitres left of 2"), "The exact entry is shown: \(mixedCardLabel())")

        app.terminate()
        launchSandbox(reset: false)
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        navigationTab("Vault").tap()
        XCTAssertTrue(mixedCardLabel().contains("1.2 millilitres left of 2"), "Vault amounts persist across launches")

        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'vault.vial.' AND NOT (identifier CONTAINS '.update')")).firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Vial details"].waitForExistence(timeout: 4), "A vial opens its own page")
        let finish = vaultControl(prefix: "vault.vial.", suffix: ".finish")
        reveal(finish); finish.tap()
        app.buttons["vault.finish.confirm"].firstMatch.tap()
        XCTAssertTrue(app.buttons["vault.used.vials"].waitForExistence(timeout: 4), "A finished vial moves to Used up")
        XCTAssertFalse(vaultControl(prefix: "vault.vial.", suffix: ".update").exists)
        tap("vault.used.vials")
        let restore = vaultControl(prefix: "vault.used.", suffix: ".restore")
        XCTAssertTrue(restore.waitForExistence(timeout: 4))
        capture("vault-used-up")
        restore.tap()
        app.navigationBars["Used up"].buttons.firstMatch.tap()
        XCTAssertTrue(mixedCardLabel().contains("1.2 millilitres left of 2"), "Restoring brings back the last entry")
    }

    func testVaultAddsAndOpensBacWater() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        navigationTab("Vault").tap()
        tap("vault.add")
        tap("vault.add.kind.bac")
        replaceText(app.textFields["vault.add.size"], with: "30")
        tap("vault.add.count-Increment")
        capture("vault-add-bac")
        tap("vault.add.save")
        let open = vaultControl(prefix: "vault.bottle.", suffix: ".open")
        XCTAssertTrue(open.waitForExistence(timeout: 4), "Unopened bottles can be opened")
        open.tap()
        tap("vault.open.save")
        app.buttons["vault.open.confirm"].firstMatch.tap()
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'vault.bottle.' AND label BEGINSWITH 'BAC water'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 4))
        XCTAssertTrue(card.label.contains("30 millilitres left of 30"), card.label)
        XCTAssertTrue(vaultControl(prefix: "vault.bottle.", suffix: ".open").exists, "The second bottle stays unopened")
        capture("vault-bac-water")
    }

    func testLoggingADoseLeavesVaultAmountsUnchanged() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        addAndMixVials(count: 1)
        XCTAssertTrue(mixedCardLabel().contains("2 millilitres left of 2"))
        navigationTab("Today").tap()
        tap("today.dose.BPC-157.toggle")
        XCTAssertEqual(element("today.dose.BPC-157").value as? String, "Taken")
        navigationTab("Vault").tap()
        XCTAssertTrue(mixedCardLabel().contains("2 millilitres left of 2"), "Logging a dose never deducts from a vial: \(mixedCardLabel())")
    }

    // MARK: Progress segments

    func testProgressSwitchesBetweenAllFourSegments() {
        launchSandbox()
        tap("dev.open")
        tap("dev.feature.tab2")
        let history = app.buttons["progress.segment.history"]
        XCTAssertTrue(history.waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["progress.segment.recap"].isSelected, "Progress opens on Recap")
        history.tap()
        XCTAssertTrue(element("progress.calendar").exists && element("progress.marks").exists)
        capture("progress-history")

        tap("progress.segment.weight")
        XCTAssertTrue(app.buttons["progress.weight.log"].waitForExistence(timeout: 4), "Weight offers logging")
        tap("progress.weight.log")
        let value = app.textFields["progress.weight.value"]
        XCTAssertTrue(value.waitForExistence(timeout: 4)); value.tap(); value.typeText("82.4")
        tap("progress.weight.save")
        XCTAssertTrue(element("progress.weight.entries").waitForExistence(timeout: 4), "A logged weight appears in recent entries")
        XCTAssertTrue(element("progress.weight.chart").exists, "Weight shows the trend")
        capture("progress-weight")

        tap("progress.segment.sites")
        XCTAssertTrue(element("site.body").waitForExistence(timeout: 6), "Sites shows the SceneKit body")
        XCTAssertFalse(element("body.map").exists, "Sites never uses the 2D body map")
        XCTAssertFalse(app.buttons["site.skip"].exists || app.buttons["site.use"].exists, "Review mode has no Skip or Save")
        XCTAssertFalse(app.staticTexts["Try the body map"].exists)
        XCTAssertTrue(element("site.pin.1").waitForExistence(timeout: 4), "Recent sites are pinned, newest first")
        tap("progress.sites.frequency")
        let badge = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'site.badge.'")).firstMatch
        XCTAssertTrue(badge.waitForExistence(timeout: 4), "Areas with logs show a count badge")
        capture("progress-sites")
        tap("site.area.abdomen")
        XCTAssertTrue(app.buttons["site.spot.abdomen.left.lower.1"].waitForExistence(timeout: 6), "Tapping an area zooms to its spots")
        XCTAssertFalse(app.buttons["site.use"].exists)
        capture("progress-sites-zoomed")

        tap("progress.segment.notes")
        XCTAssertTrue(app.buttons["progress.notes.new"].waitForExistence(timeout: 4))
        tap("progress.notes.new")
        let text = app.textViews["note.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 4))
        text.tap(); text.typeText("Mixed a new vial today.")
        tap("note.save")
        let note = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'progress.note.' AND label CONTAINS 'Mixed a new vial today.'")).firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 4), "A standalone note appears in Notes")
        capture("progress-notes")
        note.tap()
        tap("note.delete")
        let confirm = app.buttons["note.delete.confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 4), "Deleting asks first"); confirm.tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 4))

        tap("progress.segment.history")
        XCTAssertTrue(element("progress.calendar").waitForExistence(timeout: 4))
    }

    /// Protocol's add button offers the whole library, minus peptides already tracked.
    func testProtocolAddsAnotherPeptideFromTheFullLibrary() {
        launchSandbox(arguments: ["--setup-complete"])
        XCTAssertTrue(element("today.summary").waitForExistence(timeout: 8))
        openPeptideList()
        tap("protocol.add")
        XCTAssertTrue(element("peptide.search").waitForExistence(timeout: 4), "Protocol opens the add screen")
        XCTAssertFalse(app.buttons["peptide.pick.BPC-157"].exists, "Peptides already tracked aren't offered again")
        let semaglutide = app.buttons["peptide.pick.Semaglutide"]
        let ipamorelin = app.buttons["peptide.pick.Ipamorelin"]
        XCTAssertTrue(semaglutide.exists, "The library is offered without searching")
        reveal(ipamorelin)
        XCTAssertTrue(ipamorelin.exists, "The whole library is offered, not only the popular ones")
        capture("protocol-add-peptide-library")
        reveal(semaglutide); semaglutide.tap()
        tap("peptide.save")
        XCTAssertTrue(element("protocol.peptide.Semaglutide").waitForExistence(timeout: 4))
        tap("protocol.add")
        XCTAssertTrue(element("peptide.search").waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["peptide.pick.Semaglutide"].exists, "The added peptide is now in the protocol")
        let second = app.buttons["peptide.pick.Ipamorelin"]
        reveal(second); second.tap()
        capture("protocol-add-peptide-chosen")
        tap("peptide.save")
        XCTAssertTrue(element("protocol.peptide.Ipamorelin").waitForExistence(timeout: 4))
        capture("protocol-after-adding-peptides")
        for name in ["BPC-157", "Tirzepatide", "Semaglutide", "Ipamorelin"] {
            XCTAssertTrue(element("protocol.peptide.\(name)").waitForExistence(timeout: 4), "\(name) is in the protocol")
        }
        capture("protocol-peptide-list-four")
    }

    // MARK: Vault and Progress review screenshots

    /// Walks every new screen with the labelled sample scenario and captures
    /// it as "review-<mode>-<mockup number>-<screen>".
    private func captureVaultReview(_ mode: String, arguments: [String] = []) {
        launchSandbox(arguments: arguments)
        tap("dev.open")
        tap("dev.feature.tab0")
        XCTAssertTrue(element("today.title").waitForExistence(timeout: 8))
        capture("review-\(mode)-02-home")

        navigationTab("Vault").tap()
        XCTAssertTrue(app.buttons["vault.segment.peptides"].waitForExistence(timeout: 4))
        capture("review-\(mode)-03-vault-peptides")
        let update = vaultControl(prefix: "vault.vial.", suffix: ".update")
        reveal(update); update.tap()
        XCTAssertTrue(app.textFields["vault.amount.field"].waitForExistence(timeout: 4))
        capture("review-\(mode)-04-vault-update-amount")
        app.buttons["vault.sheet.cancel"].tap()
        tap("vault.segment.bac")
        XCTAssertTrue(vaultControl(prefix: "vault.bottle.", suffix: ".update").waitForExistence(timeout: 4))
        capture("review-\(mode)-05-vault-bac-water")
        tap("vault.segment.peptides")
        tap("vault.add")
        XCTAssertTrue(app.buttons["vault.add.save"].waitForExistence(timeout: 4))
        capture("review-\(mode)-06-vault-add")
        app.buttons["vault.sheet.cancel"].tap()
        tap("vault.mix")
        XCTAssertTrue(app.buttons["vault.mix.save"].waitForExistence(timeout: 4))
        capture("review-\(mode)-06b-vault-mix")
        app.buttons["vault.sheet.cancel"].tap()
        reveal(app.buttons["vault.used.vials"]); app.buttons["vault.used.vials"].tap()
        XCTAssertTrue(app.navigationBars["Used up"].buttons.firstMatch.waitForExistence(timeout: 4))
        capture("review-\(mode)-06c-vault-used-up")
        app.navigationBars["Used up"].buttons.firstMatch.tap()

        navigationTab("Progress").tap()
        tap("progress.segment.weight")
        XCTAssertTrue(element("progress.weight.chart").waitForExistence(timeout: 4))
        capture("review-\(mode)-07-progress-weight")
        tap("progress.segment.history")
        XCTAssertTrue(element("progress.calendar").waitForExistence(timeout: 4))
        capture("review-\(mode)-08-progress-history")
        tap("progress.segment.sites")
        XCTAssertTrue(element("site.body").waitForExistence(timeout: 6))
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1.5))
        capture("review-\(mode)-09-progress-sites")
        tap("progress.segment.notes")
        XCTAssertTrue(app.buttons["progress.notes.new"].waitForExistence(timeout: 4))
        capture("review-\(mode)-10-progress-notes")

        openSettings()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 1))
        capture("review-\(mode)-11-settings")
    }

    func testVaultReviewScreensLight() { captureVaultReview("light") }
    func testVaultReviewScreensDark() { captureVaultReview("dark", arguments: ["--dark-review"]) }
    func testVaultReviewScreensLargestText() {
        captureVaultReview("xxxl", arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    }

    func testSettingsWeightUnitStaysWithinScreenBoundsAndProgressHistoryOpensSheet() {
        launchSampleJourney()

        openSettings()
        let unitRow = element("settings.weightUnit")
        XCTAssertTrue(unitRow.waitForExistence(timeout: 5))
        reveal(unitRow)
        let screenWidth = app.frame.maxX
        let lbButton = app.buttons["lb"]
        let kgButton = app.buttons["kg"]
        XCTAssertTrue(lbButton.waitForExistence(timeout: 3))
        XCTAssertTrue(kgButton.waitForExistence(timeout: 3))
        XCTAssertLessThanOrEqual(lbButton.frame.maxX, screenWidth - 12, "lb/kg toggle must stay inside the Settings card")
        XCTAssertGreaterThanOrEqual(kgButton.frame.minX, app.frame.minX + 12, "lb/kg toggle must not bleed left")
        lbButton.tap()
        XCTAssertTrue(lbButton.isSelected)
        kgButton.tap()
        XCTAssertTrue(kgButton.isSelected)
        closeSettings()

        navigationTab("Progress").tap()
        tap("progress.segment.history")
        XCTAssertTrue(element("progress.calendar").waitForExistence(timeout: 5))
        let seeAll = app.buttons["progress.history.see-all"]
        reveal(seeAll)
        XCTAssertTrue(seeAll.exists, "Compact Recent doses should expose a See all disclosure")
        seeAll.tap()
        XCTAssertTrue(app.navigationBars["Dose history"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(element("progress.marks").waitForExistence(timeout: 5))
    }
}
