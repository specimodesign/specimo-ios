#if canImport(UIKit)
import UIKit

/// E15 phase 2: a UIKit screen as its code declares it, read from the view hierarchy. Stack views give their axis,
/// spacing, alignment, distribution and margins; any other container is estimated from where its subviews are, and
/// says so. Frames are relative to `root`.
func readUIKitTree(_ root: UIView) -> TreeNode {
  let top = UIKitReader(root: root).read(root) ?? TreeNode("view")
  top.size = ["width": "fill", "height": "fill"]
  top.margin = nil
  return top.collapse()
}

private struct UIKitReader {
  let root: UIView

  func read(_ v: UIView) -> TreeNode? {
    guard !v.isHidden, v.alpha > 0, v.bounds.width > 0 || v.bounds.height > 0 else { return nil }
    let traits = v.traitCollection
    let rtl = v.effectiveUserInterfaceLayoutDirection == .rightToLeft
    let node = TreeNode(typeOf(v))
    node.frame = v.convert(v.bounds, to: root)
    if let id = v.accessibilityIdentifier, !id.isEmpty { node.id = id }
    let cls: AnyClass = type(of: v)
    let home = Bundle(for: cls).bundlePath
    if !home.contains("/System/Library/") && !home.contains("/usr/lib") { node.componentName = String(describing: cls) }

    switch v {
    case let l as UILabel:
      node.text = l.text ?? l.attributedText?.string ?? ""
      font(node, l.font, color: l.textColor, alignment: l.textAlignment, attributed: l.attributedText, rtl: rtl, traits: traits)
    case let f as UITextField:
      if let t = f.text, !t.isEmpty { node.text = t }
      if let p = f.placeholder ?? f.attributedPlaceholder?.string, !p.isEmpty { node.label = p }
      if let fnt = f.font { font(node, fnt, color: f.textColor, alignment: f.textAlignment, attributed: nil, rtl: rtl, traits: traits) }
      if f.borderStyle != .none { node.miss("text field border") }
    case let t as UITextView where t.isEditable:
      if !t.text.isEmpty { node.text = t.text }
      if let fnt = t.font { font(node, fnt, color: t.textColor, alignment: t.textAlignment, attributed: nil, rtl: rtl, traits: traits) }
    case let t as UITextView:
      node.text = t.text
      if let fnt = t.font { font(node, fnt, color: t.textColor, alignment: t.textAlignment, attributed: nil, rtl: rtl, traits: traits) }
    case let b as UIButton:
      button(node, b, rtl: rtl, traits: traits)
    default:
      if node.type == "image", !(v is UIImageView) { node.miss(String(describing: cls)) }
      // A view of the app's that draws itself: nothing in the hierarchy says what it shows.
      if node.type == "view", node.componentName != nil, v.method(for: #selector(UIView.draw(_:))) != UIView.instanceMethod(for: #selector(UIView.draw(_:))) {
        node.type = "image"
        node.miss("custom drawing")
      }
    }
    if let l = v.accessibilityLabel, !l.isEmpty, l != node.text, node.type != "text", node.type != "button" { node.label = l }

    size(node, v)
    style(node, v, traits: traits)
    if node.type == "view" || node.type == "scroll" {
      if let stack = v as? UIStackView { self.stack(node, stack, rtl: rtl) } else { container(node, v) }
    }
    node.borderInside()
    return node
  }

  private func typeOf(_ v: UIView) -> String {
    switch v {
    case is UILabel: return "text"
    case is UITextField: return "input"
    case let t as UITextView: return t.isEditable ? "input" : "text"
    case is UIButton: return "button"
    case is UIImageView: return "image"
    case is UISwitch, is UISlider, is UISegmentedControl, is UIStepper, is UIProgressView, is UIActivityIndicatorView, is UIPageControl, is UIDatePicker: return "image"
    case is UIScrollView: return "scroll"
    default: return "view"
    }
  }

  // MARK: layout

