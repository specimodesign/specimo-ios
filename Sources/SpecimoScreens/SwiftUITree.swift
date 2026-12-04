#if canImport(UIKit)
import SwiftUI
import UIKit

/// E15 phase 2: a SwiftUI screen as its code declares it. `Mirror` walks the view value the app registered: stacks,
/// padding, backgrounds, shapes, frames, text with its font and colour, and the `body` of the app's own views. Values
/// are taken through SwiftUI's public types wherever a mirrored child can be cast to one (Color, Font, EdgeInsets,
/// alignments); the names in `SwiftUINames` decide what a private type means. A type the reader does not know, and a
/// view it may not open (one that reads an environment or state object), becomes one node marked as estimated.
///
/// The tree has no frames: nothing here asks SwiftUI where a view ended up.
func readSwiftUITree(_ view: Any, traits: UITraitCollection, rtl: Bool, background: UIColor = .systemBackground) -> TreeNode {
  let root = TreeNode("view")
  root.size = ["width": "fill", "height": "fill"]
  if let bg = hex(background, traits: traits) { root.style["background"] = bg }
  root.children = SwiftUIReader(traits: traits).read(view, Env(rtl: rtl))
  return root.collapse()
}

/// Whether the screen the app registered is a UIKit view or view controller shown through SwiftUI (looking through
/// `AnyView` and modifiers).
func swiftUIScreenIsUIKit(_ view: Any) -> Bool {
  var value = view
  for _ in 0..<40 {
    if value is any UIViewRepresentable || value is any UIViewControllerRepresentable { return true }
    let m = Mirror(reflecting: value)
    let type = String(reflecting: Swift.type(of: value))
    if type.hasPrefix("SwiftUI.AnyView"), let storage = m.children.first(where: { $0.label == "storage" })?.value,
      let inner = Mirror(reflecting: storage).children.first(where: { $0.label == "view" })?.value { value = inner }
    else if type.hasPrefix("SwiftUI.ModifiedContent"), let inner = m.children.first(where: { $0.label == "content" })?.value { value = inner }
    else { return false }
  }
  return false
}

/// What a container hands down to the views inside it.
private struct Env {
  var rtl: Bool
  var font: Font?
  var weight: Int?
  var color: Color?
  var align: String?
  var axis = "column"
}

/// `ForEach` with its content called for each element, through its public API.
private protocol ExpandableForEach { func specimoContents() -> [Any] }
extension ForEach: ExpandableForEach where Content: View {
  fileprivate func specimoContents() -> [Any] { data.map { content($0) as Any } }
}

private final class SwiftUIReader {
  let traits: UITraitCollection
  /// Guards against views whose body builds themselves again.
  private var depth = 0
  init(traits: UITraitCollection) { self.traits = traits }

  // MARK: mirror helpers

  private func name(_ value: Any) -> (module: String, base: String) {
    let full = String(reflecting: Swift.type(of: value))
    let head = full.prefix { $0 != "<" }
    let parts = head.split(separator: ".")
    return (String(parts.first ?? ""), String(parts.last ?? Substring(head)))
  }
  private func child(_ value: Any, _ label: String) -> Any? { Mirror(reflecting: value).children.first { $0.label == label }?.value }
  private func path(_ value: Any, _ labels: String...) -> Any? { labels.reduce(Optional(value)) { v, l in v.flatMap { child($0, l) } } }
  /// The value inside an Optional, or nil.
  private func unwrap(_ value: Any?) -> Any? {
    guard let value else { return nil }
    let m = Mirror(reflecting: value)
    return m.displayStyle == .optional ? m.children.first?.value : value
  }
  private func hexOf(_ color: Color?) -> String? { color.flatMap { hex(UIColor($0), traits: traits) } }
  private func opaque(_ label: String, component: String? = nil) -> TreeNode {
    let n = TreeNode("view")
    n.inferred = ["layout", "style", "font", "size"]
    n.miss(label)
    n.componentName = component
    return n
  }

  // MARK: views

