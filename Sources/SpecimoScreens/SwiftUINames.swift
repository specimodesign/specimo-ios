/// The SwiftUI type names the reader understands, as `String(reflecting:)` prints them without their generic
/// arguments. They are private to SwiftUI and can change with the OS: a name that is not here is never an error, the
/// view becomes one node marked as estimated. Seen on iOS 26.2 (reference card and a second screen, 2026-12-04);
/// `_VStackLayout`, `_HStackLayout`, `_PaddingLayout` and `_BackgroundStyleModifier` also on iOS 18.
enum SwiftUINames {
  /// Containers the reader does not open: their content is laid out by rules it cannot see.
  static let opaque: Set<String> = [
    "List", "Form", "NavigationStack", "NavigationView", "NavigationSplitView", "TabView", "Grid", "GeometryReader",
    "LazyVGrid", "LazyHGrid", "Table", "Menu", "DisclosureGroup", "ViewThatFits", "Canvas", "TimelineView",
  ]
  /// Controls without a place in the format: shown as a picture, counted by name.
  static let controls: Set<String> = ["Toggle", "Slider", "Picker", "Stepper", "ProgressView", "DatePicker", "ColorPicker", "Gauge", "Link", "Label"]
  static let inputs: Set<String> = ["TextField", "SecureField", "TextEditor"]
  static let shapes: Set<String> = ["Rectangle", "RoundedRectangle", "Circle", "Capsule", "Ellipse", "UnevenRoundedRectangle", "ContainerRelativeShape"]
  /// Modifiers that draw nothing and move nothing: read through without a word.
  static let quiet: Set<String> = [
    "_AppearanceActionModifier", "_TaskModifier", "_IdentifiedModifier", "_TraitWritingModifier", "_PreferenceWritingModifier",
    "_PreferenceActionModifier", "_PreferenceTransformModifier", "_EnvironmentKeyWritingModifier", "_EnvironmentKeyTransformModifier",
    "_SafeAreaIgnoringLayout", "_SafeAreaRegionsIgnoringLayout", "TransactionalPreferenceTransformModifier", "_ValueActionModifier",
    "_ContentShapeModifier", "_ContentShapeKindModifier", "_AllowsHitTestingModifier", "_FocusableModifier", "AccessibilityAttachmentModifier",
    "_AnimationModifier", "_TransactionModifier", "_ZIndexTraitKey", "_FixedSizeLayout", "_LayoutPriorityLayout", "_OnChangeModifier",
    "_DefaultForegroundStyleModifier", "_AlignmentWritingModifier", "_TagTraitWritingModifier", "_ObservedModifier",
    "_EnvironmentBackgroundStyleModifier", "HoverEffectModifier", "_InteractiveDismissDisabledModifier",
  ]
  /// Gestures on a view make it something a person can press.
  static let pressable: Set<String> = ["AddGestureModifier", "SimultaneousGestureModifier", "HighPriorityGestureModifier"]
  /// Sizes of the built-in text styles at the default size category, and the weight a style carries.
  static let textStyles: [String: (size: Int, weight: Int)] = [
    "largeTitle": (34, 400), "title": (28, 400), "title2": (22, 400), "title3": (20, 400), "headline": (17, 600), "body": (17, 400),
    "callout": (16, 400), "subheadline": (15, 400), "footnote": (13, 400), "caption": (12, 400), "caption2": (11, 400),
  ]
}
