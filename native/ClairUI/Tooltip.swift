// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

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
    let id: ObjectIdentifier
    var tooltip: Tooltip
    let delay: Duration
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
  private var clicked: Set<ObjectIdentifier> = []
  private var clickMonitor: Any?
  private var pending: Task<Void, Never>?
  /// Made on first show, and touched only while it shows: ordering even a
  /// hidden panel out, in full screen, makes the window server redraw the
  /// material behind the browser window for about a second (design D18).
  private var window: TooltipWindow?

  /// The pointer is over `view`.
  private func pointerMoved(over view: NSView, tooltip: Tooltip, delay: Duration) {
    let id = ObjectIdentifier(view)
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
  /// entered them in doesn't matter: a view that holds the other.
  private static func isOutside(_ entry: Entry, _ other: Entry) -> Bool {
    guard let otherView = other.view, let view = entry.view else { return false }
    return otherView !== view && otherView.isDescendant(of: view)
  }

  /// The pointer is over a control, or isn't: the view calls this as its
  /// hover changes and, while hovered, as its tooltip does. A nil tooltip is
  /// none (migrate-sidebar-to-appkit D16).
  func pointer(
    isOver: Bool, _ view: NSView, tooltip: Tooltip?, delay: Duration = TooltipCenter.delay
  ) {
    if isOver, let tooltip {
      pointerMoved(over: view, tooltip: tooltip, delay: delay)
    } else {
      pointerLeft(ObjectIdentifier(view))
    }
  }

  /// The pointer left the control `id` names.
  private func pointerLeft(_ id: ObjectIdentifier) {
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
    // The window is as big as its content, the capsule and its margin.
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
///
/// A row of its text, one or two lines in a column, and its key caps, in the
/// middle of the capsule, which is as big as the row and its padding, at
/// least 28 pt high; the view is the capsule and a margin around it for its
/// shadow, and its window takes its size (adopt-idiomatic-appkit-window D6).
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
  /// Where the capsule is drawn.
  private let capsuleGuide = NSLayoutGuide()
  private let row = NSStackView()
  private let lines = NSStackView()
  private let keysRow = NSStackView()
  private let title = NSTextField.label(font: Metrics.font, color: TooltipContentView.ink, isElement: false)
  private let hint = NSTextField.label(
    font: Metrics.hintFont, color: TooltipContentView.ink.faded(by: 0.7), isElement: false)
  private(set) var keys: [KeyCapView] = []
  private(set) var tooltip = Tooltip(text: "")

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
    // The text is whole: the tooltip is as wide as it.
    for label in [title, hint] {
      label.setContentCompressionResistancePriority(.required, for: .horizontal)
      lines.addArrangedSubview(label)
    }
    lines.orientation = .vertical
    lines.alignment = .leading
    lines.distribution = .fill
    lines.spacing = Metrics.lineSpacing
    lines.hugsItsViewsAcross()
    for label in [title, hint] { lines.holds(label) }
    keysRow.orientation = .horizontal
    keysRow.alignment = .centerY
    keysRow.distribution = .fill
    keysRow.spacing = Metrics.keySpacing
    keysRow.hugsItsViewsAcross()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = Metrics.keysSpacing
    row.distribution = .fill
    row.addArrangedSubview(lines)
    row.addArrangedSubview(keysRow)
    row.hugsItsViewsAcross()
    row.holds(lines)
    row.holds(keysRow)
    addLayoutGuide(capsuleGuide)
    addSubview(constrained: row)
    let margin = Self.margin
    // As short as the row and its padding allow, which is 28 pt for a line.
    let short = capsuleGuide.heightAnchor.constraint(equalToConstant: Self.height)
    short.priority = .defaultLow
    NSLayoutConstraint.activate([
      capsuleGuide.leadingAnchor.constraint(equalTo: leadingAnchor, constant: margin),
      capsuleGuide.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -margin),
      capsuleGuide.topAnchor.constraint(equalTo: topAnchor, constant: margin),
      capsuleGuide.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -margin),
      capsuleGuide.heightAnchor.constraint(greaterThanOrEqualToConstant: Self.height), short,
      row.leadingAnchor.constraint(equalTo: capsuleGuide.leadingAnchor, constant: Metrics.horizontalPadding),
      row.trailingAnchor.constraint(equalTo: capsuleGuide.trailingAnchor, constant: -Metrics.horizontalPadding),
      row.centerYAnchor.constraint(equalTo: capsuleGuide.centerYAnchor),
      row.topAnchor.constraint(greaterThanOrEqualTo: capsuleGuide.topAnchor),
      row.bottomAnchor.constraint(lessThanOrEqualTo: capsuleGuide.bottomAnchor),
      // Two lines have room above and below them; one is in the middle of
      // the 28 pt, as the keys are.
      lines.topAnchor.constraint(greaterThanOrEqualTo: capsuleGuide.topAnchor, constant: Metrics.verticalPadding),
      lines.bottomAnchor.constraint(lessThanOrEqualTo: capsuleGuide.bottomAnchor, constant: -Metrics.verticalPadding),
    ])
    updateColors()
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

  /// Shows `tooltip`, and returns the view's size for it: the capsule's, and
  /// the margin around it.
  func show(_ tooltip: Tooltip) -> CGSize {
    if tooltip != self.tooltip {
      self.tooltip = tooltip
      let lines = Self.lines(of: tooltip)
      title.font = lines.count > 1 ? Metrics.titleFont : Metrics.font
      title.stringValue = lines.first ?? ""
      hint.stringValue = lines.count > 1 ? lines[1] : ""
      hint.isHidden = lines.count < 2
      if keys.map(\.key) != tooltip.shortcut {
        keys.forEach { $0.removeFromSuperview() }
        keys = tooltip.shortcut.map(KeyCapView.init(key:))
        for key in keys {
          keysRow.addArrangedSubview(key)
          keysRow.holds(key)
        }
      }
      keysRow.isHidden = keys.isEmpty
      needsLayout = true
    }
    layoutSubtreeIfNeeded()
    return fittingSize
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

  /// The capsule is a layer in the view's own bounds, where its guide is.
  override func layout() {
    super.layout()
    let rect = capsuleGuide.frame
    let radius = hint.isHidden ? rect.height / 2 : Metrics.twoLineCornerRadius
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    capsule.frame = rect
    capsule.cornerRadius = radius
    capsule.shadowPath = CGPath.continuousRoundedRect(CGRect(origin: .zero, size: rect.size), cornerRadius: radius)
    CATransaction.commit()
  }
}
