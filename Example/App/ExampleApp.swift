import SwiftUI
import UIKit
import SpecimoScreens

/// The reference card built with UIKit, shown through SwiftUI as an app with UIKit screens would.
struct UIKitCardScreen: UIViewControllerRepresentable {
  func makeUIViewController(context: Context) -> UIViewController {
    let vc = UIViewController()
    vc.view = makeUIKitCard()
    return vc
  }
  func updateUIViewController(_ vc: UIViewController, context: Context) {}
}

/// About 4,000 nodes: the largest tree the snapshot format accepts.
struct BigScreen: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 2) {
        ForEach(0..<1300, id: \.self) { i in HStack(spacing: 4) { Text("Row \(i)"); Text("value \(i * 7)") } }
      }
    }
  }
}

@main
struct ExampleApp: App {
  var body: some Scene {
    WindowGroup {
      SpecimoScreenHost(screens: [
        "swiftui-card": { _ in AnyView(SwiftUICard()) },
        "uikit-card": { _ in AnyView(UIKitCardScreen()) },
        "list": { _ in AnyView(List { Text("One"); Text("Two") }) },
        "big": { _ in AnyView(BigScreen()) },
      ]) { Text("Specimo example").accessibilityIdentifier("home") }
    }
  }
}