  func read(_ value: Any, _ env: Env) -> [TreeNode] {
    depth += 1
    defer { depth -= 1 }
    let (module, base) = name(value)
    if depth > 80 { return [opaque(base)] }
    if module != "SwiftUI" && module != "Swift" { return own(value, base, env) }

    switch base {
    case "ModifiedContent":
      guard let content = child(value, "content"), let modifier = child(value, "modifier") else { return [opaque(base)] }
      return modified(content, modifier, env)
    case "TupleView":
      guard let tuple = child(value, "value") else { return [] }
      return Mirror(reflecting: tuple).children.flatMap { read($0.value, env) }
    case "Optional":
      return unwrap(value).map { read($0, env) } ?? []
    case "_ConditionalContent":
      guard let storage = child(value, "storage"), let branch = Mirror(reflecting: storage).children.first?.value else { return [] }
      return read(branch, env)
    case "AnyView":
      guard let inner = path(value, "storage", "view") else { return [opaque(base)] }
      return read(inner, env)
    case "Group":
      return child(value, "content").map { read($0, env) } ?? [opaque(base)]
    case "ForEach":
      guard let each = value as? ExpandableForEach else { return [opaque(base)] }
      return each.specimoContents().flatMap { read($0, env) }
    case "VStack", "HStack", "ZStack", "LazyVStack", "LazyHStack":
      return [stack(value, base, env)]
    case "ScrollView":
      let n = TreeNode("scroll")
      let axes = path(value, "configuration", "axes") as? Axis.Set
      n.direction = axes == .horizontal ? "row" : "column"
      var inner = env; inner.axis = n.direction
      n.children = child(value, "content").map { read($0, inner) } ?? []
      return [n]
    case "Text":
      return [text(value, env)]
    case "Image":
      return [TreeNode("image")]
    case "Spacer":
      let n = TreeNode("view")
      n.size["grow"] = 1
      n.size[env.axis == "row" ? "width" : "height"] = "fill"
      if let min = unwrap(child(value, "minLength")) as? CGFloat { n.size[env.axis == "row" ? "minWidth" : "minHeight"] = min }
      return [n]
    case "Divider":
      let n = TreeNode("view")
      if let c = hex(.separator, traits: traits) { n.style["background"] = c }
      n.size = env.axis == "row" ? ["width": CGFloat(1), "height": "fill"] : ["height": CGFloat(1), "width": "fill"]
      return [n]
    case "Color":
      let n = TreeNode("view")
      if let c = hexOf(value as? Color) { n.style["background"] = c }
      n.size = ["width": "fill", "height": "fill"]
      return [n]
    case "_ShapeView":
      let n = TreeNode("view")
      n.size = ["width": "fill", "height": "fill"]
      if let shape = child(value, "shape") {
        if name(shape).base == "_StrokedShape" { stroke(n, shape, style: child(value, "style")) }
        else { if let c = hexOf(child(value, "style") as? Color) { n.style["background"] = c } else { n.miss("shape fill") }; radius(n, shape) }
      }
      return [n]
    case "Button":
      let n = TreeNode("button")
      n.direction = "row"; n.justify = "center"; n.align = "center"
      var inner = env; inner.axis = "row"
      n.children = child(value, "label").map { read($0, inner) } ?? []
      return [n]
    default:
      if SwiftUINames.shapes.contains(base) {
        let n = TreeNode("view")
        n.size = ["width": "fill", "height": "fill"]
        if let c = hexOf(env.color) ?? hex(.label, traits: traits) { n.style["background"] = c }
        radius(n, value)
        return [n]
      }
      if SwiftUINames.inputs.contains(base) {
        let n = TreeNode("input")
        if let label = child(value, "label") { n.label = read(label, env).first?.text }
        return [n]
      }
      if SwiftUINames.controls.contains(base) {
        let n = TreeNode("image")
        n.miss(base)
        if let label = child(value, "label") { n.label = read(label, env).first?.text }
        return [n]
      }
      return [opaque(base)]
    }
  }

