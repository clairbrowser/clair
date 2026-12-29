// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Clair's tooltip: the label, a chip and the shortcut's keys in a capsule,
/// below and after the pointer or above a rectangle the control gives.
/// AppKit's tooltips never show in Chromium's window, so Clair draws its own,
/// in a small window of its own above the one under the pointer.
struct Tooltip: Equatable {
  /// Where the capsule goes.
  enum Placement: Equatable {
    /// Below and after the pointer, where it rests as the tooltip shows.
    case pointer
    /// Centred over a rectangle in screen coordinates, `gapAbove` above its
    /// top, as a Space switcher item's over the item.
    case above(NSRect)
  }

  /// Between a rectangle's top and the capsule above it.
  static let gapAbove: CGFloat = 3

  var text: String
  var shortcut: [String] = []
  /// Shown between the text and the keys, as it comes: a name of the
  /// user's, as a Space's profile.
  var chip: String?
  var placement = Placement.pointer
  /// Whether the text is a page's address, which breaks anywhere and shows
  /// whole, over more lines than another long text gets.
  var isAddress = false
  /// Controls whose tooltips share a group pass a showing tooltip on: from
  /// one to another, it changes at once, without the delay.
  var group: String?
}

/// The app's one tooltip: it shows once the pointer has rested on a control
/// for the control's delay, and goes as soon as the pointer leaves it. Controls
/// can nest, as a tab's close button in its row; the one entered last, the
/// innermost, owns the tooltip, and leaving it hands it back to the outer one.
///
/// A showing tooltip with a group goes on to the next owner of its group at
/// once, and stays for `groupGrace` after the pointer leaves its control, in
/// case the next one of the group is entered a moment later.
@MainActor
final class TooltipCenter {
  static let shared = TooltipCenter()

  /// Every control's, but for a title's in the sidebar (`TitledElementView`).
  nonisolated static let delay: Duration = .milliseconds(550)
  /// How long a showing tooltip with a group stays once the pointer has left
  /// its control: the pointer can leave one control of the group before it
  /// enters the next.
  nonisolated static let groupGrace: Duration = .milliseconds(100)

  private struct Entry {
    let id: ObjectIdentifier
    var tooltip: Tooltip
    let delay: Duration
    weak var view: NSView?
    /// Whether it's a title's (`TitledElementView`), which waits longer.
    var isTitle: Bool { delay == Metrics.Row.titleTooltipDelay }
  }

  private(set) var current: Tooltip?
  /// The control whose tooltip shows; it may have left during the grace.
  private var currentOwner: ObjectIdentifier?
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
  /// Hides a tooltip with a group once its grace has passed.
  private var grace: Task<Void, Never>?
  /// Made on first show, and touched only while it shows: ordering even a
  /// hidden panel out, in full screen, makes the window server redraw the
  /// material behind the browser window for about a second.
  private var window: TooltipWindow?

