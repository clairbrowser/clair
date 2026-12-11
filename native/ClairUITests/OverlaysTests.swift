// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import Testing

@testable import ClairUI

/// The overlays' colours, each against the same colour built with SwiftUI's
/// `Color` (migrate-window-to-appkit D9).
@MainActor
struct OverlayColorTests {
  struct Mode: CustomTestStringConvertible {
    let scheme: ColorScheme
    let appearance: NSAppearance.Name
    var testDescription: String { scheme == .dark ? "Dark" : "Light" }
  }

  nonisolated static let modes = [
    Mode(scheme: .light, appearance: .aqua), Mode(scheme: .dark, appearance: .darkAqua),
  ]

  /// An accent fixed at (0, 136, 255), so the cases don't depend on the
  /// Mac's.
  static let accent = Color(.sRGB, red: 0, green: 136 / 255, blue: 1)
  static let accentColor = NSColor(srgbRed: 0, green: 136 / 255, blue: 1, alpha: 1)

  /// Red, green, blue and alpha in extended sRGB, out of 255 for the first
  /// three.
  private func components(_ color: Color, _ mode: Mode) -> [Double] {
    var environment = EnvironmentValues()
    environment.colorScheme = mode.scheme
    let resolved = color.resolve(in: environment)
    return [Double(resolved.red) * 255, Double(resolved.green) * 255, Double(resolved.blue) * 255, Double(resolved.opacity)]
  }

  private func components(_ color: NSColor, _ mode: Mode) throws -> [Double] {
    var resolved: NSColor?
    try #require(NSAppearance(named: mode.appearance)).performAsCurrentDrawingAppearance {
      resolved = color.usingColorSpace(.extendedSRGB)
    }
    let srgb = try #require(resolved)
    return [srgb.redComponent * 255, srgb.greenComponent * 255, srgb.blueComponent * 255, srgb.alphaComponent].map {
      Double($0)
    }
  }

  private func expectSame(
    _ color: NSColor, _ swiftUI: Color, _ mode: Mode, sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    let got = try components(color, mode), wanted = components(swiftUI, mode)
    // Equal to two decimals of 0…255, and alpha to three.
    let isSame = zip(got.prefix(3), wanted.prefix(3)).allSatisfy { abs($0 - $1) < 0.01 } && abs(got[3] - wanted[3]) < 0.001
    #expect(isSame, "\(got) isn't \(wanted)", sourceLocation: sourceLocation)
  }

  /// Every mix the notice, the tooltip and the key caps draw, in both modes:
  /// 14 mixes, 28 cases.
  @Test(arguments: modes) func everyMixIsSwiftUIs(_ mode: Mode) throws {
    let accent = Self.accent, accentColor = Self.accentColor
    let background = Color(nsColor: .windowBackgroundColor)
    let cases: [(NSColor, Color)] = [
      // The notice's gradient and its share key.
      (NSColor.sRGBGrey(0.17).mix(with: accentColor, by: 0.24), Color(white: 0.17).mix(with: accent, by: 0.24)),
      (NSColor.sRGBGrey(0.13).mix(with: accentColor, by: 0.22), Color(white: 0.13).mix(with: accent, by: 0.22)),
      (OverlayStyle.backgroundColor.mix(with: accentColor, by: 0.18), background.mix(with: accent, by: 0.18)),
      (OverlayStyle.backgroundColor.mix(with: accentColor, by: 0.26), background.mix(with: accent, by: 0.26)),
      (OverlayStyle.backgroundColor.mix(with: accentColor, by: 0.08), background.mix(with: accent, by: 0.08)),
      // The tooltip's ink and fill.
      (NSColor.white.mix(with: accentColor, by: 0.1), Color.white.mix(with: accent, by: 0.1)),
      (NSColor.labelColor.mix(with: accentColor, by: 0.3), Color.primary.mix(with: accent, by: 0.3)),
      (NSColor.black.mix(with: accentColor, by: 0.4), Color.black.mix(with: accent, by: 0.4)),
      (OverlayStyle.backgroundColor.mix(with: accentColor, by: 0.07), background.mix(with: accent, by: 0.07)),
      // The key caps' ink, face and border.
      (accentColor.mix(with: .black, by: 0.55), accent.mix(with: .black, by: 0.55)),
      (accentColor.mix(with: .black, by: 0.15), accent.mix(with: .black, by: 0.15)),
      (NSColor.white.mix(with: accentColor, by: 0.14), Color.white.mix(with: accent, by: 0.14)),
      (OverlayStyle.backgroundColor.mix(with: accentColor, by: 0.16), background.mix(with: accent, by: 0.16)),
      (accentColor.mix(with: .white, by: 0.35), accent.mix(with: .white, by: 0.35)),
    ]
    for (color, swiftUI) in cases {
      try expectSame(color, swiftUI, mode)
    }
  }

  /// The brief's golden numbers, for macOS 27.2.
  @Test func goldenMixes() throws {
    let light = Mode(scheme: .light, appearance: .aqua)
    let accent = Self.accentColor
    let golden: [(NSColor, [Double])] = [
      (NSColor.sRGBGrey(0.17).mix(with: accent, by: 0.24), [46.23, 65.71, 89.71, 1]),
      (NSColor.white.mix(with: accent, by: 0.1), [233.87, 243.96, 256.66, 1]),
      (NSColor.black.mix(with: accent, by: 0.4), [0, 33.70, 71.55, 1]),
      (NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.847).mix(with: accent, by: 0.3), [0, 24.35, 54.79, 0.893]),
      (accent.mix(with: .black, by: 0.15), [0, 108.42, 205.54, 1]),
      (accent.mix(with: .white, by: 0.35), [116.30, 180.62, 258.78, 1]),
    ]
    for (color, wanted) in golden {
      let got = try components(color, light)
      #expect(zip(got, wanted).allSatisfy { abs($0 - $1) < 0.01 }, "\(got) isn't \(wanted)")
    }
  }

  @Test(arguments: modes) func overlayStyleFormsAreTheSame(_ mode: Mode) throws {
    try expectSame(OverlayStyle.backgroundColor, Color(nsColor: .windowBackgroundColor), mode)
    try expectSame(OverlayStyle.secondaryColor, Color(nsColor: .secondaryLabelColor), mode)
    try expectSame(NSColor.labelColor.faded(by: 0.12), Color.primary.opacity(0.12), mode)
    try expectSame(NSColor.sRGBGrey(0.2), Color(white: 0.2), mode)
  }
}

