import XCTest

final class GhosttyVerticalTabsUITests: GhosttyCustomConfigCase {
    override func setUp() async throws {
        try await super.setUp()

        try updateConfig(
            """
            macos-titlebar-style = tabs
            title = "FXtty Vertical Tabs"
            """
        )
    }

    @MainActor
    func testZeroBasedTabsAndSelection() throws {
        let app = try ghosttyApplication()
        app.launch()

        let sidebar = app.otherElements["VerticalTabSidebar"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 2))

        let terminal = app.groups["Terminal pane"]
        terminal.typeKey("t", modifierFlags: .command)
        terminal.typeKey("t", modifierFlags: .command)

        for index in 0...2 {
            XCTAssertTrue(app.buttons["VerticalTab-\(index)"].waitForExistence(timeout: 1))
        }

        app.buttons["VerticalTab-0"].click()
        XCTAssertEqual(app.buttons["VerticalTab-0"].value as? String, "Selected")
    }

    @MainActor
    func testCollapseAndExpand() throws {
        let app = try ghosttyApplication(defaultsSuite: "FXTTY_VERTICAL_TABS_COLLAPSE")
        app.launchEnvironment["GHOSTTY_CLEAR_USER_DEFAULTS"] = "YES"
        app.launch()

        let sidebar = app.otherElements["VerticalTabSidebar"]
        let toggle = app.buttons["VerticalTabsToggle"]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 2))
        XCTAssertTrue(toggle.exists)

        let expandedWidth = sidebar.frame.width
        toggle.click()
        XCTAssertLessThan(sidebar.frame.width, expandedWidth)
        XCTAssertEqual(sidebar.frame.width, 44, accuracy: 1)

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "GHOSTTY_CLEAR_USER_DEFAULTS")
        app.launch()

        let restoredSidebar = app.otherElements["VerticalTabSidebar"]
        XCTAssertTrue(restoredSidebar.waitForExistence(timeout: 2))
        XCTAssertEqual(restoredSidebar.frame.width, 44, accuracy: 1)

        app.buttons["VerticalTabsToggle"].click()
        XCTAssertEqual(restoredSidebar.frame.width, 220, accuracy: 1)
    }

    @MainActor
    func testNewRenameAndClose() throws {
        let app = try ghosttyApplication()
        app.launch()

        let newTab = app.buttons["VerticalTabsNewTab"]
        XCTAssertTrue(newTab.waitForExistence(timeout: 2))
        newTab.click()
        XCTAssertTrue(app.buttons["VerticalTab-1"].waitForExistence(timeout: 1))

        app.buttons["VerticalTab-1"].doubleClick()
        let titleField = app.sheets.textFields.firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 1))
        titleField.click()
        titleField.typeKey("a", modifierFlags: .command)
        titleField.typeText("Renamed Tab")
        app.sheets.buttons["OK"].click()
        XCTAssertTrue(app.staticTexts["Renamed Tab"].waitForExistence(timeout: 1))

        app.buttons["VerticalTabClose-1"].click()
        XCTAssertFalse(app.buttons["VerticalTab-1"].waitForExistence(timeout: 1))
    }

    @MainActor
    func testDragReordersTabs() throws {
        let app = try ghosttyApplication()
        app.launch()

        let terminal = app.groups["Terminal pane"]
        terminal.typeKey("t", modifierFlags: .command)
        terminal.typeKey("t", modifierFlags: .command)

        let first = app.buttons["VerticalTab-0"]
        let last = app.buttons["VerticalTab-2"]
        XCTAssertTrue(last.waitForExistence(timeout: 1))
        first.click()
        first.press(forDuration: 0.2, thenDragTo: last)

        XCTAssertEqual(app.buttons["VerticalTab-2"].value as? String, "Selected")
    }
}
