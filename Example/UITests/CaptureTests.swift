import XCTest
import SpecimoSnapshot

/// The real path: the app reads its screen and publishes the tree, the UI test collects it and writes the snapshot.
final class CaptureTests: XCTestCase {
  private var dir: URL!
  override func setUpWithError() throws {
    continueAfterFailure = false
    // SPECIMO_EXAMPLE_SNAPSHOTS keeps the snapshots (to refresh the importer's fixtures); otherwise a temporary folder.
    let keep = ProcessInfo.processInfo.environment["SPECIMO_EXAMPLE_SNAPSHOTS"]
    dir = keep.map { URL(fileURLWithPath: $0) } ?? FileManager.default.temporaryDirectory.appendingPathComponent("specimo-example-\(UUID().uuidString)")
  }

  private func capture(_ screen: String, tree: Bool = true) throws -> [String: Any] {
    let file = try SpecimoSnapshot.capture(XCUIApplication(), screen: screen, directory: dir, tree: tree)
    return try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as! [String: Any]
  }
  private func canon(_ v: Any) -> String { String(data: try! JSONSerialization.data(withJSONObject: v, options: [.sortedKeys]), encoding: .utf8)! }
  private func baseline(_ name: String) throws -> Any {
    let url = try XCTUnwrap(Bundle(for: CaptureTests.self).url(forResource: name, withExtension: "json"))
    return try JSONSerialization.jsonObject(with: Data(contentsOf: url))
  }
  private func nodes(_ n: [String: Any]) -> Int { 1 + ((n["children"] as? [[String: Any]]) ?? []).reduce(0) { $0 + nodes($1) } }

  func testALargeTreeArrivesWhole() throws {
    let started = Date()
    let snap = try capture("big")
    XCTAssertEqual(snap["format"] as? Int, 2)
    let tree = try XCTUnwrap(snap["tree"] as? [String: Any])
    XCTAssertGreaterThan(nodes(tree), 3900)
    XCTAssertLessThan(Date().timeIntervalSince(started), 60, "launch, publish and collect")
  }

  func testTheSwiftUICardCarriesItsTreeAndTheSameElementsAsBefore() throws {
    let snap = try capture("swiftui-card")
    XCTAssertEqual(snap["format"] as? Int, 2)
    let card = try XCTUnwrap(((snap["tree"] as? [String: Any])?["children"] as? [[String: Any]])?.first)
    XCTAssertEqual((card["style"] as? [String: Any])?["background"] as? String, "#F4F1EA")
    XCTAssertEqual((card["component"] as? [String: Any])?["name"] as? String, "SwiftUICard")
    XCTAssertEqual(canon(snap["elements"]!), canon(try baseline("elements-swiftui-card-0.3.0")))
  }

  func testTheUIKitCardCarriesItsTreeAndTheSameElementsAsBefore() throws {
    let snap = try capture("uikit-card")
    XCTAssertEqual(snap["format"] as? Int, 2)
    let card = try XCTUnwrap(((snap["tree"] as? [String: Any])?["children"] as? [[String: Any]])?.first)
    XCTAssertEqual(card["id"] as? String, "event-card")
    XCTAssertEqual((card["style"] as? [String: Any])?["background"] as? String, "#F4F1EA")
    XCTAssertNotNil(card["frame"], "UIKit trees carry frames")
    XCTAssertEqual(canon(snap["elements"]!), canon(try baseline("elements-uikit-card-0.3.0")))
  }

  func testAScreenThatCannotBeReadFallsBackAndTheTreeCanBeTurnedOff() throws {
    let list = try capture("list")
    XCTAssertEqual(list["format"] as? Int, 1)
    XCTAssertNil(list["tree"])
    XCTAssertFalse((list["elements"] as! [[String: Any]]).isEmpty)
    let off = try capture("swiftui-card", tree: false)
    XCTAssertEqual(off["format"] as? Int, 1)
    XCTAssertNil(off["tree"])
  }

  func testNothingIsPublishedOutsideASpecimoScreen() {
    let app = XCUIApplication()
    app.launch()
    XCTAssertTrue(app.staticTexts["home"].waitForExistence(timeout: 10))
    XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'specimo-tree-'")).firstMatch.exists)
    app.terminate()
  }
}