  /// One of the app's own views: its body, unless reading it would run the app's own machinery.
  private func own(_ value: Any, _ type: String, _ env: Env) -> [TreeNode] {
    let stored = Mirror(reflecting: value).children.map { ($0.label ?? "", $0.value) }
    let wrappers = stored.map { String(reflecting: Swift.type(of: $0.1)) }
    // Reading these outside SwiftUI's own update stops the app (an object that is not in the environment) or runs
    // the app's own code again (a new state object, a fetch).
    var unsafe = wrappers.contains { w in ["EnvironmentObject", "StateObject", "ObservedObject", "FetchRequest", "SwiftData.Query"].contains { w.contains($0) } }
    // `@Environment(Model.self)`: an observable object looked up by its type. A plain value (`\.theme`) has a default.
    for (_, v) in stored where String(reflecting: Swift.type(of: v)).hasPrefix("SwiftUI.Environment<") {
      if let key = path(v, "content", "keyPath") as? AnyKeyPath, Swift.type(of: key).valueType is AnyClass { unsafe = true }
    }
    guard !unsafe, !(value is any UIViewRepresentable), !(value is any UIViewControllerRepresentable), let view = value as? any View else {
      return [opaque(type, component: type)]
    }
    func body<V: View>(_ v: V) -> Any { v.body }
    let nodes = read(body(view), env)
    if let first = nodes.first, first.componentName == nil {
      first.componentName = type
      for (label, v) in stored where !label.hasPrefix("_") {
        switch v {
        case let s as String: first.componentProps[label] = s
        case let b as Bool: first.componentProps[label] = b
        case let i as Int: first.componentProps[label] = i
        case let d as Double: first.componentProps[label] = d
        case let f as CGFloat: first.componentProps[label] = f
        default: break
        }
      }
    }
    return nodes
  }

  private func stack(_ value: Any, _ type: String, _ env: Env) -> TreeNode {
    guard let layout = path(value, "_tree", "root"), let content = path(value, "_tree", "content") else { return opaque(type) }
    let n = TreeNode("view")
    let row = type.hasSuffix("HStack")
    n.direction = row ? "row" : "column"
    var inner = env; inner.axis = n.direction
    n.children = read(content, inner)
    if type == "ZStack" {
      for c in n.children.dropFirst() { c.position = ["top": 0, "left": 0] }
      if let a = child(layout, "alignment") as? Alignment, a != .topLeading, n.children.count > 1 { n.miss("ZStack alignment") }
      return n
    }
    if let spacing = unwrap(child(layout, "spacing")) as? CGFloat { n.gap = spacing } else if n.children.count > 1 {
      // The system picks the space between two views when none is given; 8 pt is its usual choice.
      n.gap = 8
      n.inferred.insert("layout")
    }
    // A stack takes all the room along an axis when something inside it can: a Spacer or a filling child along its
    // own axis, any filling child across it.
    let main = row ? "width" : "height", cross = row ? "height" : "width"
    if n.children.contains(where: { $0.position == nil && ($0.size[main] as? String) == "fill" }) { n.size[main] = "fill" }
    if n.children.contains(where: { $0.position == nil && ($0.size[cross] as? String) == "fill" }) { n.size[cross] = "fill" }
    let alignment = child(layout, "alignment")
    if let h = alignment as? HorizontalAlignment {
      n.align = h == .center ? "center" : h == .trailing ? (env.rtl ? "start" : "end") : h == .leading ? (env.rtl ? "end" : "start") : "start"
    } else if let v = alignment as? VerticalAlignment {
      n.align = v == .center ? "center" : v == .bottom ? "end" : v == .top ? "start" : "baseline"
    }
    return n
  }

  // MARK: modifiers