  /// The pointer is over `view`.
  private func pointerMoved(over view: NSView, tooltip: Tooltip, delay: Duration) {
    let id = ObjectIdentifier(view)
    if let index = hovered.firstIndex(where: { $0.id == id }) {
      hovered[index].tooltip = tooltip
      // Follow a changing label on the owner, as reload's turning into stop.
      if index == hovered.count - 1, current != nil, currentOwner == id, current != tooltip {
        current = tooltip
        window?.show(tooltip, over: view.window, at: nil)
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
  /// entered them in doesn't matter: a view that holds the other, or a title
  /// under a control that isn't in its view, as a split's chip and its ×.
  private static func isOutside(_ entry: Entry, _ other: Entry) -> Bool {
    if entry.isTitle && !other.isTitle { return true }
    guard let otherView = other.view, let view = entry.view else { return false }
    return otherView !== view && otherView.isDescendant(of: view)
  }

  /// The pointer is over a control, or isn't: the view calls this as its
  /// hover changes and, while hovered, as its tooltip does. A nil tooltip is
  /// none.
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

  /// The pointer moved over `view`: its tooltip, while it shows, goes along.
  func follow(_ view: NSView) {
    guard let current, currentOwner == ObjectIdentifier(view) else { return }
    window?.show(current, over: view.window, at: SystemInput.current.pointer(for: view.window))
  }

  /// Hides the tooltip until the pointer moves to another control.
  func dismiss() {
    hide()
  }

  private func watchClicks() {
    guard clickMonitor == nil else { return }
    clickMonitor = NSEvent.addLocalMonitorForEvents(
      matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
    ) { [weak self] event in
      MainActor.assumeIsolated { self?.mouseWentDown() }
      return event
    }
  }

  /// A click anywhere in the app: the controls under the pointer show no
  /// tooltip until it leaves them, and one that shows hides at once, grace
  /// or not.
  func mouseWentDown() {
    clicked.formUnion(hovered.map(\.id))
    hide()
  }

  /// The innermost control changed: shows its tooltip once its delay has
  /// passed, or at once in place of a showing one of its group.
  private func scheduleOwner() {
    pending?.cancel()
    pending = nil
    let owner = hovered.last.flatMap { clicked.contains($0.id) ? nil : $0 }
    if let group = current?.group {
      if let owner, owner.tooltip.group == group {
        show(owner)
        return
      }
      // Nothing of its group takes over yet: it stays for the grace, while
      // the new owner's delay runs.
      if grace == nil {
        grace = Task { [weak self] in
          try? await Task.sleep(for: Self.groupGrace)
          guard !Task.isCancelled, let self else { return }
          self.grace = nil
          self.hideShown()
        }
      }
    } else {
      hideShown()
    }
    guard let owner else { return }
    pending = Task { [weak self] in
      try? await Task.sleep(for: owner.delay)
      guard !Task.isCancelled, let self, let entry = self.hovered.last, entry.id == owner.id,
        !self.clicked.contains(entry.id)
      else { return }
      self.show(entry)
    }
  }

  /// Shows `entry`'s tooltip, in the tooltip window that is up if one is.
  private func show(_ entry: Entry) {
    grace?.cancel()
    grace = nil
    current = entry.tooltip
    currentOwner = entry.id
    let window = self.window ?? TooltipWindow()
    self.window = window
    let owner = entry.view?.window
    window.show(entry.tooltip, over: owner, at: SystemInput.current.pointer(for: owner))
  }

  /// Hides the tooltip that shows, leaving the owner's delay running.
  private func hideShown() {
    grace?.cancel()
    grace = nil
    current = nil
    currentOwner = nil
    window?.hide()
  }

  private func hide() {
    pending?.cancel()
    pending = nil
    hideShown()
  }
}

/// The tooltip's window: borderless, never key, never under the pointer's
/// clicks, and a child of its control's window, so it shows over that window in
/// full screen too.
final class TooltipWindow: NSPanel {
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

  /// The window's frame for content `size` big, the capsule and its margin:
  /// the capsule below and after `pointer`, or centred over the placement's
  /// rectangle with its bottom edge `Tooltip.gapAbove` above it. In screen
  /// coordinates, before it's kept on the screen.
  static func frame(size: CGSize, placement: Tooltip.Placement, pointer: NSPoint) -> NSRect {
    // The view keeps a margin around the capsule for its shadow.
    let margin = TooltipContentView.margin
    switch placement {
    case .pointer:
      return NSRect(
        x: pointer.x + offset.width - margin, y: pointer.y - offset.height + margin - size.height,
        width: size.width, height: size.height)
    case .above(let rect):
      return NSRect(
        x: rect.midX - size.width / 2, y: rect.maxY + Tooltip.gapAbove - margin, width: size.width,
        height: size.height)
    }
  }

  /// `frame` moved as far as keeps it inside `visible`, a screen's visible
  /// frame, on whole points, so the text stays sharp.
  static func kept(_ frame: NSRect, in visible: NSRect?) -> NSRect {
    var frame = frame
    if let visible {
      frame.origin.x = min(max(frame.minX, visible.minX), visible.maxX - frame.width)
      frame.origin.y = min(max(frame.minY, visible.minY), visible.maxY - frame.height)
    }
    frame.origin.x = frame.origin.x.rounded()
    frame.origin.y = frame.origin.y.rounded()
    return frame
  }

  /// Shows `tooltip` over `owner`, its control's window, where its placement
  /// says, from `pointer` (screen coordinates), or from the pointer it last
  /// had when `pointer` is nil. Shows nothing over a window that is hidden or
  /// gone: AppKit would bring a hidden parent back with its child. The window
  /// under the pointer won't do for a parent: it can be another one over the
  /// control, such as Ctrl+Tab's switcher, and for some milliseconds after
  /// that one hides, the window server still finds it there.
  func show(_ tooltip: Tooltip, over owner: NSWindow?, at pointer: NSPoint?) {
    guard let owner, owner.isVisible else {
      hide()
      return
    }
    // The window is as big as its content, the capsule and its margin.
    let size = content.show(tooltip)
    if let pointer {
      origin = pointer
    }
    guard let origin else { return }
    // The screen of what the tooltip is about.
    var anchor = origin
    if case .above(let rect) = tooltip.placement { anchor = NSPoint(x: rect.midX, y: rect.midY) }
    let screen = NSScreen.screens.first { $0.frame.contains(anchor) }
    let frame = Self.kept(
      Self.frame(size: size, placement: tooltip.placement, pointer: origin), in: screen?.visibleFrame)
    setFrame(frame, display: true)
    // A tooltip handed on within its group can be another window's now.
    if owner !== parent {
      parent?.removeChildWindow(self)
      owner.addChildWindow(self, ordered: .above)
    }
    // Light or dark as the window it shows over, as an incognito window is
    // dark whatever the system's appearance.
    appearance = owner.effectiveAppearance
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
}

/// The tooltip's capsule, measured from Arc: 28 pt high with the label 10 pt
/// in, and 18 pt key caps. Arc tints it with the Space's colour; Clair, with
/// no Spaces yet, with the accent colour. A tooltip with a second line, as a
/// row's "Double-click to rename", shows it lighter under the first, which
/// is semibold. A long line goes on in more, up to a limit, and ends in "…"
/// past it. VoiceOver doesn't read it: the control says the same.
///
/// A row of its text, one or two lines in a column, its chip and its key
/// caps, in the middle of the capsule, which is as big as the row and its padding, at
/// least 28 pt high; the view is the capsule and a margin around it for its
/// shadow, and its window takes its size.
final class TooltipContentView: NSView {
  /// Room around the capsule for its shadow.
  static let margin: CGFloat = 14
  static let height: CGFloat = 28
  enum Metrics {
    static let horizontalPadding: CGFloat = 10
    /// Above and below two lines.
    static let verticalPadding: CGFloat = 6
    static let lineSpacing: CGFloat = 1
    /// Between the text, the chip and the keys, and between keys.
    static let keysSpacing: CGFloat = 6
    static let keySpacing: CGFloat = 3
    static let twoLineCornerRadius: CGFloat = 12
    /// How wide a text gets before it wraps, and how many lines of it show,
    /// or of an address.
    static let wrappedWidth: CGFloat = 280
    static let wrappedLines = 3
    static let addressLines = 10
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
  let title = NSTextField.label(font: Metrics.font, color: TooltipContentView.ink, isElement: false)
  /// Between the text and the keys, for a tooltip that has one.
  let chip = TooltipChipView()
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
    // The tooltip is as wide as its text, up to where that wraps.
    for label in [title, hint] {
      label.preferredMaxLayoutWidth = Metrics.wrappedWidth
      label.maximumNumberOfLines = Metrics.wrappedLines
      label.lineBreakMode = .byWordWrapping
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
    row.addArrangedSubview(chip)
    row.addArrangedSubview(keysRow)
    row.hugsItsViewsAcross()
    row.holds(lines)
    row.holds(chip)
    row.holds(keysRow)
    chip.isHidden = true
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
      title.maximumNumberOfLines = tooltip.isAddress ? Metrics.addressLines : Metrics.wrappedLines
      title.lineBreakMode = tooltip.isAddress ? .byCharWrapping : .byWordWrapping
      if keys.map(\.key) != tooltip.shortcut {
        keys.forEach { $0.removeFromSuperview() }
        keys = tooltip.shortcut.map(KeyCapView.init(key:))
        for key in keys {
          keysRow.addArrangedSubview(key)
          keysRow.holds(key)
        }
      }
      keysRow.isHidden = keys.isEmpty
      chip.text = tooltip.chip ?? ""
      chip.isHidden = tooltip.chip == nil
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
    let radius = rect.height > Self.height ? Metrics.twoLineCornerRadius : rect.height / 2
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    capsule.frame = rect
    capsule.cornerRadius = radius
    capsule.shadowPath = CGPath.continuousRoundedRect(CGRect(origin: .zero, size: rect.size), cornerRadius: radius)
    CATransaction.commit()
  }
}

/// The tooltip's chip, as the profile's in the Space switcher's: a 22 pt
/// capsule a step darker than the tooltip's, with a name in the tooltip's
/// ink, 8 pt in from each end. The name is whole: the tooltip is as wide as
/// it needs.
final class TooltipChipView: NSView {
  static let height: CGFloat = 22
  static let padding: CGFloat = 8
  /// How much of the ink the capsule's fill is.
  static let fillOpacity: CGFloat = 0.12

  private let label = NSTextField.label(
    font: TooltipContentView.Metrics.font, color: TooltipContentView.ink, isElement: false)

  var text: String {
    get { label.stringValue }
    set { label.stringValue = newValue }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.cornerRadius = Self.height / 2
    label.setContentCompressionResistancePriority(.required, for: .horizontal)
    label.setContentHuggingPriority(.required, for: .horizontal)
    addSubview(constrained: label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
      label.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override var wantsUpdateLayer: Bool { true }

  /// 22 pt high, as wide as its name and padding.
  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.height) }

  /// AppKit runs it again when the appearance changes.
  override func updateLayer() {
    layer?.backgroundColor = TooltipContentView.ink.withAlphaComponent(Self.fillOpacity).cgColor
  }
}
