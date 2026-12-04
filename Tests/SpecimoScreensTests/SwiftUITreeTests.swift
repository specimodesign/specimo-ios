import XCTest
import SwiftUI
import Observation
@testable import SpecimoScreens

final class CartModel: ObservableObject { @Published var count = 2 }
struct NeedsCart: View {
  @EnvironmentObject var cart: CartModel
  var body: some View { Text("Items: \(cart.count)") }
}
struct MapBox: UIViewRepresentable {
  func makeUIView(context: Context) -> UIView { UIView() }
  func updateUIView(_ uiView: UIView, context: Context) {}
}
struct RowItem: View {
  let name: String
  var body: some View { HStack(spacing: 8) { Image(systemName: "star"); Text(name) } }
}

@available(iOS 17.0, *) @Observable final class Basket { var count = 1 }
@available(iOS 17.0, *) struct NeedsBasket: View {
  @Environment(Basket.self) private var basket
  var body: some View { Text("Basket: \(basket.count)") }
}
struct AppTheme { let accent: Color }
struct ThemeKey: EnvironmentKey { static let defaultValue = AppTheme(accent: .red) }
extension EnvironmentValues { var theme: AppTheme { get { self[ThemeKey.self] } set { self[ThemeKey.self] = newValue } } }
struct Themed: View {
  @Environment(\.theme) private var theme
  @State private var open = false
  var body: some View { Text("themed").foregroundColor(theme.accent) }
}

final class SwiftUITreeTests: XCTestCase {
  private func tree<V: View>(_ view: V, dark: Bool = false, rtl: Bool = false) -> [String: Any] {
    readSwiftUITree(view, traits: UITraitCollection(userInterfaceStyle: dark ? .dark : .light), rtl: rtl).json()
  }
  private func layout(_ n: [String: Any]) -> [String: Any] { n["layout"] as! [String: Any] }
  private func font(_ n: [String: Any]) -> [String: Any] { n["font"] as! [String: Any] }

  func testTheReferenceCardReadsAsTheFixture() {
    XCTAssertEqual(canon(tree(SwiftUICard())), canon(fixture("fixtures-ios-swiftui-tree")))
  }

  func testAStackIsAsWideAsItsFlexibleChildrenMakeIt() {
    // SwiftUI gives a stack all the room when something inside it can take it: a Spacer along a row makes the row
    // fill, and a column holding that row fills too. Without one, a stack hugs.
    let t = tree(VStack { Text("a"); HStack { Text("b"); Spacer(); Text("c") } })
    XCTAssertEqual((t.child(0)["size"] as? [String: Any])?["width"] as? String, "fill")
    XCTAssertEqual((t.child(0, 1)["size"] as? [String: Any])?["width"] as? String, "fill")
    XCTAssertNil((t.child(0)["size"] as? [String: Any])?["height"])
    let hug = tree(VStack { Text("a"); HStack { Text("b"); Text("c") } })
    XCTAssertNil(hug.child(0)["size"])
    let tall = tree(VStack { Text("a"); Spacer(); Text("z") })
    XCTAssertEqual((tall.child(0)["size"] as? [String: Any])?["height"] as? String, "fill")
  }

