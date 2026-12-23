import XCTest

/// Settings: saving, field errors, a conflict, a lost answer, leaving, the theme and the timezone list.
/// The rules are tested in AdaptivKit.
final class SettingsUITests: UITestCase {
    private static let stamp = "2026-12-22T16:22:44.446206+00:00"

    private var nameField: XCUIElement { app.textFields[AccessibilityID.settingsName] }
    private var maxHrField: XCUIElement { app.textFields[AccessibilityID.settingsMaxHr] }
    private var cssField: XCUIElement { app.textFields[AccessibilityID.settingsCss] }
    private var saveButton: XCUIElement { app.buttons[AccessibilityID.settingsSave] }
    private var status: XCUIElement { app.staticTexts[AccessibilityID.settingsStatus] }
    private var theme: XCUIElement { app.segmentedControls.firstMatch }

    private func openSettings() {
        signInToHome()
        // The card's request is the first for the settings; the screen then shows its saved answer.
        openTab("More")
        require(element(containing: "America/New_York"), "the profile card")
        openFromMore("settings")
        require(nameField, "the form")
    }

    private func replaceText(of field: XCUIElement, with text: String) {
        revealFully(field)
        // At the right end, so that the deletes remove what is there.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
        focus(field)
        let old = field.value as? String ?? ""
        let isEmpty = old == field.placeholderValue
        let deletes = String(repeating: XCUIKeyboardKey.delete.rawValue, count: isEmpty ? 0 : old.count)
        field.typeText(deletes + text)
        app.buttons["Done"].firstMatch.tap()
    }

    private func save() {
        revealFully(saveButton)
        saveButton.tap()
    }

    private func choose(_ option: String, in identifier: String) {
        let picker = app.buttons[identifier]
        revealFully(picker)
        picker.tap()
        let item = app.buttons[option]
        require(item, "\(option) in the menu")
        item.tap()
    }

