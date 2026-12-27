import XCTest

final class NotePctUITests: XCTestCase {
  @MainActor func testWhatNotificationCenterShows() throws {
    let app = XCUIApplication()
    app.launch()
    let state = app.staticTexts["state"]
    let done = NSPredicate(format: "label BEGINSWITH 'granted'")
    expectation(for: done, evaluatedWith: state)
    waitForExpectations(timeout: 60)
    print("row: iOS \(UIDevice.current.systemVersion) \(state.label)")
    let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    XCUIDevice.shared.press(.home)
    let top = board.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.0))
    top.press(forDuration: 0.1, thenDragTo: board.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.85)))
    sleep(3)
    func read(_ name: String) {
      let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      shot.name = name
      shot.lifetime = .keepAlways
      add(shot)
      try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/ios-\(name).png"))
      let any = board.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '%' OR label CONTAINS 'NotePct'"))
      var seen = Set<String>()
      for at in 0..<min(any.count, 80) { seen.insert(any.element(boundBy: at).label) }
      for label in seen.sorted() { print("row: \(name) [\(label)]") }
    }
    read("opened")
    board.swipeUp()
    sleep(2)
    read("swiped")
  }
}
