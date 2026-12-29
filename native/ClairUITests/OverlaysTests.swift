// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import Testing

@testable import ClairUI

/// The overlays' colours, each against the same colour built with SwiftUI's
/// `Color`.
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
}

/// The key caps and capsules' sizes.
@MainActor
@Suite(.readsTheLayoutLogAfterEachTest)
struct OverlaySizeTests {
  /// A key cap is its name and 4 pt each side, at least 18 pt wide, and its
  /// 18 pt face and 1.5 pt depth high, its name in the middle of its face.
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
    // It takes the clicks on it.
    capsule.frame = CGRect(x: 100, y: 100, width: 100, height: 28)
    #expect(capsule.hitTest(NSPoint(x: 150, y: 110)) === capsule)
    #expect(capsule.hitTest(NSPoint(x: 150, y: 90)) == nil)
    #expect(capsule.hitTest(NSPoint(x: 99, y: 110)) == nil)
    #expect(capsule.label.lineBreakMode == .byTruncatingMiddle)
    #expect(!capsule.label.isAccessibilityElement())
    capsule.text = "Image copied"
    #expect(capsule.accessibilityValue() as? String == "Image copied")
    #expect(capsule.label.stringValue == "Image copied")
  }

  /// The words the modifier keys put around a link's address are dimmer than
  /// it, and still cut in their middle; an address alone has one colour.
  @Test func theWordsAroundAnAddressAreDim() {
    let address = "https://docs.example/"
    let capsule = CapsuleLabelView(text: address, font: CapsuleLabelView.statusFont, identifier: "clair.status")
    func color(at index: Int) -> NSColor? {
      capsule.label.attributedStringValue.attribute(.foregroundColor, at: index, effectiveRange: nil) as? NSColor
    }
    let plain = capsule.label.intrinsicContentSize
    capsule.show("Open \(address) in Peek", address: address)
    #expect(capsule.label.stringValue == "Open \(address) in Peek")
    #expect(color(at: 0) == OverlayStyle.secondaryColor && color(at: 5 + address.count) == OverlayStyle.secondaryColor)
    #expect(color(at: 5) == OverlayStyle.strongTextColor && color(at: 4 + address.count) == OverlayStyle.strongTextColor)
    let style = capsule.label.attributedStringValue.attribute(.paragraphStyle, at: 0, effectiveRange: nil)
    #expect((style as? NSParagraphStyle)?.lineBreakMode == .byTruncatingMiddle)
    #expect(capsule.accessibilityValue() as? String == "Open \(address) in Peek")
    capsule.show(address, address: address)
    #expect(color(at: 0) == .labelColor && color(at: address.count - 1) == .labelColor)
    #expect(capsule.label.intrinsicContentSize == plain)
    #expect(capsule.label.lineBreakMode == .byTruncatingMiddle)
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
  /// side, for the shadow.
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

  /// A long text goes on in more lines, up to three, and an address up to
  /// ten, in a capsule no wider than its text may get; a short one is as wide
  /// as it.
  @Test(arguments: [false, true])
  func aLongTextWrapsInTheTooltip(isAddress: Bool) {
    typealias Metrics = TooltipContentView.Metrics
    let content = TooltipContentView()
    let short = isAddress ? "https://example.com/" : "A page's title "
    let more = isAddress ? "path/" : "goes on "
    let lines = CGFloat(isAddress ? Metrics.addressLines : Metrics.wrappedLines)
    #expect(content.show(Tooltip(text: short, isAddress: isAddress)).height == 28 + 2 * TooltipContentView.margin)
    let around = 2 * (Metrics.horizontalPadding + TooltipContentView.margin)
    let long = content.show(Tooltip(text: short + String(repeating: more, count: 10), isAddress: isAddress))
    #expect(long.width <= Metrics.wrappedWidth + around + 1)
    #expect(long.height > 2 * TooltipContentView.margin + TooltipContentView.height)
    let line = TextSize.of("x", font: Metrics.font).height
    let longest = content.show(Tooltip(text: short + String(repeating: more, count: 4000), isAddress: isAddress))
    #expect(longest.width <= Metrics.wrappedWidth + around + 1)
    #expect(longest.height > (lines - 0.5) * line + 2 * TooltipContentView.margin)
    #expect(longest.height < (lines + 1.5) * line + 2 * TooltipContentView.margin)
  }

  /// Its layout holds for a line, keys, two lines and a text that wraps.
  @Test(arguments: [
    Tooltip(text: "Go back"), Tooltip(text: "Close tab", shortcut: ["⌘", "W"]),
    Tooltip(text: "Counter\nDouble-click to rename"), Tooltip(text: "Work", shortcut: ["⌃", "2"], chip: "Office"),
    Tooltip(text: "https://example.com/" + String(repeating: "path/", count: 40), isAddress: true),
    Tooltip(text: String(repeating: "A long title ", count: 40) + "\nDouble-click to rename", shortcut: ["⌘", "W"]),
  ])
  func tooltipLayoutIsSound(_ tooltip: Tooltip) {
    let content = TooltipContentView()
    let size = content.show(tooltip)
    expectSoundLayout(of: content, sizes: [size])
  }

  /// The chip, as a Space's profile, sits between the text and the keys,
  /// 6 pt from each, 22 pt high; a tooltip without one shows none.
  @Test func tooltipChipSitsBetweenTheTextAndTheKeys() throws {
    let content = TooltipContentView()
    let plain = content.show(Tooltip(text: "Work", shortcut: ["⌃", "2"]))
    #expect(content.chip.isHidden)
    let chipped = content.show(Tooltip(text: "Work", shortcut: ["⌃", "2"], chip: "Office"))
    #expect(!content.chip.isHidden)
    #expect(content.chip.text == "Office")
    func frame(_ view: NSView) -> NSRect { view.convert(view.bounds, to: content) }
    let chip = frame(content.chip)
    let name = TextSize.of("Office", font: TooltipContentView.Metrics.font)
    #expect(chip.height == TooltipChipView.height)
    #expect(abs(chip.width - (name.width + 2 * TooltipChipView.padding)) <= 1)
    // From the text's end: a label's frame is wider than its alignment rect.
    let title = content.title
    let text = try #require(title.superview).convert(title.alignmentRect(forFrame: title.frame), to: content)
    #expect(abs(chip.minX - text.maxX - 6) <= 1, "\(chip) after \(text)")
    #expect(abs(frame(try #require(content.keys.first)).minX - chip.maxX - 6) <= 1)
    #expect(abs(chipped.width - plain.width - chip.width - 6) <= 1)
    #expect(chipped.height == plain.height)
    // None again.
    #expect(content.show(Tooltip(text: "Work", shortcut: ["⌃", "2"])) == plain)
    #expect(content.chip.isHidden)
  }

  /// A tooltip placed above a rectangle has its capsule centred over it,
  /// 3 pt above its top, and moves sideways only as far as keeps it on the
  /// screen; the pointer's placement is below and after the pointer.
  @Test func tooltipSitsAboveARectangleOrByThePointer() {
    let margin = TooltipContentView.margin
    let size = CGSize(width: 120 + 2 * margin, height: 28 + 2 * margin)
    let screen = NSRect(x: 0, y: 0, width: 1000, height: 800)
    let pointer = NSPoint(x: 500, y: 400)
    func capsule(_ placement: Tooltip.Placement) -> NSRect {
      TooltipWindow.kept(TooltipWindow.frame(size: size, placement: placement, pointer: pointer), in: screen)
        .insetBy(dx: margin, dy: margin)
    }
    let item = NSRect(x: 300, y: 10, width: 34, height: 32)
    let above = capsule(.above(item))
    #expect(above.midX == item.midX)
    #expect(above.minY == item.maxY + Tooltip.gapAbove)
    #expect(above.size == CGSize(width: 120, height: 28))
    // At the screen's edge it's whole, and no longer centred; as high.
    let edge = capsule(.above(NSRect(x: 4, y: 10, width: 34, height: 32)))
    #expect(edge.minX == margin)
    #expect(edge.minY == above.minY)
    let trailing = capsule(.above(NSRect(x: 980, y: 10, width: 20, height: 32)))
    #expect(trailing.maxX == screen.maxX - margin)
    // The pointer's: the capsule's top-leading corner 10 pt after and below.
    let byPointer = capsule(.pointer)
    #expect(byPointer.minX == pointer.x + 10)
    #expect(byPointer.maxY == pointer.y - 10)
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

/// The dragged page card's image.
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
