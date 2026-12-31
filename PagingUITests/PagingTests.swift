import CoreLocation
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
    app.buttons["Profile"].firstMatch.tap()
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

extension PagingTests {
  func testTrailMap() {
    let app = XCUIApplication()
    app.launchArguments = ["-isolatedUITest", "-openSlopes"]
    app.launch()
    let search = app.buttons["Find trails and lifts"].firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 15))
    search.tap()
    let field = app.searchFields.firstMatch
    XCTAssertTrue(field.waitForExistence(timeout: 5))
    field.tap()
    field.typeText("Sky Quad")
    let result = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sky Quad'")).firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 5))
    result.tap()
    let close = app.buttons["Close details"].firstMatch
    XCTAssertTrue(close.waitForExistence(timeout: 5))
    close.tap()
    app.buttons["Fit map"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Expand ride panel"].firstMatch.exists)
    XCTAssertTrue(app.buttons["Start ride"].firstMatch.exists)
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.36)).press(
      forDuration: 0.15,
      thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.36)))
    XCTAssertTrue(app.buttons["Slopes"].firstMatch.isSelected)

    let terrain = app.otherElements["terrainMap"].firstMatch
    XCTAssertTrue(terrain.waitForExistence(timeout: 5))
    terrain.pinch(withScale: 1.5, velocity: 1)
    terrain.rotate(0.35, withVelocity: 1)
    app.buttons["Switch to Apple Maps"].firstMatch.tap()
    XCTAssertTrue(app.buttons["Show 3D terrain"].firstMatch.waitForExistence(timeout: 5))
    app.buttons["Show 3D terrain"].firstMatch.tap()
    XCTAssertTrue(terrain.waitForExistence(timeout: 5))
  }

  func testPanelGestures() {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-isolatedUITest", "-openSlopes"]
    app.launch()
    let handle = app.buttons["Expand ride panel"].firstMatch
    XCTAssertTrue(handle.waitForExistence(timeout: 12))
    handle.swipeUp()
    let collapse = app.buttons["Collapse ride panel"].firstMatch
    XCTAssertTrue(collapse.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Log a day"].firstMatch.exists)
    let shot = XCTAttachment(screenshot: app.screenshot())
    shot.name = "Ride panel"
    shot.lifetime = .keepAlways
    add(shot)
    collapse.swipeDown()
    XCTAssertTrue(handle.waitForExistence(timeout: 5))
    XCTAssertTrue(app.buttons["Start ride"].firstMatch.isHittable)
  }
}

#if targetEnvironment(simulator)
  extension PagingTests {
    @available(iOS 17.0, *)
    func testRideOutsideTerrain() {
      continueAfterFailure = false
      let app = XCUIApplication()
      app.launchArguments = ["-isolatedUITest", "-openSlopes"]
      let device = XCUIDevice.shared
      let original = device.location
      defer { device.location = original }
      device.location = XCUILocation(location: CLLocation(latitude: 49.28, longitude: -123.12))
      app.launch()
      let terrain = app.otherElements["terrainMap"].firstMatch
      XCTAssertTrue(terrain.waitForExistence(timeout: 12))
      app.buttons["Expand ride panel"].firstMatch.tap()
      XCTAssertTrue(app.buttons["Collapse ride panel"].firstMatch.waitForExistence(timeout: 5))
      app.buttons["Start ride"].firstMatch.tap()
      let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      let allow = system.buttons["Allow While Using App"].firstMatch
      if allow.waitForExistence(timeout: 4) { allow.tap() }
      device.location = XCUILocation(location: CLLocation(latitude: 49.2801, longitude: -123.12))
      let arrow = app.buttons["Show my position"].firstMatch
      XCTAssertTrue(arrow.waitForExistence(timeout: 12))
      XCTAssertTrue(app.buttons["Show 3D terrain"].firstMatch.waitForExistence(timeout: 6))
      XCTAssertEqual(arrow.value as? String, "Following")
      XCTAssertTrue(app.buttons["Expand ride panel"].firstMatch.exists)
      app.buttons["Finish"].firstMatch.tap()
      app.buttons["Finish & save"].firstMatch.tap()
      XCTAssertTrue(terrain.waitForExistence(timeout: 6))
    }

    @available(iOS 17.0, *)
    func testRecordRide() {
      continueAfterFailure = false
      let app = XCUIApplication()
      app.launchArguments = ["-isolatedUITest", "-openSlopes"]
      let device = XCUIDevice.shared
      let original = device.location
      defer { device.location = original }
      device.location = XCUILocation(location: CLLocation(latitude: 49.39, longitude: -123.2))
      app.launch()
      let start = app.buttons["Start ride"].firstMatch
      XCTAssertTrue(start.waitForExistence(timeout: 10))
      start.tap()
      let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
      let allow = system.buttons["Allow While Using App"].firstMatch
      if allow.waitForExistence(timeout: 4) { allow.tap() }
      device.location = XCUILocation(location: CLLocation(latitude: 49.3901, longitude: -123.2))
      let arrow = app.buttons["Show my position"].firstMatch
      XCTAssertTrue(arrow.waitForExistence(timeout: 12))
      func checkMode(_ mode: String) {
        let predicate = NSPredicate(format: "value == %@", mode)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: arrow)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
      }
      func panAndReturn() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.39)).press(
          forDuration: 0.1,
          thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.28, dy: 0.4)))
        checkMode("Explore")
        arrow.tap()
        checkMode("Following")
      }
      func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
      }
      checkMode("Following")
      for (lat, lon) in [
        (49.39028, -123.19990), (49.39048, -123.19996), (49.39066, -123.19982),
        (49.39088, -123.19985),
      ] {
        device.location = XCUILocation(location: CLLocation(latitude: lat, longitude: lon))
        Thread.sleep(forTimeInterval: 1.1)
      }
      checkMode("Following")
      capture("Terrain follow")
      panAndReturn()
      app.buttons["Switch to Apple Maps"].firstMatch.tap()
      device.location = XCUILocation(
        location: CLLocation(latitude: 49.39110, longitude: -123.19980))
      checkMode("Following")
      capture("Apple Maps follow")
      panAndReturn()
      app.buttons["Pause"].firstMatch.tap()
      app.buttons["Resume"].firstMatch.tap()
      app.buttons["Finish"].firstMatch.tap()
      app.buttons["Finish & save"].firstMatch.tap()
      XCTAssertTrue(start.waitForExistence(timeout: 5))
      app.buttons["Expand ride panel"].firstMatch.tap()
      let ride = app.buttons.matching(NSPredicate(format: "label CONTAINS 'km/h top'")).firstMatch
      XCTAssertTrue(ride.waitForExistence(timeout: 5))
      XCTAssertFalse(ride.label.contains("0.00 km ·"))
      ride.tap()
      XCTAssertTrue(app.staticTexts["Recorded route"].firstMatch.waitForExistence(timeout: 8))
    }
  }
#endif