  private func stack(_ node: TreeNode, _ s: UIStackView, rtl: Bool) {
    let arranged = s.arrangedSubviews.compactMap { v in read(v).map { (v, $0) } }
    for v in s.subviews where !s.arrangedSubviews.contains(v) && !isPrivate(v) && !v.isHidden { _ = v; node.miss("stack subview") }
    node.children = arranged.map(\.1)
    let row = s.axis == .horizontal
    node.direction = row ? "row" : "column"
    if s.spacing == UIStackView.spacingUseDefault || s.spacing == UIStackView.spacingUseSystem {
      if case .flow(_, let gap) = layoutFromFrames(node.children.compactMap(\.frame)) { node.gap = gap }
      node.inferred.insert("layout")
    } else { node.gap = s.spacing }
    switch s.alignment {
    case .fill: node.align = "stretch"
    case .center: node.align = "center"
    case .leading: node.align = row || !rtl ? "start" : "end" // .top has the same raw value
    case .trailing: node.align = row || !rtl ? "end" : "start" // .bottom has the same raw value
    case .firstBaseline, .lastBaseline: node.align = "baseline"
    @unknown default: node.align = "start"
    }
    switch s.distribution {
    case .equalSpacing: node.justify = "space-between"
    case .equalCentering: node.justify = "space-around"
    case .fillEqually: for (_, c) in arranged { c.size["grow"] = 1; c.size[row ? "width" : "height"] = "fill" }
    default:
      // fill: the arranged view that was stretched beyond what it asks for takes the rest
      for (v, c) in arranged {
        let wants = v.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        let extra = row ? v.bounds.width - wants.width : v.bounds.height - wants.height
        if extra > 0.5, arranged.count > 1 { c.size["grow"] = 1; c.size[row ? "width" : "height"] = "fill" }
      }
    }
    if s.isLayoutMarginsRelativeArrangement {
      let m = s.directionalLayoutMargins
      var p: [CGFloat] = [m.top, rtl ? m.leading : m.trailing, m.bottom, rtl ? m.trailing : m.leading]
      // The margins a view reports can include the safe area; the snapshot is of the area inside it.
      if s.insetsLayoutMarginsFromSafeArea {
        let effective = s.layoutMargins, safe = s.safeAreaInsets
        let withSafe: [CGFloat] = [effective.top, effective.right, effective.bottom, effective.left]
        let insets: [CGFloat] = [safe.top, safe.right, safe.bottom, safe.left]
        for i in 0..<4 where insets[i] > 0 && p[i] > withSafe[i] - insets[i] + 0.5 { p[i] = max(0, p[i] - insets[i]) }
      }
      node.addPadding(p)
    }
    for (v, c) in arranged {
      let custom = s.customSpacing(after: v)
      if custom != UIStackView.spacingUseDefault, custom != UIStackView.spacingUseSystem, custom > node.gap {
        c.addMargin(row ? [0, rtl ? 0 : custom - node.gap, 0, rtl ? custom - node.gap : 0] : [0, 0, custom - node.gap, 0])
      }
    }
  }

  private func isPrivate(_ v: UIView) -> Bool { String(describing: type(of: v)).hasPrefix("_") }

