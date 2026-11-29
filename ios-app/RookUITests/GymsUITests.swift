import XCTest

/// Gym management in Profile, against demo mode (`-RookDemoMode`: signed in, local data, no network).
final class GymsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-RookDemoMode"]
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    func testViewEditAndAddGyms() {
        XCTAssertTrue(element("dashboard.profile").waitForExistence(timeout: 20))
        element("dashboard.profile").tap()

        // The demo account's gym is listed as the default.
        let existing = element("gyms.row.demo-gym")
        XCTAssertTrue(existing.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(existing.label.contains("Iron Works Gym"))
        XCTAssertTrue(existing.label.contains("Default"))
        attach("profile-gyms")

        // Edit: the form is prefilled, and the only gym can't be deleted.
        existing.tap()
        let name = element("gymEditor.name")
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        XCTAssertEqual(name.value as? String, "Iron Works Gym")
        XCTAssertFalse(element("gymEditor.delete").isEnabled)
        attach("gym-edit")
        app.buttons["Cancel"].tap()

        // Add: a name and the Home preset.
        element("gyms.add").tap()
        let newName = element("gymEditor.name")
        XCTAssertTrue(newName.waitForExistence(timeout: 5))
        // Save does nothing without a name: the sheet stays open.
        element("gymEditor.save").tap()
        XCTAssertTrue(newName.waitForExistence(timeout: 2), "save needs a name")
        newName.typeText("Garage Gym")
        app.buttons["Home"].tap()
        attach("gym-add")
        element("gymEditor.save").tap()

        let added = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Garage Gym'")).firstMatch
        XCTAssertTrue(added.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(added.label.contains("Dumbbells, Free Weights +1"), added.label)
        attach("profile-two-gyms")

        // With two gyms, the new one can be made the default and deleted.
        added.tap()
        XCTAssertTrue(element("gymEditor.delete").waitForExistence(timeout: 5))
        XCTAssertTrue(element("gymEditor.delete").isEnabled)
        element("gymEditor.makeDefault").tap()
        app.buttons["Cancel"].tap()
        let promoted = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Garage Gym'")).firstMatch
        XCTAssertTrue(promoted.waitForExistence(timeout: 5))
        XCTAssertTrue(promoted.label.contains("Default"), promoted.label)
    }
}