    private func body(_ write: UITestWrite) throws -> [String: Any] {
        try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(write.body.utf8)) as? [String: Any])
    }

    /// The recorded settings with profile values changed.
    private func settings(_ changes: [String: Any]) throws -> String {
        try changedAnswer("settings") { view in
            var profile = view["profile"] as? [String: Any] ?? [:]
            profile.merge(changes) { _, new in new }
            view["profile"] = profile
        }
    }

    func testValuesAndSave() throws {
        let saved = try settings([
            "display_name": "Sam", "weight_unit": "lb", "timezone": "Pacific/Auckland",
            "updated_at": "2027-01-01T00:00:00.000001+00:00",
        ])
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/settings", times: 1),
                UITestRoute("GET /v1/views/settings", body: saved),
            ])
        openSettings()
        XCTAssertEqual(nameField.value as? String, "Alex")
        require(element(containing: "Timezone, America/New_York"), "the stored timezone")
        require(theme, "theme")
        snap("270-settings-top")

        let timezone = app.buttons[AccessibilityID.settingsTimezone]
        revealFully(timezone)
        timezone.tap()
        require(app.buttons[AccessibilityID.timezoneRow("America/New_York")], "the chosen name in the list")
        snap("271-settings-timezones")
        let search = app.searchFields.firstMatch
        require(search, "search")
        search.tap()
        search.typeText("auckl")
        let auckland = app.buttons[AccessibilityID.timezoneRow("Pacific/Auckland")]
        require(auckland, "the search result")
        auckland.tap()
        require(element(containing: "Timezone, Pacific/Auckland"), "the picked timezone")

        replaceText(of: nameField, with: "Sam")
        choose("Pounds (lb)", in: AccessibilityID.settingsWeightUnit)
        save()
        require(status, "what happened")
        XCTAssertEqual(status.label, "Settings saved.")

        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), ["/v1/settings/update"])
        let sent = try body(writes[0])
        XCTAssertEqual(sent["display_name"] as? String, "Sam")
        XCTAssertEqual(sent["timezone"] as? String, "Pacific/Auckland")
        XCTAssertEqual(sent["weight_unit"] as? String, "lb")
        XCTAssertEqual(sent["week_start"] as? Int, 1)
        XCTAssertTrue(sent["max_hr_bpm"] is NSNull, "blank is sent as null")
        XCTAssertEqual(sent["expected_updated_at"] as? String, Self.stamp)

        app.navigationBars["Settings"].buttons.firstMatch.tap()
        require(app.navigationBars["More"], "nothing to ask about")
        require(element(containing: "lb · km"), "the profile card shows the new units")
    }

    func testErrorsConflictLostAnswerAndLeaving() throws {
        let message = #"{"error":"conflict","message":"changed"}"#
        try launch(
            .normal,
            routes: [
                UITestRoute("POST /v1/settings/update", status: 409, body: message, times: 1),
                UITestRoute("POST /v1/settings/update", status: 500, times: 1),
            ])
        openSettings()
        replaceText(of: maxHrField, with: "50")
        replaceText(of: cssField, with: "9:00")
        save()
        require(element(containing: "Max heart rate must be 100-230"), "max heart rate")
        require(element(containing: "CSS must be between 0:40 and 5:00 per 100 m."), "CSS")
        require(element(containing: "Please fix the highlighted fields."), "why nothing was saved")
        revealFully(cssField)
        snap("272-settings-errors")
        XCTAssertEqual(try recordedWrites().count, 0)

        replaceText(of: maxHrField, with: "190")
        replaceText(of: cssField, with: "1:45")
        save()
        let reload = app.buttons[AccessibilityID.settingsReload]
        require(reload, "the offer to reload")
        require(element(containing: "changed on another device"), "why")
        XCTAssertEqual(maxHrField.value as? String, "190", "nothing typed is lost")
        revealFully(reload)
        snap("273-settings-conflict")
        reload.tap()
        let discard = app.alerts.buttons["Discard"]
        require(discard, "the question")
        discard.tap()
        requireGone(reload, "the conflict")
        XCTAssertNotEqual(maxHrField.value as? String, "190", "the stored settings again")

        replaceText(of: maxHrField, with: "185")
        save()
        require(element(containing: "Your settings were not saved."), "a lost answer that did not save")
        XCTAssertEqual(maxHrField.value as? String, "185")
        let writes = try recordedWrites()
        XCTAssertEqual(writes.map(\.path), Array(repeating: "/v1/settings/update", count: 2), "never resent")
        XCTAssertEqual(try body(writes[1])["max_hr_bpm"] as? Int, 185)
        XCTAssertTrue(try body(writes[1])["css_s_per_100m"] is NSNull)

        let back = app.buttons[AccessibilityID.builderBack]
        require(back, "back")
        back.tap()
        let keep = app.alerts.buttons["Keep editing"]
        require(keep, "the question")
        keep.tap()
        XCTAssertEqual(maxHrField.value as? String, "185")
        back.tap()
        require(discard, "the question again")
        discard.tap()
        require(app.navigationBars["More"], "left")
    }

    func testLostAnswerThatWasSaved() throws {
        try skipInDarkMode()
        let saved = try settings(["ftp_w": 250, "updated_at": "2027-01-01T00:00:00.000001+00:00"])
        try launch(
            .normal,
            routes: [
                UITestRoute("GET /v1/views/settings", times: 1),
                UITestRoute("GET /v1/views/settings", body: saved),
                UITestRoute("POST /v1/settings/update", status: 500),
            ])
        openSettings()
        replaceText(of: app.textFields[AccessibilityID.settingsFtp], with: "250")
        save()
        require(status, "what happened")
        XCTAssertEqual(status.label, "Settings saved.")
        XCTAssertEqual(try recordedWrites().count, 1)
    }

    func testThemeIsAppliedAndKept() throws {
        try skipInDarkMode()
        try launch(.normal)
        openSettings()
        XCTAssertTrue(theme.buttons["System"].isSelected)
        XCTAssertEqual(isDark(XCUIScreen.main.screenshot()), false)
        theme.buttons["Dark"].tap()
        requireDark()

        try launch(.normal, reset: false)
        require(app.tabBars.buttons["Home"], "tab bar after relaunch")
        requireHome()
        requireDark()
        openFromMore("settings")
        require(theme, "theme")
        XCTAssertTrue(theme.buttons["Dark"].isSelected)
    }

    func testLargeText() throws {
        try fullRunOnly()
        try launch(.normal, largeText: true)
        openSettings()
        snap("274-settings-large-text")
        revealFully(saveButton)
        snap("275-settings-large-text-bottom")
    }

    /// The window changes a moment after the tap or the launch.
    private func requireDark() {
        for _ in 0..<15 {
            if isDark(XCUIScreen.main.screenshot()) == true { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("The screen is not dark")
    }
}
