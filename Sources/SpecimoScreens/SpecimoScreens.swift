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
  let content: () -> Content
  public init(screens: [String: Screen], @ViewBuilder content: @escaping () -> Content) {
    self.screens = screens
    self.content = content
  }

  private static func arg(_ name: String) -> String? {
    let a = ProcessInfo.processInfo.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
  }

  public var body: some View {
    if let key = Self.arg("-specimoScreen") {
      if let screen = screens[key] {
        screen(Self.arg("-specimoState") ?? "default")
          // The content area (inside the safe area) the snapshot crops to.
          .background(Color.clear.accessibilityElement().accessibilityIdentifier("specimo-screen-root"))
      } else {
        Text("Specimo: no screen \"\(key)\" registered in SpecimoScreenHost").accessibilityIdentifier("specimo-screen-missing")
      }
    } else {
      content()
    }
  }
}
