import XCTest

final class PagingTests: XCTestCase {
  func testPaging() {
    let app = XCUIApplication()
    app.launchArguments = ["-designPreview", "-selected", "0"]
    app.launch()
    func point(_ x: Double, _ y: Double) -> XCUICoordinate {
      app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }
    func check(_ name: String) {
      let button = app.buttons[name].firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: 5))
      XCTAssertTrue(button.isSelected, "Expected " + name)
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
}
