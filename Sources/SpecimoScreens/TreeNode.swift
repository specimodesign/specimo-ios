#if canImport(UIKit)
import UIKit

/// One node of a snapshot's measured tree (format 2): the screen as the code declares it. The readers (UIKit, SwiftUI)
/// fill these; `@specimo/check` validates and imports them. Numbers are points, colours #RRGGBB or #RRGGBBAA,
/// four-value lists are top, right, bottom, left. The same rules as the Android helper's TreeNode.kt.
final class TreeNode {
  var type: String
  var id: String?
  var text: String?
  var label: String?
  /// Relative to the screen.
  var frame: CGRect?
  var componentName: String?
  var componentProps: [String: Any] = [:]

  var direction = "column"
  var gap: CGFloat = 0
  var padding: [CGFloat] = [0, 0, 0, 0]
  var justify = "start"
  var align = "start"

  var style: [String: Any] = [:]
  var font: [String: Any] = [:]
  /// Only what is not "hug": width / height (`fill` or a number), grow, min and max sizes, self.
  var size: [String: Any] = [:]
  var margin: [CGFloat]?
  /// Present when the node is taken out of the flow and pinned to its parent.
  var position: [String: CGFloat]?

  /// What the reader saw and this format has no place for, by name.
  var untranslated: [String: Int] = [:]
  /// Groups (layout, style, font, size) the reader could not read.
  var inferred: Set<String> = []
  var children: [TreeNode] = []

  init(_ type: String) { self.type = type }

  func miss(_ name: String) { untranslated[name, default: 0] += 1 }
  func addPadding(_ p: [CGFloat]) { padding = zip(padding, p).map(+) }
  func addMargin(_ m: [CGFloat]) { margin = zip(margin ?? [0, 0, 0, 0], m).map(+) }
  var hasPadding: Bool { padding.contains { $0 != 0 } }

  func json() -> [String: Any] {
    var o: [String: Any] = ["type": type]
    if let id { o["id"] = id }
    if let text { o["text"] = text }
    if let label { o["label"] = label }
    if let frame { o["frame"] = [frame.minX, frame.minY, frame.width, frame.height].map(number) }
    if let componentName { o["component"] = ["name": componentName, "props": componentProps.mapValues(jsonValue)] as [String: Any] }
    if !children.isEmpty {
      o["layout"] = ["direction": direction, "gap": number(gap), "padding": padding.map(number), "justify": justify, "align": align] as [String: Any]
    } else if hasPadding {
      o["layout"] = ["padding": padding.map(number)]
    }
    for (name, group) in [("style", style), ("font", font), ("size", size)] where !group.isEmpty { o[name] = group.mapValues(jsonValue) }
    if let margin, margin.contains(where: { $0 != 0 }) { o["margin"] = margin.map(number) }
    if let position { o["position"] = position.mapValues(number) }
    if !untranslated.isEmpty { o["untranslated"] = untranslated }
    if !inferred.isEmpty { o["inferred"] = inferred.sorted() }
    if !children.isEmpty { o["children"] = children.map { $0.json() } }
    return o
  }

  private func jsonValue(_ v: Any) -> Any {
    switch v {
    case let n as CGFloat: return number(n)
    case let n as Double: return number(CGFloat(n))
    case let a as [CGFloat]: return a.map(number)
    case let d as [String: Any]: return d.mapValues(jsonValue)
    default: return v
    }
  }
}

/// Whole numbers are written without a fraction; others keep two decimals at most.
func number(_ v: CGFloat) -> Any {
  let r = (Double(v) * 100).rounded() / 100
  return r == r.rounded() ? Int(r) as Any : r as Any
}

/// #RRGGBB, or #RRGGBBAA when the colour is not opaque; nil for a fully clear colour. Dynamic colours are resolved
/// for the given appearance.
func hex(_ color: UIColor, traits: UITraitCollection) -> String? {
  var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
  guard color.resolvedColor(with: traits).getRed(&r, green: &g, blue: &b, alpha: &a), a > 0 else { return nil }
  func byte(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
  let rgb = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
  return a >= 1 ? rgb : rgb + String(format: "%02X", byte(a))
}

enum FrameLayoutGuess: Equatable {
  case flow(direction: String, gap: CGFloat)
  case layered
}

/// What a container's layout must be, judged from its children's frames (in order): one column or one row without
/// overlap, with the median space between neighbours as the gap; anything else is layered.
func layoutFromFrames(_ children: [CGRect]) -> FrameLayoutGuess {
  guard children.count > 1 else { return .flow(direction: "column", gap: 0) }
  func spaces(_ start: (CGRect) -> CGFloat, _ end: (CGRect) -> CGFloat) -> [CGFloat]? {
    var out: [CGFloat] = []
    for i in 1..<children.count {
      let space = start(children[i]) - end(children[i - 1])
      if space < -0.5 { return nil }
      out.append(max(0, space))
    }
    return out
  }
  func median(_ v: [CGFloat]) -> CGFloat {
    let s = v.sorted()
    let m = s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2
    return (m * 2).rounded() / 2
  }
  if let s = spaces(\.minY, \.maxY) { return .flow(direction: "column", gap: median(s)) }
  if let s = spaces(\.minX, \.maxX) { return .flow(direction: "row", gap: median(s)) }
  return .layered
}

extension TreeNode {
  private var bare: Bool { id == nil && componentName == nil && style.isEmpty && size.isEmpty && position == nil }

  /// Removes what a framework adds around the things a person designed: bare wrappers with one child, the row inside a
  /// button, and empty views that draw nothing and take no space of their own.
  @discardableResult
  func collapse() -> TreeNode {
    children = children.map { $0.collapse() }.compactMap { c in
      // nothing to show, nothing to hold open
      if c.type == "view", c.children.isEmpty, c.bare, c.text == nil, c.label == nil, c.untranslated.isEmpty { return nil }
      // a bare wrapper around one child (a button's inner row is handled below)
      if type != "button", c.type == "view", c.children.count == 1, c.bare, !c.inferred.contains("style") {
        let inner = c.children[0]
        inner.addMargin(c.padding)
        if let m = c.margin { inner.addMargin(m) }
        for (k, v) in c.untranslated { inner.untranslated[k, default: 0] += v }
        return inner
      }
      return c
    }
    // a button holding one row that holds its label
    if type == "button", children.count == 1 {
      let row = children[0]
      if row.type == "view", row.children.count == 1, row.children[0].type == "text", row.id == nil, row.style.isEmpty {
        direction = row.direction; gap = row.gap; justify = row.justify; align = row.align
        addPadding(row.padding)
        children = [row.children[0]]
      }
    }
    return self
  }

  /// UIKit and SwiftUI draw a border over the content: it takes no space. In the imported screen a border takes
  /// space, as on the web, so the border's width comes off the padding and the box stays the same size.
  func borderInside() {
    guard let w = style["borderWidth"] as? CGFloat else { return }
    padding = padding.map { max(0, $0 - w) }
  }
}

/// The share of containers whose layout could not be read (0 when the tree has no containers).
func unreadableShare(_ root: TreeNode) -> Double {
  var containers = 0, unreadable = 0
  func walk(_ n: TreeNode) {
    // A node nothing could be read of (a List, a view the reader may not open) is a container that was not read.
    if !n.children.isEmpty || n.inferred.count == 4 { containers += 1; if n.inferred.contains("layout") { unreadable += 1 } }
    n.children.forEach(walk)
  }
  walk(root)
  return containers == 0 ? 0 : Double(unreadable) / Double(containers)
}
#endif