  func testAViewWithAnEnvironmentObjectIsOneOpaqueNodeAndNothingStops() {
    let t = tree(VStack { Text("before"); NeedsCart(); Text("after") })
    let stack = t.child(0)
    XCTAssertEqual(stack.child(0)["text"] as? String, "before")
    XCTAssertEqual(stack.child(2)["text"] as? String, "after")
    let opaque = stack.child(1)
    XCTAssertEqual((opaque["component"] as? [String: Any])?["name"] as? String, "NeedsCart")
    XCTAssertEqual(canon(opaque["inferred"]!), #"["font","layout","size","style"]"#)
    XCTAssertEqual((opaque["untranslated"] as? [String: Int])?["NeedsCart"], 1)
  }

  func testAViewThatNeedsAnObservableObjectFromTheEnvironmentIsNotOpened() throws {
    guard #available(iOS 17.0, *) else { throw XCTSkip("Observation needs iOS 17") }
    // Reading it outside SwiftUI's own update stops the app when the object is not there.
    let opaque = tree(VStack { Text("before"); NeedsBasket(); Text("after") }).child(0, 1)
    XCTAssertEqual((opaque["untranslated"] as? [String: Int])?["NeedsBasket"], 1)
  }

  func testAViewWithPlainEnvironmentValuesAndStateIsRead() {
    let themed = tree(VStack { Text("before"); Themed() }).child(0, 1)
    XCTAssertEqual(themed["text"] as? String, "themed")
    XCTAssertEqual((themed["component"] as? [String: Any])?["name"] as? String, "Themed")
    XCTAssertNil(themed["inferred"])
  }

  func testFontAndColourSetOnAContainerReachTheTextsBelow() {
    let t = tree(VStack { Text("one"); Text("two").font(.system(size: 12)) }.font(.headline).foregroundColor(.red))
    let one = font(t.child(0, 0)), two = font(t.child(0, 1))
    XCTAssertEqual(one["size"] as? Int, 17)
    XCTAssertEqual(one["weight"] as? Int, 600)
    XCTAssertEqual(two["size"] as? Int, 12)
    XCTAssertEqual(two["weight"] as? Int, 400)
    XCTAssertEqual(one["color"] as? String, two["color"] as? String)
    XCTAssertNotEqual(one["color"] as? String, "#000000")
  }

  func testPaddingInsideADrawingIsPaddingAndOutsideIsMargin() {
    let plain = tree(VStack { Text("a").padding(8); Text("z") }).child(0, 0)
    XCTAssertEqual(canon(layout(plain)["padding"]!), "[8,8,8,8]")
    XCTAssertNil(plain["margin"])
    let inside = tree(VStack { Text("a").padding(8).background(Color.white); Text("z") }).child(0, 0)
    XCTAssertEqual(canon(layout(inside)["padding"]!), "[8,8,8,8]")
    let outside = tree(VStack { Text("a").background(Color.white).padding(8); Text("z") }).child(0, 0)
    XCTAssertEqual(canon(outside["margin"]!), "[8,8,8,8]")
    XCTAssertNil(outside["layout"])
  }

  func testAForEachOverPlainDataIsExpanded() {
    let t = tree(VStack { ForEach(["a", "b", "c"], id: \.self) { Text($0) } })
    XCTAssertEqual((t.child(0)["children"] as! [[String: Any]]).map { $0["text"] as? String }, ["a", "b", "c"])
  }

  func testAButtonKeepsItsLabelAndNamesItsStyle() {
    let b = tree(VStack { Button("Pay") {}.buttonStyle(.borderedProminent); Text("z") }).child(0, 0)
    XCTAssertEqual(b["type"] as? String, "button")
    XCTAssertEqual(b.child(0)["text"] as? String, "Pay")
    XCTAssertEqual((b["untranslated"] as? [String: Int])?["BorderedProminentButtonStyle"], 1)
  }

  func testLeadingPaddingLandsOnTheRightInRightToLeft() {
    let t = tree(VStack { Text("a"); Text("b") }.padding(.leading, 24).background(Color.white), rtl: true)
    XCTAssertEqual(canon(layout(t.child(0))["padding"]!), "[0,24,0,0]")
    let inTree = tree(VStack { Text("a"); Text("b") }.padding(.leading, 24).background(Color.white).environment(\.layoutDirection, .rightToLeft))
    XCTAssertEqual(canon(layout(inTree.child(0))["padding"]!), "[0,24,0,0]")
  }

  func testDynamicColoursResolveForTheAppearance() {
    let v = VStack { Text("a"); Text("b") }.background(Color(.systemBackground))
    XCTAssertEqual((tree(v, dark: true).child(0)["style"] as! [String: Any])["background"] as? String, "#000000")
    XCTAssertEqual((tree(v).child(0)["style"] as! [String: Any])["background"] as? String, "#FFFFFF")
  }

  func testContainersTheReaderDoesNotKnowAreOpaque() {
    let screen = List { Text("a"); Text("b") }
    let node = readSwiftUITree(screen, traits: UITraitCollection(userInterfaceStyle: .light), rtl: false)
    XCTAssertEqual(node.children.first?.untranslated["List"], 1)
    XCTAssertEqual(unreadableShare(node), 0.5, "the root was read; the List was not")
    let mixed = tree(VStack { Text("a"); MapBox(); Text("b") }).child(0, 1)
    XCTAssertEqual((mixed["untranslated"] as? [String: Int])?["MapBox"], 1)
    XCTAssertEqual(canon(mixed["inferred"]!), #"["font","layout","size","style"]"#)
  }

  func testTheRestOfTheVocabulary() {
    let t = tree(ScrollView {
      VStack(spacing: 4) {
        ForEach(["a"], id: \.self) { RowItem(name: $0) }
        ZStack(alignment: .bottomTrailing) { Color.red; Text("badge") }.frame(maxWidth: .infinity).frame(height: 40)
        Text("Count \(3)").underline().kerning(1)
        Text("styled").font(.headline).fontWeight(.medium).multilineTextAlignment(.center)
        TextField("Email", text: .constant(""))
        Rectangle().fill(Color.blue).frame(width: 10, height: 10).opacity(0.5)
        Text("lifted").shadow(color: .black, radius: 4, x: 0, y: 2).border(Color.green, width: 2)
        if true { Text("cond") }
        Toggle("On", isOn: .constant(true))
      }
    })
    let scroll = t.child(0)
    XCTAssertEqual(scroll["type"] as? String, "scroll")
    let stack = scroll.child(0)
    XCTAssertEqual(layout(stack)["gap"] as? Int, 4)
    let row = stack.child(0)
    XCTAssertEqual((row["component"] as? [String: Any])?["name"] as? String, "RowItem")
    XCTAssertEqual(canon((row["component"] as! [String: Any])["props"]!), #"{"name":"a"}"#)
    XCTAssertEqual(row.child(0)["type"] as? String, "image")
    XCTAssertEqual(layout(row)["direction"] as? String, "row")
    let z = stack.child(1)
    XCTAssertEqual(canon(z["size"]!), #"{"height":40,"width":"fill"}"#)
    XCTAssertNotNil(z.child(1)["position"])
    XCTAssertEqual((z["untranslated"] as? [String: Int])?["ZStack alignment"], 1)
    let counted = stack.child(2)
    XCTAssertEqual(counted["text"] as? String, "Count 3")
    XCTAssertEqual(font(counted)["decoration"] as? String, "underline")
    XCTAssertEqual(font(counted)["letterSpacing"] as? Int, 1)
    let styled = font(stack.child(3))
    XCTAssertEqual([styled["size"] as? Int, styled["weight"] as? Int], [17, 500])
    XCTAssertEqual(styled["align"] as? String, "center")
    XCTAssertEqual(stack.child(4)["type"] as? String, "input")
    XCTAssertEqual(stack.child(4)["label"] as? String, "Email")
    XCTAssertEqual(canon(stack.child(5)["size"]!), #"{"height":10,"width":10}"#)
    XCTAssertEqual((stack.child(5)["style"] as! [String: Any])["opacity"] as? Double, 0.5)
    let lifted = stack.child(6)["style"] as! [String: Any]
    XCTAssertEqual(lifted["borderWidth"] as? Int, 2)
    XCTAssertNotNil(lifted["shadow"])
    XCTAssertEqual(stack.child(7)["text"] as? String, "cond")
    XCTAssertEqual(stack.child(8)["type"] as? String, "image")
    XCTAssertEqual((stack.child(8)["untranslated"] as? [String: Int])?["Toggle"], 1)
  }
}
