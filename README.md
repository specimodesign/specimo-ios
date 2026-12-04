# Specimo for iOS (SwiftUI and UIKit)

Captures the screens your iOS app renders, to compare them with the approved designs in Specimo (shipped parity) and to
bring an existing app's screens into Specimo (import). Two small Swift products:

- **SpecimoScreens** (add to the app target, debug builds): `SpecimoScreenHost` shows one screen when a UI test launches
  the app with `-specimoScreen <key>`.
- **SpecimoSnapshot** (add to the UI test target): launches the app on that screen, reads the accessibility tree (ids,
  roles, labels, frames in points) and a 1× screenshot of the content area, and writes a snapshot.

Since 0.4.0 the snapshot also carries the screen's measured tree: `SpecimoScreenHost` reads the screen it shows, as your
code declares it, and hands it to the UI test. Imports then use those values and not ones estimated from frames.

## Install

Swift Package Manager: **File → Add Package Dependencies…** → `https://github.com/specimodesign/specimo-ios` (from
`0.1.0`), then add `SpecimoScreens` to the app target and `SpecimoSnapshot` to the UI test target. Or in `Package.swift`:

```swift
.package(url: "https://github.com/specimodesign/specimo-ios", from: "0.4.0")
```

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
## The measured tree

Nothing to set up: update the package in the app and the UI test target.

- **SwiftUI:** stacks with their spacing and alignment, padding, frames, backgrounds, clip shapes, stroked overlays and
  borders, shadows, opacity, text with its font and colour (also when set on a container), buttons, text fields, and
  your own views by name with their string, number and boolean properties.
- **UIKit** (a view or view controller shown through `UIViewRepresentable` / `UIViewControllerRepresentable`): stack
  views (axis, spacing, alignment, distribution, margins without the safe area), backgrounds, corner radius, borders,
  shadows, labels, buttons (configuration and older style), text fields, constant width and height constraints, and
  your own view classes by name.

What stays estimated, and says so in the import output:

- SwiftUI `List`, `Form`, navigation and tab containers, grids and `GeometryReader`; views with an
  `@EnvironmentObject`, `@StateObject` or `@ObservedObject` (their `body` is not run); screens that mix UIKit and SwiftUI.
- SwiftUI trees carry no positions, so pictures arrive as placeholders and a stack without a spacing gets 8 pt.
- UIKit containers laid out with constraints only: direction, spacing and padding come from where the views are.
- Gradients, transforms, views that draw themselves and system controls (switch, slider…) are counted by name.
- When more than half of a screen could not be read, the snapshot has no tree and the test prints one line saying so.

How it travels: the UI test runs in another process, so the app shows the tree as the values of a few invisible
accessibility elements (`specimo-tree-…`, 1 × 1 pt, clear) while a Specimo screen is on. They are never written to the
snapshot's elements. Opt out with `SpecimoScreenHost(screens:, measuredTree: false)` or
`SpecimoSnapshot.capture(…, tree: false)`. A screen with thousands of elements takes about half a minute to capture.

The SwiftUI reader looks at your view values with `Mirror` and knows SwiftUI's internal type names for the list above
(checked on iOS 26.2). On a system where a name differs, that view is estimated; nothing fails, and no private API is
called.

Tests: `xcodebuild test -scheme SpecimoSnapshot-Package -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`, and
the example app in `Example/` (`xcodegen generate`, then test the `SpecimoExample` scheme) for the app-to-test path.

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

