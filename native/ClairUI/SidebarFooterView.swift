// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The sidebar's footer, as in Arc: a band at the bottom of the sidebar, with
/// the downloads button leading, where Arc has its library button, the plus
/// menu trailing and the Space switcher between them, in one row
/// (adopt-idiomatic-appkit-window D6). The switcher has Arc's room, from
/// 1 pt after the downloads button up to the plus, and its items narrow so
/// that nine Spaces fit in the narrowest sidebar; more than fit at their
/// narrowest scroll in that room, and the buttons keep their places
/// (match-arc-space-indicators D6). The line above the footer shows while
/// the list scrolls, unless the update banner, which has its own, shows.
///
/// It reads the Spaces and the profiles, whose names the switcher's tooltips
/// show.
///
/// It reads the model in `updateConstraints()`, which AppKit runs again when
/// what it read changes (D9): the switcher's items change its row's
/// arrangement, which a layout pass mustn't. The sidebar's root places it by
/// constraints.
final class SidebarFooterView: NSView {
  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let row = NSStackView()
  private let downloads = DownloadsButtonView()
  /// The downloads button with its anchor over it.
  private let downloadsSlot = DownloadsSlot()
  private let switcher: SpaceSwitcherView
  /// The plus's glyph, which turns into a × while its menu is open.
  let plusGlyph = RotatingGlyphView(symbol: "plus", size: Metrics.Footer.glyphSize, weight: Metrics.Footer.glyphWeight)
  let plus: IconButton
  /// Where the downloads list hangs, over the button, which can't hold it:
  /// while it shows, it's an accessibility element, so that AppKit lists the
  /// popover in it, after the button and before the switcher.
  private let anchor: PopoverAnchorView
  private let line = CALayer()
  /// The downloads list, while it shows.
  var popover: NSPopover? { anchor.popover }
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// Turns the plus as its menu opens and closes.
  private var plusEffect: ModelEffect?
  /// Whether the plus shows the menu open.
  private var plusShowsOpen = false

