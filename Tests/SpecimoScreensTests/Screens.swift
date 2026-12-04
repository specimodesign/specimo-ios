import SwiftUI
import UIKit

// The reference card of E15 phase 2, once with UIKit and once with SwiftUI. What it sets is what the readers must
// report: Fixtures/fixtures-ios-uikit-tree.json and fixtures-ios-swiftui-tree.json.
// card: column, padding 16, gap 12, background #F4F1EA, radius 12, border 1 #D9D4C7
// title "Jazz night" 22 bold #1B1B1F · subtitle "Piec Art, 20:00" 15 regular #5B5B66
// row: space between · "From 40 zł" 15 · button "Buy ticket" #3355FF, white 16 semibold, radius 8, padding 12 × 20
extension UIColor {
  convenience init(hex: UInt32) { self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1) }
}

func makeLegacyButton() -> UIButton {
  let legacy = UIButton(type: .system)
  legacy.setTitle("Share", for: .normal)
  legacy.setTitleColor(UIColor(hex: 0x1B1B1F), for: .normal)
  legacy.backgroundColor = UIColor(hex: 0xE8E4DA)
  legacy.layer.cornerRadius = 8
  legacy.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
  legacy.contentEdgeInsets = .init(top: 12, left: 20, bottom: 12, right: 20)
  return legacy
}

/// `badge` adds a label pinned below the card with constraints, not a stack.
func makeUIKitCard(badge: Bool = false) -> UIView {
  let title = UILabel(); title.text = "Jazz night"; title.font = .systemFont(ofSize: 22, weight: .bold); title.textColor = UIColor(hex: 0x1B1B1F)
  let sub = UILabel(); sub.text = "Piec Art, 20:00"; sub.font = .systemFont(ofSize: 15); sub.textColor = UIColor(hex: 0x5B5B66)
  let price = UILabel(); price.text = "From 40 zł"; price.font = .systemFont(ofSize: 15)
  var cfg = UIButton.Configuration.filled()
  cfg.title = "Buy ticket"; cfg.baseBackgroundColor = UIColor(hex: 0x3355FF); cfg.baseForegroundColor = .white
  cfg.contentInsets = .init(top: 12, leading: 20, bottom: 12, trailing: 20); cfg.background.cornerRadius = 8
  cfg.titleTextAttributesTransformer = .init { a in var a = a; a.font = .systemFont(ofSize: 16, weight: .semibold); return a }
  let button = UIButton(configuration: cfg); button.accessibilityIdentifier = "buy@button:primary"
  let row = UIStackView(arrangedSubviews: [price, button]); row.axis = .horizontal; row.distribution = .equalSpacing; row.alignment = .center
  let card = UIStackView(arrangedSubviews: [title, sub, row]); card.axis = .vertical; card.spacing = 12
  card.isLayoutMarginsRelativeArrangement = true; card.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 16, trailing: 16)
  card.backgroundColor = UIColor(hex: 0xF4F1EA); card.layer.cornerRadius = 12; card.layer.borderWidth = 1; card.layer.borderColor = UIColor(hex: 0xD9D4C7).cgColor
  card.accessibilityIdentifier = "event-card"
  let host = UIView(); host.backgroundColor = .white
  card.translatesAutoresizingMaskIntoConstraints = false; host.addSubview(card)
  NSLayoutConstraint.activate([card.leadingAnchor.constraint(equalTo: host.leadingAnchor, constant: 24), card.trailingAnchor.constraint(equalTo: host.trailingAnchor, constant: -24), card.topAnchor.constraint(equalTo: host.topAnchor, constant: 40)])
  if badge {
    let b = UILabel(); b.text = "Tonight"; b.font = .systemFont(ofSize: 12, weight: .medium); b.backgroundColor = UIColor(hex: 0xFFE08A)
    b.translatesAutoresizingMaskIntoConstraints = false; host.addSubview(b)
    NSLayoutConstraint.activate([b.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 20), b.centerXAnchor.constraint(equalTo: host.centerXAnchor)])
  }
  return host
}

/// Shows a view in a 393 × 400 window and lays it out.
@discardableResult
func show(_ view: UIView, safeAreaTop: CGFloat = 0) -> UIWindow {
  let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 393, height: 400))
  let vc = UIViewController()
  vc.additionalSafeAreaInsets.top = safeAreaTop
  window.rootViewController = vc
  view.frame = vc.view.bounds
  view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
  vc.view.addSubview(view)
  window.makeKeyAndVisible()
  window.layoutIfNeeded()
  return window
}

struct PrimaryButton: View {
  let title: String
  init(_ t: String) { title = t }
  var body: some View {
    Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(.white).padding(.vertical, 12).padding(.horizontal, 20)
      .background(Color(UIColor(hex: 0x3355FF))).clipShape(RoundedRectangle(cornerRadius: 8))
  }
}

struct SwiftUICard: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Jazz night").font(.system(size: 22, weight: .bold)).foregroundColor(Color(UIColor(hex: 0x1B1B1F)))
      Text("Piec Art, 20:00").font(.system(size: 15)).foregroundColor(Color(UIColor(hex: 0x5B5B66)))
      HStack { Text("From 40 zł").font(.system(size: 15)); Spacer(); PrimaryButton("Buy ticket").accessibilityIdentifier("buy@button:primary") }
    }
    .padding(16).background(Color(UIColor(hex: 0xF4F1EA))).cornerRadius(12)
    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(UIColor(hex: 0xD9D4C7)), lineWidth: 1))
    .padding(.horizontal, 24).padding(.top, 40)
  }
}