  /// A container that is not a stack: its layout is judged from where its subviews are.
  private func container(_ node: TreeNode, _ v: UIView) {
    node.children = v.subviews.filter { !isPrivate($0) }.compactMap(read)
    guard !node.children.isEmpty, let own = node.frame else { return }
    node.inferred.insert("layout")
    let frames = node.children.compactMap(\.frame).map { $0.offsetBy(dx: -own.minX, dy: -own.minY) }
    switch layoutFromFrames(frames) {
    case .flow(let direction, let gap):
      node.direction = direction; node.gap = gap
      let left = frames.map(\.minX).min()!, right = own.width - frames.map(\.maxX).max()!
      let top = frames.map(\.minY).min()!, bottom = own.height - frames.map(\.maxY).max()!
      if direction == "column" {
        node.padding = [frames[0].minY, max(0, right), 0, max(0, left)]
        let inner = own.width - max(0, left) - max(0, right)
        if frames.allSatisfy({ abs($0.width - inner) < 0.5 }) { node.align = "stretch" } else {
          for (c, f) in zip(node.children, frames) where f.minX - left > 0.5 { c.addMargin([0, 0, 0, f.minX - left]) }
        }
      } else {
        node.padding = [max(0, top), 0, max(0, bottom), frames[0].minX]
        let inner = own.height - max(0, top) - max(0, bottom)
        if frames.allSatisfy({ abs($0.height - inner) < 0.5 }) { node.align = "stretch" } else {
          for (c, f) in zip(node.children, frames) where f.minY - top > 0.5 { c.addMargin([f.minY - top, 0, 0, 0]) }
        }
      }
    case .layered:
      for (c, f) in zip(node.children, frames).dropFirst() { c.position = ["top": f.minY, "left": f.minX]; c.margin = nil }
      if let f = frames.first, f.minX > 0.5 || f.minY > 0.5 { node.children[0].addMargin([f.minY, 0, 0, f.minX]) }
    }
  }

  // MARK: size and style

  private func size(_ node: TreeNode, _ v: UIView) {
    // Constraints the app wrote on the view itself; a stack view adds its own (identifier "UISV-…"), which are not the app's.
    for c in v.constraints where type(of: c) == NSLayoutConstraint.self && c.isActive && c.firstItem === v && c.secondItem == nil && !(c.identifier ?? "").hasPrefix("UISV") {
      let axis: String
      switch c.firstAttribute { case .width: axis = "Width"; case .height: axis = "Height"; default: continue }
      switch c.relation {
      case .equal: node.size[axis.lowercased()] = c.constant
      case .greaterThanOrEqual: node.size["min" + axis] = c.constant
      case .lessThanOrEqual: node.size["max" + axis] = c.constant
      @unknown default: break
      }
    }
  }

  private func style(_ node: TreeNode, _ v: UIView, traits: UITraitCollection) {
    if let bg = v.backgroundColor.flatMap({ hex($0, traits: traits) }) { node.style["background"] = bg }
    let layer = v.layer
    if layer.cornerRadius > 0 {
      let m = layer.maskedCorners, r = layer.cornerRadius
      if m == [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMaxXMaxYCorner, .layerMinXMaxYCorner] { node.style["radius"] = r }
      else { node.style["radius"] = [m.contains(.layerMinXMinYCorner) ? r : 0, m.contains(.layerMaxXMinYCorner) ? r : 0, m.contains(.layerMaxXMaxYCorner) ? r : 0, m.contains(.layerMinXMaxYCorner) ? r : 0] as [CGFloat] }
    }
    if layer.borderWidth > 0, let c = layer.borderColor.flatMap({ hex(UIColor(cgColor: $0), traits: traits) }) {
      node.style["borderWidth"] = layer.borderWidth
      node.style["borderColor"] = c
    }
    if v.alpha < 1 { node.style["opacity"] = v.alpha }
    if layer.shadowOpacity > 0, let c = layer.shadowColor {
      let color = UIColor(cgColor: c)
      if let h = hex(color.withAlphaComponent(color.cgColor.alpha * CGFloat(layer.shadowOpacity)), traits: traits) {
        node.style["shadow"] = ["x": layer.shadowOffset.width, "y": layer.shadowOffset.height, "blur": layer.shadowRadius, "color": h] as [String: Any]
      }
    }
    if !v.transform.isIdentity { node.miss("transform") }
    if (layer.sublayers ?? []).contains(where: { $0 is CAGradientLayer }) { node.miss("gradient") }
  }

  // MARK: buttons and type