  /// `tooltips` is where the switcher's items show theirs: the app's, but in
  /// tests.
  init(model: BrowserWindowModel, actions: (any WindowActions)?, tooltips: TooltipCenter = .shared) {
    self.model = model
    self.actions = actions
    plus = IconButton(
      glyph: .view(plusGlyph), size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
    switcher = SpaceSwitcherView(actions: actions, tooltips: tooltips)
    anchor = PopoverAnchorView(
      // Above the button: the anchor is flipped, so its top is minY.
      edge: .minY, wants: { [weak model] in model?.isDownloadsListOpen ?? false },
      content: { [weak actions] in DownloadsListViewController(model: model, actions: actions) },
      closed: { [weak model] in model?.isDownloadsListOpen = false })
    super.init(frame: .zero)
    wantsLayer = true
    layer?.addSublayer(line)
    downloads.onClick = { [weak self] in
      guard let self else { return }
      self.model.isDownloadsListOpen.toggle()
      if self.model.isDownloadsListOpen { self.actions?.downloadsListOpened() }
    }
    // The plus menu (sidebar spec, "Plus menu"): Clair's own popover, which
    // opens on the press (match-arc-plus-menu D5). Arc's also offers Easels,
    // Boosts and Split View, which Clair hasn't.
    // No tooltip, as Arc's: "New" is what VoiceOver reads.
    plus.help = String(
      localized: "New", bundle: #bundle,
      comment: "What VoiceOver reads for the + button at the bottom of the sidebar, which opens a menu of things to create.")
    plus.showsTooltip = false
    plus.setAccessibilityIdentifier("clair.footerNew")
    plus.isMenuButton = true
    plus.onPress = { [weak self] press in
      guard let self else { return }
      self.actions?.plusMenuPress(press, on: self.plus)
    }
    switcher.isHidden = true

    // The button and its anchor are one place in the row, in the order
    // VoiceOver reads them.
    downloadsSlot.addSubview(constrained: downloads)
    downloadsSlot.addSubview(constrained: anchor)
    for view in [downloads, anchor] {
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: downloadsSlot.leadingAnchor),
        view.trailingAnchor.constraint(equalTo: downloadsSlot.trailingAnchor),
        view.topAnchor.constraint(equalTo: downloadsSlot.topAnchor),
        view.bottomAnchor.constraint(equalTo: downloadsSlot.bottomAnchor),
      ])
    }
    row.orientation = .horizontal
    row.alignment = .centerY
    row.edgeInsets = NSEdgeInsets(top: 0, left: Metrics.Footer.inset, bottom: 0, right: Metrics.Footer.inset)
    // The buttons keep their places while the New Space form hides them.
    row.detachesHiddenViews = false
    row.addView(downloadsSlot, in: .leading)
    row.addView(switcher, in: .center)
    row.addView(plus, in: .trailing)
    row.setCustomSpacing(Metrics.Footer.switcherLeadingGap, after: downloadsSlot)
    row.setCustomSpacing(Metrics.Footer.switcherTrailingGap, after: switcher)
    addSubview(constrained: row)
    // The row ends at the footer's edge, whatever the strip holds: a strip
    // too long for its room scrolls there (match-arc-space-indicators D6).
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
    updateLine()
    plusEffect = ModelEffect { [weak self] in self?.followPlusMenu() }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// As tall as Arc's band, as wide as the sidebar makes it.
  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Metrics.Footer.height) }

  // MARK: The model

  /// Shows the model: what AppKit tracks here lays the footer out again when
  /// it changes.
  private func update() {
    // While the New Space form shows, the footer shows only the Spaces and a
    // dot for the new one, as in Arc.
    let creating = model.newSpaceForm != nil
    // The form's dot follows every Space's, even the only one's.
    let items =
      model.showsSpaces
      ? SpacesLogic.switcherItems(
        model.spaces.spaces, profiles: model.spaces.profiles, shown: model.shownSpaceID, includingOne: creating,
        modifier: model.spaceShortcutModifier)
      : []
    switcher.show(creating ? items.map(\.notCurrent) : items, newSpaceDot: creating)
    switcher.isHidden = items.isEmpty && !(creating && model.showsSpaces)
    let isWindowKey = model.isWindowKey
    downloads.progress = model.downloadProgress
    downloads.hasUnseen = model.hasUnseenDownloads
    for button in [downloads, plus] as [IconButton] {
      button.isWindowKey = isWindowKey
      // Out of sight, of the mouse and of VoiceOver, keeping its place.
      button.isHidden = creating
    }
    // A click while the list is open only closes it: the transient popover
    // takes the press, and the button must not then open it again.
    downloads.ignoresClicks = model.isDownloadsListOpen
    switcher.isWindowKey = isWindowKey
    // The line shows while the list scrolls, here unless the banner or a
    // media player's card shows it above itself.
    let showsLine =
      model.tabListOverflows && model.updateBanner.banner == .none && model.mediaPlayers.cards.isEmpty
    if showsLine != !line.isHidden {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      line.isHidden = !showsLine
      CATransaction.commit()
    }
  }

  /// The plus turns into a × as its menu opens, after the popover starts
  /// to show, and back as it closes, after its fade starts; with Reduce
  /// Motion, at once. Its hover fill and tooltip go meanwhile (D5).
  private func followPlusMenu() {
    let isOpen = model.isPlusMenuOpen
    guard isOpen != plusShowsOpen else { return }
    plusShowsOpen = isOpen
    plus.isOpen = isOpen
    typealias M = Metrics.PlusMenu
    let duration = reducesMotion() ? nil : isOpen ? M.openTurn : M.closeTurn
    plusGlyph.setAngle(isOpen ? M.turn : 0, duration: duration, delay: isOpen ? M.openTurnDelay : M.closeTurnDelay)
  }

  // MARK: Layout

  override func updateConstraints() {
    update()
    super.updateConstraints()
  }

  override func layout() {
    super.layout()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    line.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
    CATransaction.commit()
  }

  /// Where the downloads button is, in the footer's coordinates, for the
  /// popups that hang from it; the window asks when it needs one.
  func controlFrames() -> [AnchorControl: CGRect] {
    [.downloads: downloads.convert(downloads.bounds, to: self)]
  }

  /// A download's glyph lands on the downloads button, which catches it
  /// (add-download-animation D8).
  func catchDownloadLanding() {
    downloads.catchLanding()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateLine()
  }

  private func updateLine() {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    effectiveAppearance.performAsCurrentDrawingAppearance {
      line.backgroundColor = SidebarFill.overflowLineColor.cgColor
    }
    CATransaction.commit()
  }

  /// The footer's empty space moves the window, as the rest of the sidebar's.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    return [self, row, downloadsSlot].contains { $0 === hit } ? nil : hit
  }
}

/// The downloads button's place in the footer's row, with the popover's
/// anchor over the button.
private final class DownloadsSlot: NSView {}

/// The downloads button, 32 pt as in Arc's footer, with the running
/// downloads' progress on the glyph's circle and a dot for unseen downloads.
/// Its glyph dips to catch a download's glyph as it lands.
final class DownloadsButtonView: IconButton {
  private let glyphView: DownloadsGlyph
  /// The catch, under this key on the glyph's layer.
  static let catchKey = "clair.catch"

  /// The running downloads' progress, 0 to 1, or nil for no ring.
  var progress: Double? {
    get { glyphView.progress }
    set { glyphView.progress = newValue }
  }
  var hasUnseen: Bool {
    get { glyphView.hasUnseen }
    set { glyphView.hasUnseen = newValue }
  }

