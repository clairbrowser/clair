// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// A tooltip in Arc's style (design D18): the label and the shortcut's keys in
/// a capsule below and after the pointer. AppKit's tooltips never show in
/// Chromium's window, so Clair draws its own, in a small window of its own
/// above the one under the pointer.
struct Tooltip: Equatable {
  var text: String
  var shortcut: [String] = []
}

/// The app's one tooltip: it shows once the pointer has rested on a control
/// for the control's delay, and goes as soon as the pointer leaves it. Controls
/// can nest, as a tab's close button in its row; the one entered last, the
/// innermost, owns the tooltip, and leaving it hands it back to the outer one.
@MainActor
final class TooltipCenter {
  static let shared = TooltipCenter()

  /// Arc's: about 470 ms.
  nonisolated static let delay: Duration = .milliseconds(470)

  private struct Entry {
    let id: AnyHashable
    var tooltip: Tooltip
    let delay: Duration
    /// The control, when it's an AppKit view.
    weak var view: NSView?
  }

  private(set) var current: Tooltip?
  /// The innermost control's under the pointer, showing or still to show.
  var owner: Tooltip? { hovered.last?.tooltip }
  /// The controls under the pointer, outermost first.
  private var hovered: [Entry] = []
  /// Controls clicked since the pointer entered them: a click, including the
  /// right click that opens a context menu, puts their tooltips away until
  /// the pointer leaves and comes back.
  private var clicked: Set<AnyHashable> = []
  private var clickMonitor: Any?
  private var pending: Task<Void, Never>?
  /// Made on first show, and touched only while it shows: ordering even a
  /// hidden panel out, in full screen, makes the window server redraw the
  /// material behind the browser window for about a second (design D18).
  private var window: TooltipWindow?

  /// The pointer is over control `id`, which is `view` when it's an AppKit
  /// view (`pointer(isOver:_:tooltip:delay:)`).
  func pointerMoved(
    over id: AnyHashable, tooltip: Tooltip, delay: Duration = TooltipCenter.delay, view: NSView? = nil
  ) {
    if let index = hovered.firstIndex(where: { $0.id == id }) {
      hovered[index].tooltip = tooltip
      // Follow a changing label on the owner, as reload's turning into stop.
      if index == hovered.count - 1, current != nil, current != tooltip {
        current = tooltip
        window?.show(tooltip, at: nil)
      }
      return
    }
    let entry = Entry(id: id, tooltip: tooltip, delay: delay, view: view)
    let index = hovered.firstIndex { Self.isOutside(entry, $0) } ?? hovered.count
    hovered.insert(entry, at: index)
    watchClicks()
    if index == hovered.count - 1 { scheduleOwner() }
  }

  /// Whether `entry` is known to be outside `other`, so the order the pointer
  /// entered them in doesn't matter: an AppKit view that holds the other, or
  /// a SwiftUI control, which an AppKit one is inside of.
  private static func isOutside(_ entry: Entry, _ other: Entry) -> Bool {
    guard let otherView = other.view else { return false }
    guard let view = entry.view else { return true }
    return otherView !== view && otherView.isDescendant(of: view)
  }

  /// The pointer is over an AppKit view, or isn't: the view calls this as its
  /// hover changes and, while hovered, as its tooltip does. A nil tooltip is
  /// none (migrate-sidebar-to-appkit D16).
  func pointer(
    isOver: Bool, _ view: NSView, tooltip: Tooltip?, delay: Duration = TooltipCenter.delay
  ) {
    let id = ObjectIdentifier(view)
    if isOver, let tooltip {
      pointerMoved(over: id, tooltip: tooltip, delay: delay, view: view)
    } else {
      pointerLeft(id)
    }
  }

  /// The pointer left control `id`.
  func pointerLeft(_ id: AnyHashable) {
    guard let index = hovered.firstIndex(where: { $0.id == id }) else { return }
    let wasOwner = index == hovered.count - 1
    hovered.remove(at: index)
    clicked.remove(id)
    if wasOwner {
      scheduleOwner()
    }
  }

  /// Hides the tooltip until the pointer moves to another control.
  func dismiss() {
    hide()
  }