  private func modified(_ content: Any, _ modifier: Any, _ env: Env) -> [TreeNode] {
    let (_, base) = name(modifier)
    var inner = env
    // What a modifier hands down has to be known before the content is read.
    if base == "_EnvironmentKeyWritingModifier", let v = child(modifier, "value") {
      if let f = unwrap(v) as? Font { inner.font = f }
      else if let c = unwrap(v) as? Color { inner.color = c }
      else if let a = v as? TextAlignment { inner.align = a == .center ? "center" : a == .trailing ? "right" : nil }
      else if let d = v as? LayoutDirection { inner.rtl = d == .rightToLeft }
      else if let w = unwrap(v) as? Font.Weight { inner.weight = weight(w) }
    }
    if base == "_ForegroundStyleModifier", let c = child(modifier, "style") as? Color { inner.color = c }
    let nodes = read(content, inner)
    let rtl = inner.rtl

    for n in nodes {
      switch base {
      case "_PaddingLayout":
        let edges = (child(modifier, "edges") as? Edge.Set) ?? .all
        var all: CGFloat = 16
        var insets = unwrap(child(modifier, "insets")) as? EdgeInsets
        if insets == nil { n.inferred.insert("layout") } else { all = 0 }
        if insets == nil { insets = EdgeInsets(top: all, leading: all, bottom: all, trailing: all) }
        let i = insets!
        let p: [CGFloat] = [
          edges.contains(.top) ? i.top : 0, edges.contains(rtl ? .leading : .trailing) ? (rtl ? i.leading : i.trailing) : 0,
          edges.contains(.bottom) ? i.bottom : 0, edges.contains(rtl ? .trailing : .leading) ? (rtl ? i.trailing : i.leading) : 0,
        ]
        // Padding added after something was drawn sits outside the drawing.
        if n.style.isEmpty { n.addPadding(p) } else { n.addMargin(p) }
      case "_BackgroundStyleModifier":
        if let c = hexOf(child(modifier, "style") as? Color) { n.style["background"] = c } else { n.miss("background") }
      case "_BackgroundModifier":
        if let bg = child(modifier, "background"), let c = hexOf(bg as? Color) { n.style["background"] = c }
        else if let bg = child(modifier, "background"), name(bg).base == "_ShapeView", let shape = child(bg, "shape"), let c = hexOf(child(bg, "style") as? Color) {
          n.style["background"] = c
          radius(n, shape)
        } else { n.miss("background") }
      case "_ClipEffect":
        if let shape = child(modifier, "shape") { radius(n, shape) }
      case "_OverlayModifier":
        if let o = child(modifier, "overlay"), name(o).base == "_ShapeView", let shape = child(o, "shape"), name(shape).base == "_StrokedShape" {
          stroke(n, shape, style: child(o, "style"))
        } else { n.miss("overlay") }
      case "_FrameLayout":
        if let w = unwrap(child(modifier, "width")) as? CGFloat { n.size["width"] = w }
        if let h = unwrap(child(modifier, "height")) as? CGFloat { n.size["height"] = h }
      case "_FlexFrameLayout":
        for (key, axis) in [("Width", "width"), ("Height", "height")] {
          if let max = unwrap(child(modifier, "max" + key)) as? CGFloat { if max.isInfinite { n.size[axis] = "fill" } else { n.size["max" + key] = max } }
          if let min = unwrap(child(modifier, "min" + key)) as? CGFloat, min > 0, min.isFinite { n.size["min" + key] = min }
        }
      case "_OpacityEffect":
        if let o = child(modifier, "opacity") as? Double, o < 1 { n.style["opacity"] = CGFloat(o) }
      case "_ShadowEffect":
        if let c = hexOf(child(modifier, "color") as? Color), let r = child(modifier, "radius") as? CGFloat, let o = child(modifier, "offset") as? CGSize {
          n.style["shadow"] = ["x": o.width, "y": o.height, "blur": r, "color": c] as [String: Any]
        } else { n.miss("shadow") }
      case "AccessibilityAttachmentModifier":
        if let id = path(modifier, "storage", "value", "properties", "identifier").flatMap(unwrap).flatMap({ child($0, "rawValue") }) as? String, n.id == nil { n.id = id }
      case "PrimitiveButtonStyleContainerModifier", "ButtonStyleContainerModifier":
        n.miss(child(modifier, "style").map { name($0).base } ?? "button style")
      case "_EnvironmentKeyWritingModifier", "_ForegroundStyleModifier":
        break
      default:
        if SwiftUINames.pressable.contains(base) { if n.type == "view" { n.type = "button" } }
        else if !SwiftUINames.quiet.contains(base) {
          var short = base
          for affix in ["Modifier", "Effect", "Layout"] where short.hasSuffix(affix) && short.count > affix.count { short.removeLast(affix.count) }
          n.miss(short.hasPrefix("_") ? String(short.dropFirst()) : short)
        }
      }
    }
    return nodes
  }

  /// The corner radius a shape gives the node it clips or fills.
  private func radius(_ n: TreeNode, _ shape: Any) {
    switch name(shape).base {
    case "Rectangle", "_Inset": break
    case "RoundedRectangle":
      if let size = child(shape, "cornerSize") as? CGSize, size.width > 0 { n.style["radius"] = size.width }
    case "Capsule", "Circle", "Ellipse":
      // Half the shorter side: the format has no "fully round", so a radius no box will exceed.
      if let h = n.size["height"] as? CGFloat { n.style["radius"] = h / 2 } else { n.style["radius"] = CGFloat(999) }
    default: n.miss("shape")
    }
  }

  private func stroke(_ n: TreeNode, _ stroked: Any, style: Any?) {
    guard let width = path(stroked, "style", "lineWidth") as? CGFloat, let c = hexOf(style as? Color) else { n.miss("stroke"); return }
    n.style["borderWidth"] = width
    n.style["borderColor"] = c
    if let shape = child(stroked, "shape") { radius(n, shape) }
    n.borderInside()
  }

