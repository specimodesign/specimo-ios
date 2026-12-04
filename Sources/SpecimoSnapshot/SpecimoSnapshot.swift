import XCTest
import UIKit

/// Captures a Specimo snapshot of one screen from a UI test (DSGN-215, ADR-025):
///
///     func testScreensMatchDesign() throws {
///       try SpecimoSnapshot.capture(XCUIApplication(), screen: "sign-in")
///       try SpecimoSnapshot.capture(XCUIApplication(), screen: "cart", state: "empty")
///     }
///
/// The app must show the screen through `SpecimoScreenHost`. Elements are read from the accessibility tree: give
/// important views `.accessibilityIdentifier("<id>")` (Specimo's SwiftUI export already does, with the design's ids).
/// Files go to `$SPECIMO_SNAPSHOTS_DIR` (set `TEST_RUNNER_SPECIMO_SNAPSHOTS_DIR` for `xcodebuild test`).
public enum SpecimoSnapshot {
  public enum Failure: Error, CustomStringConvertible {
    case screenNotShown(String)
    public var description: String {
      switch self { case .screenNotShown(let k): return "The app didn't show Specimo screen \"\(k)\": register it in SpecimoScreenHost" }
    }
  }

  @discardableResult
  public static func capture(_ app: XCUIApplication, screen: String, state: String = "default", dark: Bool = false, locale: String? = nil, timeout: TimeInterval = 10, directory: URL? = nil, tree: Bool = true) throws -> URL {
    app.launchArguments = ["-specimoScreen", screen, "-specimoState", state, "-AppleInterfaceStyle", dark ? "Dark" : "Light"]
    // DSGN-285: the app runs in this language and region, and the check compares with the design in the same locale.
    if let locale { app.launchArguments += ["-AppleLanguages", "(\(locale))", "-AppleLocale", locale.replacingOccurrences(of: "-", with: "_")] }
    app.launch()
    let root = app.descendants(matching: .any)["specimo-screen-root"]
    guard root.waitForExistence(timeout: timeout) else { throw Failure.screenNotShown(screen) }
    Thread.sleep(forTimeInterval: 0.5) // let animations and async content settle
    // The app publishes the screen's measured tree as accessibility values once it has laid out (SpecimoScreens 0.4+).
    let published = tree && app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", treeElementPrefix)).firstMatch.waitForExistence(timeout: 5)
    let area = root.frame

    var elements: [[String: Any]] = []
    let snap = try app.snapshot()
    var chunks: [(index: Int, count: Int, value: String)] = []
    var appReason: String?
    func walk(_ s: XCUIElementSnapshot) {
      let id = s.identifier
      if id.hasPrefix(treeElementPrefix) {
        // not an element of the screen: a piece of the tree the app handed over
        if let at = treeChunkIndex(of: id) { chunks.append((at.index, at.count, (s.value as? String) ?? "")) }
        else if id == noTreeIdentifier { appReason = s.value as? String }
        return
      }
      let role = role(of: s.elementType, value: s.value as? String)
      if id != "specimo-screen-root", (!id.isEmpty || role == "textbox" || role == "switch" || (role != nil && !(s.label.isEmpty && s.title.isEmpty))) {
        let f = s.frame
        var e: [String: Any] = ["role": role ?? NSNull(), "label": s.label, "frame": [f.minX - area.minX, f.minY - area.minY, f.width, f.height]]
        if !id.isEmpty { e["id"] = id }
        if role == nil || role == "text" { e["text"] = s.label }
        if let v = s.value as? String, !v.isEmpty { e["value"] = v }
        if let p = s.placeholderValue, !p.isEmpty { e["placeholder"] = p }
        if f.intersects(area) { elements.append(e) }
      }
      for c in s.children { walk(c) }
    }
    walk(snap)

    // 1× PNG of the content area (no status bar, no home indicator), same scale as the design render.
    let shot = XCUIScreen.main.screenshot().image
    let scale = shot.scale
    let fmt = UIGraphicsImageRendererFormat()
    fmt.scale = 1
    let png = UIGraphicsImageRenderer(size: area.size, format: fmt).pngData { _ in
      shot.draw(in: CGRect(x: -area.minX, y: -area.minY, width: shot.size.width, height: shot.size.height))
    }
    _ = scale

    let env = ProcessInfo.processInfo.environment["SPECIMO_SNAPSHOTS_DIR"]
    let dir = directory ?? (env.map { URL(fileURLWithPath: $0) } ?? URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("specimo-snapshots"))
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let base = "\(screen).\(state).\(dark ? "dark" : "light")\(locale.map { ".\($0)" } ?? "").ios"
    try png.write(to: dir.appendingPathComponent("\(base).png"))
    var measured: Any?
    var why = "turned off"
    if tree {
      if let data = decodeTreeChunks(chunks), let object = try? JSONSerialization.jsonObject(with: data), object is [String: Any] { measured = object }
      else { why = appReason ?? (chunks.isEmpty && !published ? "the app did not publish one (update SpecimoScreens)" : "incomplete: \(Set(chunks.map(\.index)).count) of \(chunks.first?.count ?? 0) pieces, \(chunks.map(\.value.count).reduce(0, +)) characters") }
    }
    if measured == nil { print("specimo: \(screen): no measured tree (\(why)); snapshot is estimated from frames") }
    var json: [String: Any] = ["format": measured == nil ? 1 : 2, "platform": "ios", "screen": screen, "state": state, "theme": dark ? "dark" : "light", "width": area.width, "height": area.height, "image": "\(base).png", "elements": elements]
    if let locale { json["locale"] = locale }
    if let measured { json["tree"] = measured }
    let file = dir.appendingPathComponent("\(base).specimo.json")
    try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]).write(to: file)
    app.terminate()
    return file
  }

  /// React Native reports checkboxes and radios as "Other" with the role in the value ("checkbox, checked").
  static func role(of t: XCUIElement.ElementType, value: String? = nil) -> String? {
    if t == .other, let v = value?.lowercased() {
      if v.hasPrefix("checkbox") { return "checkbox" }
      if v.hasPrefix("radio") { return "radio" }
    }
    switch t {
    case .button: return "button"
    case .link: return "link"
    case .image, .icon: return "image"
    case .textField, .secureTextField, .searchField, .textView: return "textbox"
    case .staticText: return "text"
    case .switch, .toggle: return "switch"
    default: return nil
    }
  }
}
