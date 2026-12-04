// swift-tools-version:5.9
// Specimo shipped parity for iOS (DSGN-215, ADR-025).
//  - SpecimoScreens (add to the app, debug builds): shows one screen when the UI test launches it with -specimoScreen.
//  - SpecimoSnapshot (add to the UI test target): launches the app on that screen, reads the accessibility tree and a
//    1× screenshot, and writes the snapshot `specimo check --native ios` compares with the approved design.
import PackageDescription

let package = Package(
  name: "SpecimoSnapshot",
  platforms: [.iOS(.v15)],
  products: [
    .library(name: "SpecimoScreens", targets: ["SpecimoScreens"]),
    .library(name: "SpecimoSnapshot", targets: ["SpecimoSnapshot"]),
  ],
  targets: [
    .target(name: "SpecimoScreens"),
    .target(name: "SpecimoSnapshot", linkerSettings: [.linkedFramework("XCTest")]),
    .testTarget(name: "SpecimoScreensTests", dependencies: ["SpecimoScreens", "SpecimoSnapshot"], resources: [.copy("Fixtures")]),
  ]
)