  private func watchClicks() {
    guard clickMonitor == nil else { return }
    clickMonitor = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { event in
      MainActor.assumeIsolated {
        let center = TooltipCenter.shared
        center.clicked.formUnion(center.hovered.map(\.id))
        center.hide()
      }
      return event
    }
  }

  /// Shows the innermost control's tooltip once its delay has passed.
  private func scheduleOwner() {
    hide()
    guard let owner = hovered.last, !clicked.contains(owner.id) else { return }
    pending = Task { [weak self] in
      try? await Task.sleep(for: owner.delay)
      guard !Task.isCancelled, let self, let entry = self.hovered.last, entry.id == owner.id,
        !self.clicked.contains(entry.id)
      else { return }
      self.current = entry.tooltip
      let window = self.window ?? TooltipWindow()
      self.window = window
      window.show(entry.tooltip, at: NSEvent.mouseLocation)
    }
  }

  private func hide() {
    pending?.cancel()
    pending = nil
    current = nil
    window?.hide()
  }
}

extension View {
  /// Shows `text`, and the shortcut's keys, in Clair's tooltip once the pointer
  /// has rested on the view for `delay`.
  func tooltip(_ text: String?, shortcut: [String] = [], delay: Duration = TooltipCenter.delay) -> some View {
    modifier(TooltipModifier(tooltip: text.map { Tooltip(text: $0, shortcut: shortcut) }, delay: delay))
  }
}

private struct TooltipModifier: ViewModifier {
  /// Nil while the view has no tooltip.
  let tooltip: Tooltip?
  let delay: Duration

  @State private var id = UUID()

  func body(content: Content) -> some View {
    content
      .onContinuousHover { phase in
        switch phase {
        case .active:
          if let tooltip {
            TooltipCenter.shared.pointerMoved(over: id, tooltip: tooltip, delay: delay)
          } else {
            TooltipCenter.shared.pointerLeft(id)
          }
        case .ended:
          TooltipCenter.shared.pointerLeft(id)
        }
      }
      .onDisappear { TooltipCenter.shared.pointerLeft(id) }
  }
}

/// The tooltip's window: borderless, never key, never under the pointer's
/// clicks, and a child of the window under the pointer, so it shows over that
/// window in full screen too.
private final class TooltipWindow: NSPanel {
  /// Where the capsule's top-leading corner goes from the pointer, as in Arc.
  static let offset = CGSize(width: 10, height: 10)

  private let content = TooltipContentView()
  private var origin: NSPoint?

