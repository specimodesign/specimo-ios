import XCTest
import UIKit
@testable import SpecimoScreens

final class BrandCardView: UIView {}
final class ChartView: UIView { override func draw(_ rect: CGRect) { UIColor.red.setFill(); UIRectFill(rect) } }

final class UIKitTreeTests: XCTestCase {
  private var windows: [UIWindow] = []
  private func tree(_ view: UIView, safeAreaTop: CGFloat = 0) -> [String: Any] {
    windows.append(show(view, safeAreaTop: safeAreaTop))
    return readUIKitTree(view).json()
  }
  private func label(_ t: String) -> UILabel { let l = UILabel(); l.text = t; return l }
  private func stack(_ axis: NSLayoutConstraint.Axis, _ views: UIView...) -> UIStackView { let s = UIStackView(arrangedSubviews: views); s.axis = axis; return s }
  private func layout(_ n: [String: Any]) -> [String: Any] { n["layout"] as! [String: Any] }

  func testTheReferenceCardReadsAsTheFixture() {
    XCTAssertEqual(canon(withoutFrames(tree(makeUIKitCard()))), canon(fixture("fixtures-ios-uikit-tree")))
  }

  func testAButtonStyledTheOldWayIsRead() {
    let t = tree(stack(.vertical, makeLegacyButton(), label("below")))
    let b = t.child(0)
    XCTAssertEqual(b["type"] as? String, "button")
    XCTAssertEqual(b["text"] as? String, "Share")
    XCTAssertEqual(canon(b["style"]!), ##"{"background":"#E8E4DA","radius":8}"##)
    XCTAssertEqual(canon(layout(b)["padding"]!), "[12,20,12,20]")
    XCTAssertEqual(canon(b["font"]!), ##"{"color":"#1B1B1F","size":16,"weight":600}"##)
  }

  func testAContainerLaidOutWithConstraintsIsEstimatedAndSaysSo() {
    let t = tree(makeUIKitCard(badge: true))
    XCTAssertEqual(canon(t["inferred"]!), #"["layout"]"#)
    XCTAssertEqual((t["children"] as! [[String: Any]]).count, 2)
    XCTAssertEqual(t.child(1)["text"] as? String, "Tonight")
    XCTAssertNil(t.child(0)["inferred"], "the card is a stack: read, not estimated")
  }

  func testStackMarginsDoNotIncludeTheSafeArea() {
    let s = stack(.vertical, label("a"), label("b"))
    s.isLayoutMarginsRelativeArrangement = true
    s.directionalLayoutMargins = .init(top: 16, leading: 8, bottom: 0, trailing: 8)
    let t = tree(s, safeAreaTop: 47)
    XCTAssertEqual(canon(layout(t)["padding"]!), "[16,8,0,8]")
  }

  func testDynamicColoursResolveForTheAppearance() {
    for (style, expected) in [(UIUserInterfaceStyle.dark, "#000000"), (.light, "#FFFFFF")] {
      let v = stack(.vertical, label("a"), label("b"))
      v.backgroundColor = .systemBackground
      v.overrideUserInterfaceStyle = style
      XCTAssertEqual((tree(v)["style"] as! [String: Any])["background"] as? String, expected)
    }
  }

  func testLeadingMarginsLandOnTheRightInRightToLeft() {
    let s = stack(.vertical, label("a"), label("b"))
    s.semanticContentAttribute = .forceRightToLeft
    s.isLayoutMarginsRelativeArrangement = true
    s.directionalLayoutMargins = .init(top: 0, leading: 24, bottom: 0, trailing: 0)
    XCTAssertEqual(canon(layout(tree(s))["padding"]!), "[0,24,0,0]")
  }

  func testWhatIsNotShownIsNotReported() {
    let hidden = label("Hidden"); hidden.isHidden = true
    let clear = label("Clear"); clear.alpha = 0
    let all = canon(tree(stack(.vertical, label("Shown"), hidden, clear, label("Also shown"))))
    XCTAssertTrue(all.contains("Shown") && all.contains("Also shown"))
    XCTAssertFalse(all.contains("Hidden") || all.contains("Clear"))
  }

  func testAnAppsOwnViewClassIsAComponent() {
    let own = BrandCardView(); own.backgroundColor = .red
    own.heightAnchor.constraint(equalToConstant: 40).isActive = true
    let plain = UIView(); plain.backgroundColor = .blue
    plain.heightAnchor.constraint(equalToConstant: 40).isActive = true
    let t = tree(stack(.vertical, own, plain))
    XCTAssertEqual((t.child(0)["component"] as? [String: Any])?["name"] as? String, "BrandCardView")
    XCTAssertEqual((t.child(0)["size"] as? [String: Any])?["height"] as? Int, 40)
    XCTAssertNil(t.child(1)["component"])
  }

  func testFillEquallyGivesEveryArrangedViewAShare() {
    let s = stack(.horizontal, label("a"), label("b"), label("c"))
    s.distribution = .fillEqually
    let t = tree(s)
    for i in 0..<3 { XCTAssertEqual((t.child(i)["size"] as? [String: Any])?["grow"] as? Int, 1) }
  }

  func testStackSpacingAlignmentAndShadow() {
    let s = stack(.vertical, label("a"), label("b"))
    s.spacing = 6; s.alignment = .center
    s.backgroundColor = .white
    s.layer.shadowOpacity = 0.25; s.layer.shadowRadius = 8; s.layer.shadowOffset = CGSize(width: 0, height: 4); s.layer.shadowColor = UIColor.black.cgColor
    let t = tree(s)
    XCTAssertEqual(layout(t)["gap"] as? Int, 6)
    XCTAssertEqual(layout(t)["align"] as? String, "center")
    XCTAssertEqual(canon((t["style"] as! [String: Any])["shadow"]!), ##"{"blur":8,"color":"#00000040","x":0,"y":4}"##)
  }

  func testControlsWithoutAPlaceInTheFormatBecomePictures() {
    let t = tree(stack(.vertical, UISwitch(), label("after")))
    XCTAssertEqual(t.child(0)["type"] as? String, "image")
    XCTAssertEqual((t.child(0)["untranslated"] as? [String: Int])?["UISwitch"], 1)
    XCTAssertNil(t.child(0)["children"])
  }

  func testAViewThatDrawsItselfIsAPicture() {
    let chart = ChartView(); chart.heightAnchor.constraint(equalToConstant: 80).isActive = true
    let t = tree(stack(.vertical, chart, label("after")))
    XCTAssertEqual(t.child(0)["type"] as? String, "image")
    XCTAssertEqual((t.child(0)["untranslated"] as? [String: Int])?["custom drawing"], 1)
    XCTAssertEqual((t.child(0)["component"] as? [String: Any])?["name"] as? String, "ChartView")
  }

  func testATextFieldReportsItsPlaceholderAsTheLabel() {
    let field = UITextField(); field.placeholder = "Email"
    let filled = UITextField(); filled.placeholder = "Name"; filled.text = "Ada"
    let t = tree(stack(.vertical, field, filled))
    XCTAssertEqual(t.child(0)["type"] as? String, "input")
    XCTAssertEqual(t.child(0)["label"] as? String, "Email")
    XCTAssertNil(t.child(0)["text"])
    XCTAssertEqual(t.child(1)["text"] as? String, "Ada")
  }
}