/// The key caps and capsules' sizes (migrate-window-to-appkit D15).
@MainActor
struct OverlaySizeTests {
  /// A key cap is its name and 4 pt each side, at least 18 pt wide, and its
  /// 18 pt face and 1.5 pt depth high, its name in the middle of its face
  /// (adopt-idiomatic-appkit-window D6).
  @Test func aKeyCapIsAtLeast18PointsWideAnd19AndAHalfHigh() {
    #expect(KeyCapView(key: "⌘").intrinsicContentSize == CGSize(width: 18, height: 19.5))
    let text = TextSize.of("esc", font: KeyCapView.font)
    let esc = KeyCapView(key: "esc").intrinsicContentSize
    #expect(abs(esc.width - (text.width + 8)) <= 0.5, "\(esc) for \(text)")
    #expect(esc.height == 19.5)
    for key in ["⌘", "esc"] {
      let cap = KeyCapView(key: key)
      expectSoundLayout(of: cap, sizes: [cap.intrinsicContentSize])
    }
    // Its name is centred on its face.
    let cap = KeyCapView(key: "esc")
    let room = CapsuleRoom(cap)
    defer { room.close() }
    let label = cap.subviews.compactMap { $0 as? NSTextField }.first
    let text2 = label.map { cap.convert($0.alignmentRect(forFrame: $0.frame), from: $0.superview) } ?? .zero
    #expect(abs(text2.midX - cap.bounds.midX) <= 0.5 && abs(text2.midY - 9) <= 0.5, "\(text2)")
  }

