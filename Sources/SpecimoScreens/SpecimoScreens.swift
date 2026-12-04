import SwiftUI

/// Shows one Specimo screen when a UI test launches the app with `-specimoScreen <key>` (and optionally
/// `-specimoState <state>`), otherwise your normal content. Use it in debug builds only:
///
///     WindowGroup {
///       #if DEBUG
///       SpecimoScreenHost(screens: [
///         "sign-in": { _ in AnyView(SignInView()) },
///         "cart": { state in AnyView(CartView(cart: state == "empty" ? .empty : .fixture)) },
///       ]) { ContentView() }
///       #else
///       ContentView()
///       #endif
///     }
public struct SpecimoScreenHost<Content: View>: View {
  public typealias Screen = (_ state: String) -> AnyView
  let screens: [String: Screen]
  let measuredTree: Bool
  let content: () -> Content
  /// `measuredTree`: also hand the screen's layout, colours and type, as the code declares them, to the UI test
  /// (imports then use those values and not ones estimated from frames). Pass `false` to leave it out.
  public init(screens: [String: Screen], measuredTree: Bool = true, @ViewBuilder content: @escaping () -> Content) {
    self.screens = screens
    self.measuredTree = measuredTree
    self.content = content
  }

  #if canImport(UIKit)
  @State private var published: PublishedTree?
  @State private var probe = ProbeBox()
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.layoutDirection) private var layoutDirection
  #endif

  private static func arg(_ name: String) -> String? {
    let a = ProcessInfo.processInfo.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
  }

  public var body: some View {
    if let key = Self.arg("-specimoScreen") {
      if let screen = screens[key] {
        shown(screen(Self.arg("-specimoState") ?? "default"))
      } else {
        Text("Specimo: no screen \"\(key)\" registered in SpecimoScreenHost").accessibilityIdentifier("specimo-screen-missing")
      }
    } else {
      content()
    }
  }
}

extension SpecimoScreenHost {
  @ViewBuilder
  private func shown(_ view: AnyView) -> some View {
    let marked = view
      // The content area (inside the safe area) the snapshot crops to.
      .background(Color.clear.accessibilityElement().accessibilityIdentifier("specimo-screen-root"))
    #if canImport(UIKit)
    if measuredTree {
      marked
        .background(TreeElements(tree: published))
        .background(WindowProbe { probe.view = $0 }.frame(width: 0, height: 0))
        .onAppear {
          // After the screen has laid out: one turn of the run loop is not enough for a UIKit view controller.
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            published = publishTree(of: view, window: probe.view?.window, dark: colorScheme == .dark, rtl: layoutDirection == .rightToLeft)
          }
        }
    } else {
      marked.background(TreeElements(tree: .missing("turned off in the app")))
    }
    #else
    marked
    #endif
  }
}

#if canImport(UIKit)
import UIKit
final class ProbeBox { weak var view: UIView? }
#endif

// MARK: - Component identity

/// The id that tells Specimo which design-system component (and variant) a view is: `"submit@button:primary"`.
///
/// Imports then place a real component instance, and shipped-parity checks know which component to compare with.
/// `component` and `variant` are Specimo keys: lowercase letters, digits and dashes. Anything else is a
/// programmer error and stops a debug build; a release build returns the plain `id`.
public func specimoId(_ component: String, variant: String? = nil, id: String? = nil) -> String {
  func isKey(_ s: String) -> Bool {
    guard let first = s.unicodeScalars.first, first != "-" else { return false }
    return s.unicodeScalars.allSatisfy { ($0 >= "a" && $0 <= "z") || ($0 >= "0" && $0 <= "9") || $0 == "-" }
  }
  guard isKey(component), variant.map(isKey) ?? true else {
    assertionFailure("specimoId: \"\(component)\"\(variant.map { ":\($0)" } ?? "") must use lowercase letters, digits and dashes")
    return id ?? ""
  }
  return "\(id ?? "")@\(component)\(variant.map { ":\($0)" } ?? "")"
}

extension View {
  /// Marks this view as a design-system component for Specimo. It sets the accessibility identifier, so pass the
  /// view's own id as `id` when UI tests or Specimo screens refer to it:
  ///
  ///     PrimaryButton("Pay").specimoComponent("button", variant: "primary", id: "submit")
  public func specimoComponent(_ component: String, variant: String? = nil, id: String? = nil) -> some View {
    accessibilityIdentifier(specimoId(component, variant: variant, id: id))
  }
}

#if canImport(UIKit)
import UIKit

extension UIView {
  /// Marks this view as a design-system component for Specimo (sets `accessibilityIdentifier`).
  ///
  ///     payButton.setSpecimoComponent("button", variant: "primary", id: "submit")
  public func setSpecimoComponent(_ component: String, variant: String? = nil, id: String? = nil) {
    accessibilityIdentifier = specimoId(component, variant: variant, id: id)
  }
}
#endif
