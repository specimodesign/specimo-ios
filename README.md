# Specimo shipped parity for iOS (SwiftUI)

## Install

In Xcode: **File → Add Package Dependencies…** → `https://github.com/specimodesign/specimo-ios`. Add **SpecimoScreens** to your app target and **SpecimoSnapshot** to your UI test target. Or in `Package.swift`:

```swift
.package(url: "https://github.com/specimodesign/specimo-ios", from: "0.3.0")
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

## Tell Specimo which component this is

When a view is one of your design-system components, say so. Imports then place a real component instance (with its
variant) and not loose markup, and shipped-parity checks know which component to compare with.

```swift
// SwiftUI
PrimaryButton("Pay").specimoComponent("button", variant: "primary", id: "submit")

// UIKit
payButton.setSpecimoComponent("button", variant: "primary", id: "submit")
```

Both set the accessibility identifier to `submit@button:primary` (`id@component:variant`; the variant and the id are
optional). Keys are the component and variant keys in Specimo: lowercase letters, digits and dashes. Changing an
identifier can break your own UI tests that look the view up by it, so pass the id they use as `id` and match on the
part before `@`, or use the file below.

If you would rather not touch the app's ids, map the ids it already has in `specimo.components.json` at the root of
the repo. The CLI reads it on every import:

```json
{ "version": 1, "ids": { "login-submit": "button:primary", "*-card": "card" } }
```

An exact id wins over a pattern, and the longer pattern over the shorter. The same file can say where each component
lives in code (`"code"`), which `specimo import mappings` proposes for review. See
[Import](https://specimo.design/docs/import).