  init() {
    let glyph = DownloadsGlyph()
    glyphView = glyph
    super.init(
      glyph: .view(glyph), size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
    help = String(
      localized: "Downloads", bundle: #bundle,
      comment: "Tooltip of the downloads button at the bottom of the sidebar, which lists recent downloads.")
    setAccessibilityIdentifier("clair.downloads")
    // Its own layer, which the catch moves.
    glyph.wantsLayer = true
  }

  /// The glyph's layer, which the catch moves.
  var glyphLayer: CALayer? { glyphView.layer }

  /// Catches a download's glyph (add-download-animation D8): the glyph dips
  /// `catchDip` over `catchDown`, eased out, then springs back with a little
  /// overshoot. A transform on its layer, so the button's frame, its fill
  /// and the footer's layout stay as they are. A second catch dips again
  /// from where the glyph is.
  func catchLanding() {
    guard let layer = glyphView.layer else { return }
    typealias M = Metrics.DownloadFlight
    let keyPath = "transform.translation.y"
    // Down the screen, in the button's coordinates, which its glyph's layer
    // is placed in.
    let dip = (isFlipped ? 1 : -1) * M.catchDip
    let from = (layer.presentation()?.value(forKeyPath: keyPath) as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
    let down = CABasicAnimation(keyPath: keyPath)
    down.fromValue = from
    down.toValue = dip
    down.duration = M.catchDown
    down.timingFunction = CAMediaTimingFunction(name: .easeOut)
    let back = CASpringAnimation(perceptualDuration: M.catchResponse, bounce: M.catchBounce)
    back.keyPath = keyPath
    back.fromValue = dip
    back.toValue = 0
    back.beginTime = M.catchDown
    back.duration = back.settlingDuration
    let group = CAAnimationGroup()
    group.animations = [down, back]
    group.duration = M.catchDown + back.settlingDuration
    layer.add(group, forKey: Self.catchKey)
  }

  override func accessibilityValue() -> Any? {
    if let progress { return Int(progress * 100).formatted(.percent) }
    return hasUnseen
      ? String(
        localized: "Downloads button: New", defaultValue: "New", bundle: #bundle,
        comment: """
          What VoiceOver reads for the sidebar's downloads button while it has unseen downloads: an \
          adjective, the downloads being new.
          """)
      : ""
  }
}

/// The downloads button's glyph: the circled arrow, the progress drawn on its
/// circle in the accent colour, and the dot in its top-trailing corner.
private final class DownloadsGlyph: NSView, TintedGlyph {
  /// The dot's size, 2 pt in from the button's corner.
  static let dotSize: CGFloat = 7
  static let dotInset: CGFloat = 2

  var tint = NSColor.secondaryLabelColor {
    didSet { if tint != oldValue { needsDisplay = true } }
  }
  var progress: Double? {
    didSet { if progress != oldValue { needsDisplay = true } }
  }
  var hasUnseen = false {
    didSet { if hasUnseen != oldValue { needsDisplay = true } }
  }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  private static let configuration = NSImage.SymbolConfiguration(
    pointSize: Metrics.Footer.glyphSize, weight: Metrics.Footer.glyphWeight)

  override func draw(_ dirtyRect: NSRect) {
    let image: NSImage?
    // The plain symbol, which takes the grey here, and whether the progress
    // is drawn over its ring.
    let isPlain: Bool
    if let progress, #available(macOS 26, *) {
      // The symbol draws its own ring up to the progress (Variable Draw):
      // the arrow in the button's grey, the ring in the accent colour.
      image = NSImage(systemSymbolName: "arrow.down.circle", variableValue: progress, accessibilityDescription: nil)?
        .withSymbolConfiguration(
          Self.configuration.applying(NSImage.SymbolConfiguration(paletteColors: [tint, .controlAccentColor]))
            .applying(NSImage.SymbolConfiguration(variableValueMode: .draw)))
      isPlain = false
    } else {
      image = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)?
        .withSymbolConfiguration(Self.configuration)
      isPlain = true
    }
    guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
    let rect = SymbolDrawing.rect(of: image, centredIn: bounds, scale: window?.backingScaleFactor ?? 2)
    if isPlain {
      // The plain symbol in the button's grey, filling its ink on its own
      // layer so the colour's alpha applies once, as a template's tint does.
      context.beginTransparencyLayer(auxiliaryInfo: nil)
      image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      tint.setFill()
      rect.fill(using: .sourceIn)
      context.endTransparencyLayer()
    } else {
      image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
    if isPlain, let progress {
      // Variable Draw needs macOS 26, and the symbol has no variable layers
      // before it, so macOS 15 draws the progress over the ring: 18 pt
      // across with a stroke of about 1.75 pt.
      let diameter = Metrics.Footer.glyphSize - 1.75
      let path = NSBezierPath()
      path.appendArc(
        withCenter: CGPoint(x: rect.midX, y: rect.midY), radius: diameter / 2, startAngle: -90,
        endAngle: -90 + 360 * progress, clockwise: false)
      path.lineWidth = 2
      path.lineCapStyle = .round
      NSColor.controlAccentColor.setStroke()
      path.stroke()
    }
    if hasUnseen {
      NSColor.controlAccentColor.setFill()
      NSBezierPath(
        ovalIn: CGRect(
          x: bounds.maxX - Self.dotInset - Self.dotSize, y: Self.dotInset, width: Self.dotSize, height: Self.dotSize)
      ).fill()
    }
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    needsDisplay = true
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}
