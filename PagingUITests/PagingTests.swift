import XCTest

final class PagingTests: XCTestCase {
  func testPaging() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-designPreview", "-isolatedUITest"]
    app.launch()
    func point(_ x: Double, _ y: Double) -> XCUICoordinate {
      app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    func check(_ name: String) {
      let button = app.buttons[name].firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: 5))
      XCTAssertTrue(button.wait(for: \.isSelected, toEqual: true, timeout: 3), "Expected " + name)
      let shot = XCTAttachment(screenshot: app.screenshot())
      shot.name = name
      shot.lifetime = .keepAlways
      add(shot)
    }
    check("Home")
    point(0.22, 0.18).press(forDuration: 0.04, thenDragTo: point(0.87, 0.18))
    check("Home")
    point(0.8, 0.18).press(forDuration: 0.04, thenDragTo: point(0.13, 0.18))
    check("Slopes")
    point(0.8, 0.68).press(forDuration: 0.04, thenDragTo: point(0.13, 0.68))
    check("Profile")
    point(0.8, 0.62).press(forDuration: 0.04, thenDragTo: point(0.13, 0.62))
    check("Profile")
    point(0.18, 0.65).press(forDuration: 0.04, thenDragTo: point(0.87, 0.65))
    check("Slopes")
    app.buttons["Home"].firstMatch.tap()
    check("Home")
    let dock = app.buttons["Profile"].firstMatch.coordinate(
      withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    dock.press(
      forDuration: 0.1,
      thenDragTo: app.buttons["Slopes"].firstMatch.coordinate(
        withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
    check("Slopes")
    app.buttons["Profile"].firstMatch.tap()
    check("Profile")
    app.buttons["Home"].firstMatch.tap()
    check("Home")
    app.buttons["Expand camera"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Done"].firstMatch.waitForExistence(timeout: 5))
  }

  func testResortCameras() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-isolatedUITest"]
    app.launch()
    func choose(_ resort: Int, _ name: String) {
      let row = app.buttons["resort-\(resort)"].firstMatch
      XCTAssertTrue(row.waitForExistence(timeout: 8))
      row.tap()
      XCTAssertTrue(row.waitForNonExistence(timeout: 5), "Resort did not change")
      switchCamera(name)
    }
    func switchCamera(_ name: String) {
      let menu = app.buttons["cameraMenu"].firstMatch
      XCTAssertTrue(menu.waitForExistence(timeout: 5))
      menu.tap()
      let option = app.buttons[name].firstMatch
      XCTAssertTrue(option.waitForExistence(timeout: 5))
      option.tap()
      XCTAssertTrue(app.buttons["Reload camera"].firstMatch.waitForNonExistence(timeout: 5))
      XCTAssertTrue(menu.label.contains(name), menu.label)
    }
    choose(2, "Stoke-O-Meter")
    switchCamera("Mystery Peak")
    switchCamera("Stoke-O-Meter")
    app.buttons["Slopes"].firstMatch.tap()
    XCTAssertTrue(app.webViews.firstMatch.waitForNonExistence(timeout: 5))
    app.buttons["Home"].firstMatch.tap()
    XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 10))
    choose(1, "Gravity")
    choose(3, "Rendezvous Lodge")
    choose(0, "Lions Express")
    app.buttons["resort-2"].firstMatch.tap()
    XCTAssertTrue(app.buttons["cameraMenu"].firstMatch.label.contains("Stoke-O-Meter"))
  }
}
