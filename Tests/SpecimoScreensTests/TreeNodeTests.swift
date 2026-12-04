import XCTest
@testable import SpecimoScreens

final class TreeNodeTests: XCTestCase {
  private func view(_ kids: TreeNode..., configure: (TreeNode) -> Void = { _ in }) -> TreeNode {
    let n = TreeNode("view"); n.children = kids; configure(n); return n
  }
  private func text(_ t: String) -> TreeNode { let n = TreeNode("text"); n.text = t; return n }
  private func f(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

  func testHexWritesAlphaOnlyWhenNotOpaque() {
    let light = UITraitCollection(userInterfaceStyle: .light)
    XCTAssertEqual(hex(UIColor(red: 0x33 / 255, green: 0x55 / 255, blue: 1, alpha: 1), traits: light), "#3355FF")
    XCTAssertEqual(hex(UIColor(red: 0x33 / 255, green: 0x55 / 255, blue: 1, alpha: 0.5), traits: light), "#3355FF80")
    XCTAssertNil(hex(.clear, traits: light))
    XCTAssertEqual(hex(.systemBackground, traits: UITraitCollection(userInterfaceStyle: .dark)), "#000000")
  }

  func testJsonHasOnlyWhatWasSet() {
    XCTAssertEqual(canon(text("Hi").json()), #"{"text":"Hi","type":"text"}"#)
    let padded = text("Hi"); padded.padding = [16, 16, 16, 16]
    XCTAssertEqual(canon(padded.json()), #"{"layout":{"padding":[16,16,16,16]},"text":"Hi","type":"text"}"#)
    let box = view(text("a"), text("b")) { $0.direction = "column"; $0.gap = 12.5 }
    XCTAssertEqual(canon(box.json()["layout"]!), #"{"align":"start","direction":"column","gap":12.5,"justify":"start","padding":[0,0,0,0]}"#)
  }

  func testLayoutFromFramesFindsRowsAndColumns() {
    XCTAssertEqual(layoutFromFrames([f(0, 0, 100, 20), f(0, 32, 100, 20), f(0, 64, 100, 20)]), .flow(direction: "column", gap: 12))
    XCTAssertEqual(layoutFromFrames([f(0, 0, 40, 20), f(48, 0, 40, 20)]), .flow(direction: "row", gap: 8))
    XCTAssertEqual(layoutFromFrames([f(0, 0, 40, 20)]), .flow(direction: "column", gap: 0))
    XCTAssertEqual(layoutFromFrames([f(0, 0, 40, 20), f(10, 5, 40, 20)]), .layered)
    XCTAssertEqual(layoutFromFrames([f(0, 0, 40, 20), f(48, 0, 40, 20), f(0, 28, 40, 20), f(48, 28, 40, 20)]), .layered)
  }

  func testCollapseDropsBareWrappers() {
    let wrapped = view(view(text("a")) { $0.padding = [8, 8, 8, 8] }, text("b")).collapse()
    XCTAssertEqual(wrapped.children[0].type, "text")
    XCTAssertEqual(wrapped.children[0].margin, [8, 8, 8, 8])
    let kept = view(view(text("a")) { $0.id = "keep" }, text("b")).collapse()
    XCTAssertEqual(kept.children[0].type, "view")
  }

  func testCollapseGivesAButtonItsInnerLayout() {
    let inner = view(text("Buy")) { $0.direction = "row"; $0.justify = "center"; $0.align = "center"; $0.padding = [12, 20, 12, 20] }
    let button = TreeNode("button"); button.children = [inner]
    let b = view(button, text("x")).collapse().children[0]
    XCTAssertEqual(b.type, "button")
    XCTAssertEqual(b.padding, [12, 20, 12, 20])
    XCTAssertEqual(b.justify, "center")
    XCTAssertEqual(b.children.map(\.type), ["text"])
  }

  func testCollapseDropsEmptyViewsButKeepsSpacers() {
    let root = view(text("a"), view(), view { $0.size["grow"] = 1 }, view { $0.size["height"] = 16 }).collapse()
    XCTAssertEqual(root.children.count, 3)
  }

  func testABorderDrawnInsideTakesItsWidthFromThePadding() {
    let card = view(text("a"), text("b")) { $0.padding = [16, 16, 16, 16]; $0.style["borderWidth"] = CGFloat(1) }
    card.borderInside()
    XCTAssertEqual(card.padding, [15, 15, 15, 15])
    let tight = view(text("a"), text("b")) { $0.padding = [0, 4, 0, 4]; $0.style["borderWidth"] = CGFloat(2) }
    tight.borderInside()
    XCTAssertEqual(tight.padding, [0, 2, 0, 2])
  }

  func testUnreadableShareCountsContainers() {
    let root = view(view(text("a"), text("b")) { $0.inferred.insert("layout") }, view(text("c"), text("d")), view(text("e"), text("f")) { $0.inferred.insert("layout") })
    XCTAssertEqual(unreadableShare(root), 0.5, accuracy: 0.0001)
    XCTAssertEqual(unreadableShare(text("x")), 0)
  }
}
