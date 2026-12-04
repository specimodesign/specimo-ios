#if canImport(UIKit)
import SwiftUI
import UIKit

// How the app hands the measured tree to the UI test, which runs in another process: as the values of a few
// invisible accessibility elements, `specimo-tree-<index>-<count>`, each holding a piece of the JSON. When there is
// no tree, one element `specimo-tree-none` holds the reason. SpecimoSnapshot (TreeCollector.swift) reads them back.

/// An accessibility value longer than 512 characters is cut off on its way to the UI test (measured on iOS 26.2).
let treeChunkLength = 500

/// The JSON as base64url text (no `+`, `/` or `=`), cut into pieces of at most 500 characters.
func encodeTreeChunks(_ json: Data) -> [String] {
  let text = json.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
  var chunks: [String] = []
  var start = text.startIndex
  while start < text.endIndex {
    let end = text.index(start, offsetBy: treeChunkLength, limitedBy: text.endIndex) ?? text.endIndex
    chunks.append(String(text[start..<end]))
    start = end
  }
  return chunks.isEmpty ? [""] : chunks
}

func treeChunkIdentifier(index: Int, count: Int) -> String { "specimo-tree-\(index)-\(count)" }

/// What the host found when it looked at the screen it shows.
enum PublishedTree: Equatable {
  case chunks([String])
  case missing(String)
}

/// The elements a UI test reads the tree from: 1 × 1 pt, clear, in the corner of the screen.
struct TreeElements: View {
  let tree: PublishedTree?
  var body: some View {
    ZStack(alignment: .topLeading) {
      switch tree {
      case .chunks(let chunks):
        ForEach(Array(chunks.enumerated()), id: \.offset) { i, chunk in
          Color.clear.frame(width: 1, height: 1).accessibilityElement()
            .accessibilityIdentifier(treeChunkIdentifier(index: i, count: chunks.count)).accessibilityValue(Text(verbatim: chunk))
        }
      case .missing(let reason):
        Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityIdentifier("specimo-tree-none").accessibilityValue(Text(verbatim: reason))
      case nil:
        EmptyView()
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .allowsHitTesting(false)
  }
}

/// A view of no size that tells the host which window the screen is in.
struct WindowProbe: UIViewRepresentable {
  final class ProbeView: UIView {}
  let found: (UIView) -> Void
  func makeUIView(context: Context) -> ProbeView {
    let v = ProbeView()
    v.isUserInteractionEnabled = false
    DispatchQueue.main.async { found(v) }
    return v
  }
  func updateUIView(_ uiView: ProbeView, context: Context) {}
}

/// The UIKit view a SwiftUI screen wraps (a view controller's or a view representable's), found in the window.
func hostedUIKitView(in window: UIView) -> UIView? {
  var queue = [window]
  while !queue.isEmpty {
    let v = queue.removeFirst()
    if String(describing: type(of: v)).contains("PlatformViewHost"), let inner = v.subviews.first, !(inner is WindowProbe.ProbeView) { return inner }
    queue.append(contentsOf: v.subviews)
  }
  return nil
}

/// Reads the screen the host shows and turns it into what gets published. Never throws: a screen that can't be read
/// is published as "no tree" with the reason.
func publishTree(of screen: Any, window: UIView?, dark: Bool, rtl: Bool) -> PublishedTree {
  let node: TreeNode
  if swiftUIScreenIsUIKit(screen) {
    guard let window, let root = hostedUIKitView(in: window) else { return .missing("the UIKit view was not found") }
    node = readUIKitTree(root)
  } else {
    node = readSwiftUITree(screen, traits: UITraitCollection(userInterfaceStyle: dark ? .dark : .light), rtl: rtl)
  }
  // A SwiftUI tree's root is the screen itself, which the reader makes: only what the app declared is judged.
  let judged = swiftUIScreenIsUIKit(screen) ? unreadableShare(node) : (node.children.map(unreadableShare).max() ?? 0)
  if judged > 0.5 { return .missing("unreadable") }
  guard let data = try? JSONSerialization.data(withJSONObject: node.json(), options: [.sortedKeys]) else { return .missing("the tree could not be written") }
  return .chunks(encodeTreeChunks(data))
}
#endif