  /// The capsule's size is its text's and its padding, 12 pt each side
  /// and 6 above and below, and in a narrower room its text is cut short.
  @Test func aCapsuleIsItsTextAndPaddingAtMostItsRoom() {
    let capsule = CapsuleLabelView(text: "Copied Link", font: CapsuleLabelView.toastFont, identifier: "clair.toast")
    let text = TextSize.of("Copied Link", font: CapsuleLabelView.toastFont)
    let room = CapsuleRoom(capsule)
    defer { room.close() }
    #expect(abs(capsule.frame.width - (text.width + 24)) <= 1, "\(capsule.frame) for \(text)")
    #expect(capsule.frame.height == 28)
    // A label's alignment rectangle is its text's.
    let textFrame = capsule.label.alignmentRect(forFrame: capsule.label.frame)
    #expect(abs(textFrame.minX - 12) <= 0.5 && abs(capsule.bounds.maxX - textFrame.maxX - 12) <= 0.5)
    room.maxWidth = 40
    #expect(capsule.frame.width == 40)
    #expect(capsule.frame.height == 28)
    let status = CapsuleLabelView(text: "https://a.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    let statusRoom = CapsuleRoom(status)
    defer { statusRoom.close() }
    #expect(status.frame.height == 27)
    expectSoundLayout(of: CapsuleLabelView(text: "Copied Link", font: CapsuleLabelView.toastFont, identifier: "x"),
      sizes: [NSSize(width: 30, height: 28), NSSize(width: 2000, height: 28)])
  }

  @Test func aCapsuleIsAStaticTextThatTruncatesInItsMiddle() throws {
    let capsule = CapsuleLabelView(text: "Copied Link", font: CapsuleLabelView.toastFont, identifier: "clair.toast")
    #expect(capsule.accessibilityRole() == .staticText)
    #expect(capsule.accessibilityIdentifier() == "clair.toast")
    #expect(capsule.accessibilityValue() as? String == "Copied Link")
    // It takes the clicks on it, as on main, and the toast's 20 pt beyond.
    capsule.frame = CGRect(x: 100, y: 100, width: 100, height: 28)
    #expect(capsule.hitTest(NSPoint(x: 150, y: 110)) === capsule)
    #expect(capsule.hitTest(NSPoint(x: 150, y: 90)) == nil)
    capsule.clickOutset = 20
    #expect(capsule.hitTest(NSPoint(x: 150, y: 90)) === capsule)
    #expect(capsule.hitTest(NSPoint(x: 150, y: 150)) == nil)
    #expect(capsule.hitTest(NSPoint(x: 99, y: 110)) == nil)
    #expect(capsule.label.lineBreakMode == .byTruncatingMiddle)
    #expect(!capsule.label.isAccessibilityElement())
    capsule.text = "Image copied"
    #expect(capsule.accessibilityValue() as? String == "Image copied")
    #expect(capsule.label.stringValue == "Image copied")
  }

  /// New words, as the ones Option adds to the link status, widen the
  /// capsule in the next layout, at the same height.
  @Test func newWordsLayTheWindowOutAgain() {
    let capsule = CapsuleLabelView(
      text: "https://docs.example/", font: CapsuleLabelView.statusFont, identifier: "clair.status")
    let room = CapsuleRoom(capsule, maxWidth: 400)
    defer { room.close() }
    let before = capsule.frame.size
    capsule.text = "Option-click to open in split view: https://docs.example/"
    room.layOut()
    #expect(capsule.frame.width > before.width)
    #expect(capsule.frame.height == before.height)
  }

  /// The tooltip's capsule is its text and 10 pt each side, 28 pt high for
  /// a line, with the keys 6 pt after the text and 3 pt apart; two lines are
  /// 6 pt above and below and 1 pt apart; the view is 14 pt larger each
  /// side, for the shadow (adopt-idiomatic-appkit-window D6).
  @Test func tooltipSizes() {
    let margin = TooltipContentView.margin
    let content = TooltipContentView()
    let text = TextSize.of("Downloads", font: TooltipContentView.Metrics.font)
    let plain = content.show(Tooltip(text: "Downloads"))
    #expect(abs(plain.width - (text.width + 20 + 2 * margin)) <= 1, "\(plain)")
    #expect(plain.height == 28 + 2 * margin)
    let keys = KeyCapView(key: "⌘").intrinsicContentSize.width + 3 + KeyCapView(key: "S").intrinsicContentSize.width
    let keyed = content.show(Tooltip(text: "Downloads", shortcut: ["⌘", "S"]))
    #expect(abs(keyed.width - (text.width + 6 + keys + 20 + 2 * margin)) <= 1, "\(keyed)")
    #expect(keyed.height == 28 + 2 * margin)
    // Two lines: 6 pt above and below, 1 pt between.
    let two = content.show(Tooltip(text: "Counter\nDouble-click to rename"))
    let title = TextSize.of("Counter", font: TooltipContentView.Metrics.titleFont)
    let hint = TextSize.of("Double-click to rename", font: TooltipContentView.Metrics.hintFont)
    #expect(abs(two.height - (6 + title.height + 1 + hint.height + 6 + 2 * margin)) <= 1, "\(two)")
    #expect(abs(two.width - (hint.width + 20 + 2 * margin)) <= 1, "\(two)")
    // One line again, after two.
    #expect(content.show(Tooltip(text: "Downloads")) == plain)
  }

  /// Its layout holds for a line, keys and two lines
  /// (adopt-idiomatic-appkit-window D12).
  @Test(arguments: [
    Tooltip(text: "Go back"), Tooltip(text: "Close tab", shortcut: ["⌘", "W"]),
    Tooltip(text: "Counter\nDouble-click to rename"), Tooltip(text: "Reload this page", shortcut: ["⌘", "R"]),
  ])
  func tooltipLayoutIsSound(_ tooltip: Tooltip) {
    let content = TooltipContentView()
    let size = content.show(tooltip)
    expectSoundLayout(of: content, sizes: [size])
  }

  @Test func tooltipContentIsHiddenFromVoiceOver() {
    let content = TooltipContentView()
    _ = content.show(Tooltip(text: "Reload", shortcut: ["⌘", "R"]))
    #expect(!content.isAccessibilityElement())
    #expect(content.accessibilityChildren()?.isEmpty == true)
    #expect(content.keys.map(\.key) == ["⌘", "R"])
    _ = content.show(Tooltip(text: "Reload"))
    #expect(content.keys.isEmpty)
  }
}

/// The dragged page card's image (migrate-window-to-appkit D15).
@MainActor
struct DraggedPageCardTests {
  /// The pixel at `x`, `y` from the image's top-leading corner, in sRGB.
  private func pixel(_ image: NSImage, x: Int, y: Int) throws -> NSColor {
    var rect = CGRect(origin: .zero, size: image.size)
    let cgImage = try #require(image.cgImage(forProposedRect: &rect, context: nil, hints: nil))
    let context = try #require(
      CGContext(
        data: nil, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8, bytesPerRow: cgImage.width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
    let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
    let offset = y * cgImage.width * 4 + x * 4
    let alpha = CGFloat(bytes[offset + 3]) / 255
    let channel = { (index: Int) in alpha > 0 ? CGFloat(bytes[offset + index]) / 255 / alpha : 0 }
    return NSColor(srgbRed: channel(0), green: channel(1), blue: channel(2), alpha: alpha)
  }

  @Test(arguments: [NSAppearance.Name.aqua, .darkAqua])
  func theCardIsItsSizeAtTheScaleItsDrawnFor(_ name: NSAppearance.Name) throws {
    let appearance = try #require(NSAppearance(named: name))
    let image = DraggedPageCard.image(icon: nil, title: "Counter one", scale: 2, appearance: appearance)
    #expect(image.size == SplitLogic.dragCardSize)
    var rect = CGRect(origin: .zero, size: image.size)
    let cgImage = try #require(image.cgImage(forProposedRect: &rect, context: nil, hints: nil))
    #expect(cgImage.width == 432)
    #expect(cgImage.height == 500)
    // The rounded corner is clear, the middle of an edge the card's colour.
    #expect(try pixel(image, x: 0, y: 0).alphaComponent == 0)
    let edge = try pixel(image, x: 216, y: 2)
    #expect(edge.alphaComponent == 1)
    let white = name == .darkAqua ? 0.2 : 1
    #expect(abs(edge.redComponent - white) < 0.01, "The card's edge is \(edge), not \(white) white")
    let three = DraggedPageCard.image(icon: nil, title: "Counter one", scale: 3, appearance: appearance)
    var rect3 = CGRect(origin: .zero, size: three.size)
    #expect(three.cgImage(forProposedRect: &rect3, context: nil, hints: nil)?.width == 648)
  }
}

/// A capsule in a window, at the top-leading corner of a room it may be no
/// wider than, as the overlays place it.
@MainActor
private final class CapsuleRoom {
  let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 800, height: 200), styleMask: .borderless, backing: .buffered, defer: true)
  let content = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 200))
  private let cap: NSLayoutConstraint

  var maxWidth: CGFloat {
    get { cap.constant }
    set {
      cap.constant = newValue
      layOut()
    }
  }

  init(_ capsule: NSView, maxWidth: CGFloat = 1000) {
    window.isReleasedWhenClosed = false
    window.contentView = content
    content.addSubview(constrained: capsule)
    cap = capsule.widthAnchor.constraint(lessThanOrEqualToConstant: maxWidth)
    cap.priority = .overlayFit
    NSLayoutConstraint.activate([
      capsule.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      capsule.topAnchor.constraint(equalTo: content.topAnchor), cap,
    ])
    layOut()
  }

  func layOut() {
    for _ in 0..<3 { content.layoutSubtreeIfNeeded() }
  }

  func close() { window.close() }
}