  private func button(_ node: TreeNode, _ b: UIButton, rtl: Bool, traits: UITraitCollection) {
    let label = b.titleLabel
    let title = label?.text ?? b.configuration?.title ?? b.title(for: .normal)
    if let title, !title.isEmpty { node.text = title }
    if let label, title != nil {
      let attrs = (label.attributedText.flatMap { $0.length > 0 ? $0.attributes(at: 0, effectiveRange: nil) : nil }) ?? [:]
      font(node, (attrs[.font] as? UIFont) ?? label.font, color: (attrs[.foregroundColor] as? UIColor) ?? label.textColor, alignment: .natural, attributed: nil, rtl: rtl, traits: traits)
    }
    if let cfg = b.configuration?.updated(for: b) {
      let i = cfg.contentInsets
      node.padding = [i.top, rtl ? i.leading : i.trailing, i.bottom, rtl ? i.trailing : i.leading]
      let declared = cfg.background.backgroundColor ?? cfg.baseBackgroundColor
      let shown = declared.map { cfg.background.backgroundColorTransformer?($0) ?? $0 }
      if let bg = shown.flatMap({ hex($0, traits: traits) }) { node.style["background"] = bg }
      switch cfg.cornerStyle {
      case .capsule: node.style["radius"] = b.bounds.height / 2
      default: if cfg.background.cornerRadius > 0 { node.style["radius"] = cfg.background.cornerRadius }
      }
      if cfg.background.strokeWidth > 0, let c = cfg.background.strokeColor.flatMap({ hex($0, traits: traits) }) {
        node.style["borderWidth"] = cfg.background.strokeWidth
        node.style["borderColor"] = c
      }
      if cfg.image != nil { node.miss("button image") }
    } else {
      let i = b.contentEdgeInsets
      node.padding = [i.top, i.right, i.bottom, i.left]
      if b.image(for: .normal) != nil { node.miss("button image") }
    }
  }

  private func font(_ node: TreeNode, _ f: UIFont, color: UIColor?, alignment: NSTextAlignment, attributed: NSAttributedString?, rtl: Bool, traits: UITraitCollection) {
    node.font["size"] = f.pointSize
    node.font["weight"] = weight(of: f)
    if !f.familyName.hasPrefix(".") { node.font["family"] = f.familyName }
    switch alignment {
    case .center: node.font["align"] = "center"
    case .right: node.font["align"] = "right"
    case .justified: node.font["align"] = "justify"
    case .natural: if rtl { node.font["align"] = "right" }
    default: break
    }
    if let c = color.flatMap({ hex($0, traits: traits) }) { node.font["color"] = c }
    guard let attributed, attributed.length > 0 else { return }
    var range = NSRange()
    let attrs = attributed.attributes(at: 0, longestEffectiveRange: &range, in: NSRange(location: 0, length: attributed.length))
    guard range.length == attributed.length else { return }
    if let p = attrs[.paragraphStyle] as? NSParagraphStyle, p.minimumLineHeight > 0, p.minimumLineHeight == p.maximumLineHeight { node.font["lineHeight"] = p.minimumLineHeight }
    if let k = attrs[.kern] as? CGFloat, k != 0 { node.font["letterSpacing"] = k }
    if let u = attrs[.underlineStyle] as? Int, u != 0 { node.font["decoration"] = "underline" }
    else if let s = attrs[.strikethroughStyle] as? Int, s != 0 { node.font["decoration"] = "line-through" }
  }

  /// The font's weight on the 100–900 scale.
  private func weight(of f: UIFont) -> Int {
    let traits = f.fontDescriptor.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any]
    guard let w = traits?[.weight] as? CGFloat else { return f.fontDescriptor.symbolicTraits.contains(.traitBold) ? 700 : 400 }
    let scale: [(UIFont.Weight, Int)] = [(.ultraLight, 100), (.thin, 200), (.light, 300), (.regular, 400), (.medium, 500), (.semibold, 600), (.bold, 700), (.heavy, 800), (.black, 900)]
    return scale.min { abs($0.0.rawValue - w) < abs($1.0.rawValue - w) }!.1
  }
}
#endif