  // MARK: text

  private func text(_ value: Any, _ env: Env) -> TreeNode {
    let n = TreeNode("text")
    if let storage = child(value, "storage") {
      if let s = child(storage, "verbatim") as? String { n.text = s }
      else if let any = child(storage, "anyTextStorage"), let key = path(any, "key", "key") as? String {
        let bundle = (unwrap(child(any, "bundle")) as? Bundle) ?? .main
        let localized = bundle.localizedString(forKey: key, value: key, table: unwrap(child(any, "table")) as? String)
        let arguments = (path(any, "key", "arguments").map { Mirror(reflecting: $0).children.map(\.value) } ?? [])
          .compactMap { arg in path(arg, "storage", "value").flatMap { Mirror(reflecting: $0).children.first?.value as? CVarArg } }
        n.text = arguments.isEmpty ? localized : String(format: localized, arguments: arguments)
      } else { n.text = ""; n.inferred.insert("font") }
    }
    var font = env.font
    var weightOverride = env.weight
    var color = env.color
    for m in (child(value, "modifiers").map { Mirror(reflecting: $0).children.map(\.value) } ?? []) {
      guard let (label, payload) = Mirror(reflecting: m).children.first.map({ ($0.label ?? "", $0.value) }) else { continue }
      switch label {
      case "font": if let f = unwrap(payload) as? Font { font = f }
      case "color": if let c = unwrap(payload) as? Color { color = c }
      case "weight": if let w = unwrap(payload) as? Font.Weight { weightOverride = weight(w) }
      case "kerning", "tracking": if let k = payload as? CGFloat, k != 0 { n.font["letterSpacing"] = k }
      case "anyTextModifier":
        let kind = name(payload).base
        if kind.contains("Underline") { n.font["decoration"] = "underline" }
        else if kind.contains("Strikethrough") { n.font["decoration"] = "line-through" }
        else { n.miss(kind) }
      default: n.miss("text " + label)
      }
    }
    let (size, w, family) = resolve(font, n)
    n.font["size"] = size
    n.font["weight"] = weightOverride ?? w
    if let family { n.font["family"] = family }
    if let a = env.align { n.font["align"] = a }
    if let c = hexOf(color) ?? hex(.label, traits: traits) { n.font["color"] = c }
    return n
  }

  /// size, weight, family. A text without a font is the body style.
  private func resolve(_ font: Font?, _ n: TreeNode) -> (CGFloat, Int, String?) {
    guard let font, let provider = path(font, "provider", "base") else { return (17, 400, nil) }
    switch name(provider).base {
    case "SystemProvider":
      let size = (child(provider, "size") as? CGFloat) ?? 17
      return (size, (unwrap(child(provider, "weight")) as? Font.Weight).map(weight) ?? 400, nil)
    case "TextStyleProvider":
      let style = child(provider, "style").map { String(describing: $0) } ?? "body"
      let known = SwiftUINames.textStyles[style] ?? (17, 400)
      return (CGFloat(known.size), (unwrap(child(provider, "weight")) as? Font.Weight).map(weight) ?? known.weight, nil)
    case "NamedProvider":
      return ((child(provider, "size") as? CGFloat) ?? 17, 400, child(provider, "name") as? String)
    default:
      // A font built from another one (`.body.weight(.bold)`, `.italic()`): the font underneath, then what was changed.
      if let inner = child(provider, "base") as? Font {
        var (size, w, family) = resolve(inner, n)
        if let changed = child(provider, "modifier").flatMap({ child($0, "size") }) as? CGFloat { size = changed }
        if let changed = (child(provider, "modifier").flatMap { unwrap(child($0, "weight")) }) as? Font.Weight { w = weight(changed) }
        return (size, w, family)
      }
      n.inferred.insert("font")
      return (17, 400, nil)
    }
  }

  private func weight(_ w: Font.Weight) -> Int {
    let scale: [(Font.Weight, Int)] = [(.ultraLight, 100), (.thin, 200), (.light, 300), (.regular, 400), (.medium, 500), (.semibold, 600), (.bold, 700), (.heavy, 800), (.black, 900)]
    return scale.first { $0.0 == w }?.1 ?? 400
  }
}
#endif
