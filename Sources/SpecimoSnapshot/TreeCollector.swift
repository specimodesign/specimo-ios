import Foundation

// The UI test's side of TreeTransport.swift (in SpecimoScreens; the two products do not depend on each other, and a
// test checks they agree): the tree arrives as the values of accessibility elements `specimo-tree-<index>-<count>`.

let treeElementPrefix = "specimo-tree-"
let noTreeIdentifier = "specimo-tree-none"

func treeChunkIndex(of identifier: String) -> (index: Int, count: Int)? {
  guard identifier.hasPrefix(treeElementPrefix) else { return nil }
  let parts = identifier.dropFirst(treeElementPrefix.count).split(separator: "-")
  guard parts.count == 2, let i = Int(parts[0]), let n = Int(parts[1]), n > 0, i >= 0, i < n else { return nil }
  return (i, n)
}

/// The JSON the chunks spell, or nil when one is missing, two reports are mixed, or the text is not base64url.
/// The same piece found twice (the accessibility tree can list an element more than once) is fine.
func decodeTreeChunks(_ values: [(index: Int, count: Int, value: String)]) -> Data? {
  guard let count = values.first?.count, values.allSatisfy({ $0.count == count }) else { return nil }
  var parts = [String?](repeating: nil, count: count)
  for v in values {
    guard v.index >= 0, v.index < count, parts[v.index] == nil || parts[v.index] == v.value else { return nil }
    parts[v.index] = v.value
  }
  guard parts.allSatisfy({ $0 != nil }) else { return nil }
  var text = parts.compactMap { $0 }.joined().replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
  guard text.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "+" || $0 == "/") }) else { return nil }
  while text.count % 4 != 0 { text.append("=") }
  return Data(base64Encoded: text)
}
