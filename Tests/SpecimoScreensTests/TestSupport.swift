import XCTest
@testable import SpecimoScreens

/// JSON with sorted keys, so two trees can be compared as text.
func canon(_ value: Any) -> String {
  let data = try! JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed])
  return String(data: data, encoding: .utf8)!
}

/// The tree without `frame` (frames depend on font metrics; everything else is what the code set).
func withoutFrames(_ node: [String: Any]) -> [String: Any] {
  var out = node
  out["frame"] = nil
  if let kids = node["children"] as? [[String: Any]] { out["children"] = kids.map(withoutFrames) }
  return out
}

func fixture(_ name: String) -> [String: Any] {
  let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures")!
  return try! JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
}

extension Dictionary where Key == String, Value == Any {
  func child(_ path: Int...) -> [String: Any] { path.reduce(self) { ($0["children"] as! [[String: Any]])[$1] } }
  func find(id: String) -> [String: Any]? {
    if self["id"] as? String == id { return self }
    for c in (self["children"] as? [[String: Any]]) ?? [] { if let hit = c.find(id: id) { return hit } }
    return nil
  }
}