  init() {
    super.init(
      contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    ignoresMouseEvents = true
    isReleasedWhenClosed = false
    collectionBehavior = [.fullScreenAuxiliary, .transient, .ignoresCycle]
    contentView = content
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  /// Shows `tooltip` below and after `pointer` (screen coordinates), or where
  /// it already is when `pointer` is nil.
  func show(_ tooltip: Tooltip, at pointer: NSPoint?) {
    let size = content.show(tooltip)
    if let pointer {
      origin = pointer
    }
    guard let origin else { return }
    // The view keeps a margin around the capsule for its shadow.
    var frame = NSRect(
      x: origin.x + Self.offset.width - TooltipContentView.margin,
      y: origin.y - Self.offset.height + TooltipContentView.margin - size.height,
      width: size.width, height: size.height)
    if let screen = NSScreen.screens.first(where: { $0.frame.contains(origin) }) {
      let visible = screen.visibleFrame
      frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
      frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
    }
    // Whole points, so the text stays sharp.
    frame.origin.x = frame.origin.x.rounded()
    frame.origin.y = frame.origin.y.rounded()
    setFrame(frame, display: true)
    if parent == nil, let parent = Self.window(under: origin) {
      parent.addChildWindow(self, ordered: .above)
    }
    // Light or dark as the window it shows over, as an incognito window is
    // dark whatever the system's appearance.
    appearance = parent?.effectiveAppearance
    if !isVisible {
      alphaValue = 0
      orderFront(nil)
      NSAnimationContext.runAnimationGroup { context in
        context.duration = 0.1
        animator().alphaValue = 1
      }
    }
  }

  func hide() {
    origin = nil
    guard isVisible || parent != nil else { return }
    parent?.removeChildWindow(self)
    orderOut(nil)
  }

  private static func window(under point: NSPoint) -> NSWindow? {
    let number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
    return NSApp.window(withWindowNumber: number)
  }
}

/// The tooltip's capsule, measured from Arc: 28 pt high with the label 10 pt
/// in, and 18 pt key caps. Arc tints it with the Space's colour; Clair, with
/// no Spaces yet, with the accent colour. A tooltip with a second line, as a
/// row's "Double-click to rename", shows it lighter under the first, which
/// is semibold. VoiceOver doesn't read it: the control says the same.
final class TooltipContentView: NSView {
  /// Room around the capsule for its shadow.
  static let margin: CGFloat = 14
  static let height: CGFloat = 28
  enum Metrics {
    static let horizontalPadding: CGFloat = 10
    /// Above and below two lines.
    static let verticalPadding: CGFloat = 6
    static let lineSpacing: CGFloat = 1
    /// Between the text and the keys, and between keys.
    static let keysSpacing: CGFloat = 6
    static let keySpacing: CGFloat = 3
    static let twoLineCornerRadius: CGFloat = 12
    static let shadow: (opacity: Float, radius: CGFloat, y: CGFloat) = (0.22, 7, 3)
    static let font = NSFont.systemFont(ofSize: 12, weight: .medium)
    static let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
    static let hintFont = NSFont.systemFont(ofSize: 12)
  }

  private let capsule = CALayer()
  private var labels: [TextLabel] = []
  private var keys: [KeyCapView] = []
  private var tooltip = Tooltip(text: "")

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.masksToBounds = false
    capsule.cornerCurve = .continuous
    capsule.shadowColor = NSColor.black.cgColor
    capsule.shadowOpacity = Metrics.shadow.opacity
    capsule.shadowRadius = Metrics.shadow.radius
    capsule.shadowOffset = CGSize(width: 0, height: Metrics.shadow.y)
    layer?.addSublayer(capsule)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func isAccessibilityElement() -> Bool { false }
  override func accessibilityChildren() -> [Any]? { [] }

  /// The tooltip's lines: its title, and the hint after its first newline.
  static func lines(of tooltip: Tooltip) -> [String] {
    tooltip.text.split(separator: "\n", maxSplits: 1).map(String.init)
  }

  /// The view's size for `tooltip`, margin included.
  static func size(of tooltip: Tooltip, scale: CGFloat = 2) -> CGSize {
    let content = contentSize(of: tooltip, scale: scale)
    return CGSize(
      width: content.width + 2 * Metrics.horizontalPadding + 2 * margin, height: content.height + 2 * margin)
  }

  /// The text's and the keys' width inside the capsule's padding, and the
  /// capsule's height.
  private static func contentSize(of tooltip: Tooltip, scale: CGFloat) -> CGSize {
    let lines = lines(of: tooltip)
    var width: CGFloat
    var height: CGFloat
    if lines.count > 1 {
      let title = TextSize.of(lines[0], font: Metrics.titleFont, scale: scale)
      let hint = TextSize.of(lines[1], font: Metrics.hintFont, scale: scale)
      width = max(title.width, hint.width)
      height = Metrics.verticalPadding + title.height + Metrics.lineSpacing + hint.height + Metrics.verticalPadding
    } else {
      let text = TextSize.of(tooltip.text, font: Metrics.font, scale: scale)
      width = text.width
      height = text.height
    }
    if !tooltip.shortcut.isEmpty {
      let keys = tooltip.shortcut.map { KeyCapView.size(for: $0, scale: scale) }
      width += Metrics.keysSpacing + keys.map(\.width).reduce(0, +) + Metrics.keySpacing * CGFloat(keys.count - 1)
      height = max(height, keys.map(\.height).max() ?? 0)
    }
    return CGSize(width: width, height: max(height, Self.height))
  }

  /// Shows `tooltip`, and returns the view's size for it.
  func show(_ tooltip: Tooltip) -> CGSize {
    if tooltip != self.tooltip || labels.isEmpty {
      self.tooltip = tooltip
      labels.forEach { $0.removeFromSuperview() }
      keys.forEach { $0.removeFromSuperview() }
      let lines = Self.lines(of: tooltip)
      if lines.count > 1 {
        labels = [
          TextLabel(lines[0], font: Metrics.titleFont, color: Self.ink),
          TextLabel(lines[1], font: Metrics.hintFont, color: Self.ink.faded(by: 0.7)),
        ]
      } else {
        labels = [TextLabel(tooltip.text, font: Metrics.font, color: Self.ink)]
      }
      keys = tooltip.shortcut.map(KeyCapView.init(key:))
      for label in labels {
        label.setAccessibilityElement(false)
        addSubview(label)
      }
      keys.forEach(addSubview)
      updateColors()
      needsLayout = true
    }
    return Self.size(of: tooltip, scale: window?.backingScaleFactor ?? 2)
  }

  /// The text's colour: white in Dark Mode and the label colour in Light
  /// Mode, tinted with the accent.
  static let ink = NSColor(name: nil) { appearance in
    var ink = NSColor.labelColor
    appearance.performAsCurrentDrawingAppearance {
      ink =
        appearance.isDark
        ? OklabMix.mix(.white, OverlayStyle.accentColor, by: 0.1)
        : OklabMix.mix(.labelColor, OverlayStyle.accentColor, by: 0.3)
    }
    return ink
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  /// In Dark Mode, Arc's deep tinted capsule.
  private func updateColors() {
    let accent = OverlayStyle.accentColor
    let fill =
      effectiveAppearance.isDark
      ? NSColor.black.mix(with: accent, by: 0.4) : OverlayStyle.backgroundColor.mix(with: accent, by: 0.07)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      capsule.backgroundColor = fill.cgColor
      CATransaction.commit()
    }
  }

  override func layout() {
    super.layout()
    let scale = window?.backingScaleFactor ?? 2
    let content = Self.contentSize(of: tooltip, scale: scale)
    // In the middle of the window, which is on whole points, as SwiftUI
    // centred it in its hosting view, on the window's pixels.
    let size = Self.size(of: tooltip, scale: scale)
    let capsuleRect = onPixels(
      CGRect(
        x: Self.margin + (bounds.width - size.width) / 2, y: Self.margin + (bounds.height - size.height) / 2,
        width: content.width + 2 * Metrics.horizontalPadding, height: content.height))
    let radius = labels.count > 1 ? Metrics.twoLineCornerRadius : Self.height / 2
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    capsule.frame = capsuleRect
    capsule.cornerRadius = radius
    capsule.shadowPath = CGPath.continuousRoundedRect(CGRect(origin: .zero, size: capsuleRect.size), cornerRadius: radius)
    CATransaction.commit()
    // The text, then the keys, each in the middle of the capsule's height,
    // on the window's pixels as SwiftUI places them.
    var x = capsuleRect.minX + Metrics.horizontalPadding
    if labels.count > 1 {
      let title = labels[0].intrinsicContentSize, hint = labels[1].intrinsicContentSize
      let top = capsuleRect.minY + Metrics.verticalPadding
      labels[0].frame = onPixels(CGRect(x: x, y: top, width: title.width, height: title.height))
      labels[1].frame = onPixels(
        CGRect(x: x, y: top + title.height + Metrics.lineSpacing, width: hint.width, height: hint.height))
      x += max(title.width, hint.width)
    } else if let label = labels.first {
      let text = label.intrinsicContentSize
      label.frame = onPixels(
        CGRect(
          x: x, y: capsuleRect.minY + (capsuleRect.height - text.height) / 2, width: text.width, height: text.height))
      x += text.width
    }
    for (index, key) in keys.enumerated() {
      x += index == 0 ? Metrics.keysSpacing : Metrics.keySpacing
      let size = KeyCapView.size(for: key.key, scale: scale)
      key.frame = onPixels(
        CGRect(
          x: x, y: capsuleRect.minY + (capsuleRect.height - size.height) / 2, width: size.width, height: size.height))
      x += size.width
    }
  }
}
