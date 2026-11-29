# Specimo shipped parity for iOS (SwiftUI)

## Install

In Xcode: **File → Add Package Dependencies…** → `https://github.com/specimodesign/specimo-ios`. Add **SpecimoScreens** to your app target and **SpecimoSnapshot** to your UI test target. Or in `Package.swift`:

```swift
.package(url: "https://github.com/specimodesign/specimo-ios", from: "0.1.0")
```

Docs: https://specimo.design/docs/shipped-parity

Compares the screens your iOS app renders with the approved designs in Specimo. Two small Swift products:

- **SpecimoScreens** (add to the app target, debug builds): `SpecimoScreenHost` shows one screen when a UI test launches
  the app with `-specimoScreen <key>`.
- **SpecimoSnapshot** (add to the UI test target): launches the app on that screen, reads the accessibility tree (ids,
  roles, labels, frames in points) and a 1× screenshot of the content area, and writes a snapshot.

```swift
// App
WindowGroup {
  #if DEBUG
  SpecimoScreenHost(screens: [
    "sign-in": { _ in AnyView(SignInView()) },
    "cart": { state in AnyView(CartView(cart: state == "empty" ? .empty : .fixture)) },
  ]) { ContentView() }
  #else
  ContentView()
  #endif
}

// UI test
func testScreensMatchDesign() throws {
  try SpecimoSnapshot.capture(XCUIApplication(), screen: "sign-in")
  try SpecimoSnapshot.capture(XCUIApplication(), screen: "cart", state: "empty")
}
```

```bash
TEST_RUNNER_SPECIMO_SNAPSHOTS_DIR=$PWD/specimo-snapshots xcodebuild test -scheme YourApp -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
npx @specimo/check --native ios --snapshots specimo-snapshots
```

Give important views `.accessibilityIdentifier("<id>")`: Specimo's SwiftUI export already does, with the design's ids.
Why a UI test and not a unit test: inside a SwiftUI `ScrollView`, the accessibility tree is only built for the
accessibility system that UI tests use (calibration, ADR-025).
