// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// `SidebarFooterView` for `SidebarView`, which keeps it until the sidebar's
/// root is AppKit (migrate-sidebar-to-appkit phase 8). It reports the
/// downloads button's frame for Chromium's bubbles through
/// `AnchorFramesKey`.
struct SidebarFooter: View {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?

  @State private var frames: [AnchorControl: CGRect] = [:]
  @Environment(\.anchorCoordinateSpace) private var space

  var body: some View {
    Representable(
      model: model, actions: actions,
      onControlFrames: { new in
        // After SwiftUI's update, which this may be called from.
        DispatchQueue.main.async { if frames != new { frames = new } }
      }
    )
    .frame(height: Metrics.Footer.height)
    .background(
      GeometryReader { proxy in
        let origin = proxy.frame(in: .named(space)).origin
        Color.clear.preference(
          key: AnchorFramesKey.self, value: frames.mapValues { $0.offsetBy(dx: origin.x, dy: origin.y) })
      })
  }

  private struct Representable: NSViewRepresentable {
    let model: BrowserWindowModel
    weak var actions: (any SidebarActions)?
    let onControlFrames: ([AnchorControl: CGRect]) -> Void

    func makeNSView(context: Context) -> SidebarFooterView {
      SidebarFooterView(model: model, actions: actions)
    }

    func updateNSView(_ view: SidebarFooterView, context: Context) {
      view.onControlFrames = onControlFrames
    }
  }
}

/// The sidebar's footer, as in Arc (migrate-sidebar-to-appkit D21): a 50 pt
/// band at the bottom of the sidebar, with the downloads button always where
/// Arc has its library button and the plus menu at the other end, each 8 pt
/// in from the side and 9 pt from the bottom, and the Space switcher between
/// them. The line above it shows while the list scrolls, unless the update
/// banner, which has its own, shows.
final class SidebarFooterView: NSView, NSPopoverDelegate {
  static let inset: CGFloat = 8
  /// Arc's strip runs from 2 pt after the downloads button to 2 pt before the
  /// plus.
  static let switcherGap: CGFloat = 2

  private let model: BrowserWindowModel
  private weak var actions: (any SidebarActions)?
  private let downloads = DownloadsButtonView()
  private let switcher: SpaceSwitcherView
  private let plus = IconMenuButtonView(
    glyph: .symbol("plus", size: Metrics.Footer.glyphSize, weight: Metrics.Footer.glyphWeight),
    size: NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
  /// Where the downloads list hangs. While it shows, it's an accessibility
  /// element, so that AppKit lists the popover in it.
  private let anchor = PopoverAnchor()
  private let line = CALayer()
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  /// The downloads list, while it shows.
  private(set) var popover: NSPopover?
  /// Whether the switcher shows.
  private var showsSwitcher = false

  /// The controls' frames changed, in the footer's coordinates.
  var onControlFrames: ([AnchorControl: CGRect]) -> Void = { _ in }

  init(model: BrowserWindowModel, actions: (any SidebarActions)?) {
    self.model = model
    self.actions = actions
    switcher = SpaceSwitcherView(actions: actions)
    super.init(frame: .zero)
    wantsLayer = true
    layer?.addSublayer(line)
    downloads.onClick = { [weak self] in
      guard let self else { return }
      self.model.isDownloadsListOpen.toggle()
      if self.model.isDownloadsListOpen { self.actions?.downloadsListOpened() }
    }
    // The plus menu (sidebar spec, "Plus menu"): Arc's also offers Easels,
    // Boosts and Split View, which Clair hasn't.
    plus.help = String(
      localized: "New", bundle: #bundle,
      comment: "Tooltip of the + button at the bottom of the sidebar, which opens a menu of things to create.")
    plus.setAccessibilityIdentifier("clair.footerNew")
    plus.makeMenu = { [weak self] in self?.plusMenu() }
    switcher.isHidden = true
    // In the order VoiceOver reads them.
    for view in [downloads, anchor, switcher, plus] { addSubview(view) }
    updateLine()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
    if window == nil { closePopover(handingOver: false) }
  }

  // MARK: The model

  private func update() {
    // While the New Space form shows, the footer shows only the Spaces and a
    // dot for the new one, as in Arc.
    let creating = model.newSpaceForm != nil
    // The form's dot follows every Space's, even the only one's.
    let items =
      model.showsSpaces
      ? SpacesLogic.switcherItems(model.spaces.spaces, shown: model.shownSpaceID, includingOne: creating) : []
    switcher.show(creating ? items.map(\.notCurrent) : items, newSpaceDot: creating)
    let showsSwitcher = !items.isEmpty || (creating && model.showsSpaces)
    if showsSwitcher != self.showsSwitcher {
      self.showsSwitcher = showsSwitcher
      switcher.isHidden = !showsSwitcher
      needsLayout = true
    }
    let isWindowKey = model.isWindowKey
    downloads.progress = model.downloadProgress
    downloads.hasUnseen = model.hasUnseenDownloads
    for button in [downloads, plus] as [IconButtonView] {
      button.isWindowKey = isWindowKey
      // Out of sight, of the mouse and of VoiceOver, keeping its place.
      button.isHidden = creating
    }
    // A click while the list is open only closes it: the transient popover
    // takes the press, and the button must not then open it again.
    downloads.ignoresClicks = model.isDownloadsListOpen
    switcher.isWindowKey = isWindowKey
    // The line shows while the list scrolls, here unless the banner shows
    // it above itself.
    let showsLine = model.tabListOverflows && model.updateBanner.banner == .none
    if showsLine != !line.isHidden {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      line.isHidden = !showsLine
      CATransaction.commit()
    }
    showPopover(model.isDownloadsListOpen)
  }

  private func plusMenu() -> NSMenu {
    var entries: [MenuBuilder.Entry] = []
    for item in SpacesLogic.plusMenu(showsSpaces: model.showsSpaces) {
      switch item {
      case .newSpace:
        entries.append(
          .action(
            String(
              localized: "New Space…", bundle: #bundle,
              comment: "Item in the sidebar's + menu. Starts making a new Space.")
          ) { [weak actions] in actions?.beginNewSpace() })
      case .newFolder:
        entries.append(
          .action(
            String(
              localized: "New Folder", bundle: #bundle,
              comment: "Item in the sidebar's + menu. Makes a new folder among the pinned tabs.")
          ) { [weak actions] in actions?.newFolder() })
      case .divider:
        entries.append(.separator)
      case .newTab:
        entries.append(.action(NewTabRowView.title) { [weak actions] in actions?.newTab() })
      }
    }
    let menu = MenuBuilder.menu(entries)
    // ⌘T beside New Tab, as the menu bar's.
    if let newTab = menu.items.last {
      newTab.keyEquivalent = "t"
      newTab.keyEquivalentModifierMask = .command
    }
    return menu
  }

  // MARK: Layout

  override func layout() {
    super.layout()
    let size = Metrics.IconButton.regular
    let top = (bounds.height - size) / 2
    downloads.frame = onPixels(CGRect(x: Self.inset, y: top, width: size, height: size))
    anchor.frame = downloads.frame
    var plusX = bounds.width - Self.inset - size
    if showsSwitcher {
      // Between the buttons. A strip too long for that room pushes the plus
      // button out past the sidebar's edge, as SwiftUI's stack did.
      let room = CGRect(x: Self.inset + size, y: 0, width: plusX - Self.inset - size, height: bounds.height)
      let strip = switcher.layOut(in: room, of: self)
      plusX = max(plusX, strip.maxX + Self.switcherGap)
    }
    plus.frame = onPixels(CGRect(x: plusX, y: top, width: size, height: size))
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    line.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 1)
    CATransaction.commit()
    onControlFrames([.downloads: downloads.frame])
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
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
    return hit === self ? nil : hit
  }

  // MARK: The downloads list

  /// Shows the downloads list to the trailing side of the button, or closes
  /// it.
  private func showPopover(_ shows: Bool) {
    let shows = shows && window != nil && !isHiddenOrHasHiddenAncestor
    guard shows != (popover != nil) else { return }
    guard shows else {
      closePopover(handingOver: true)
      return
    }
    let popover = NSPopover()
    popover.behavior = .transient
    popover.delegate = self
    let controller = NSHostingController(rootView: DownloadsList(model: model, actions: actions))
    controller.sizingOptions = .preferredContentSize
    popover.contentViewController = controller
    self.popover = popover
    // Once the button is laid out where it shows.
    layoutSubtreeIfNeeded()
    anchor.popover = popover
    popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxX)
  }

  /// Closes the popover. Unless the model closed it, the model learns it's
  /// closed, a turn later, once the teardown that closed it is over.
  private func closePopover(handingOver: Bool) {
    guard let popover else { return }
    self.popover = nil
    anchor.popover = nil
    popover.close()
    guard !handingOver else { return }
    RunLoop.main.perform(inModes: [.common]) { [weak self, weak model] in
      MainActor.assumeIsolated {
        guard self?.popover == nil, let model, model.isDownloadsListOpen else { return }
        model.isDownloadsListOpen = false
      }
    }
  }

  /// The person closed it: the window learns at once, so that no update of
  /// the footer shows it again.
  func popoverDidClose(_ notification: Notification) {
    guard let closed = notification.object as? NSPopover, closed === popover else { return }
    popover = nil
    anchor.popover = nil
    if model.isDownloadsListOpen { model.isDownloadsListOpen = false }
  }

  /// The downloads button's place, which the list hangs from.
  private final class PopoverAnchor: NSView {
    weak var popover: NSPopover? {
      didSet { NSAccessibility.post(element: self, notification: .layoutChanged) }
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func isAccessibilityElement() -> Bool { popover != nil }
    override func accessibilityRole() -> NSAccessibility.Role? { .group }
    override func accessibilityRoleDescription() -> String? { "" }
    override func isAccessibilityEnabled() -> Bool { true }
  }
}

/// The downloads button, 32 pt as in Arc's footer, with the running
/// downloads' progress on the glyph's circle and a dot for unseen downloads.
final class DownloadsButtonView: IconButtonView {
  private let glyphView: DownloadsGlyph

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
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let scale = window?.backingScaleFactor ?? 2
    let plain = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: nil)?
      .withSymbolConfiguration(Self.configuration)
    if let progress, #available(macOS 26, *),
      let image = NSImage(systemSymbolName: "arrow.down.circle", variableValue: progress, accessibilityDescription: nil)?
        .withSymbolConfiguration(
          Self.configuration.applying(NSImage.SymbolConfiguration(paletteColors: [tint, .controlAccentColor]))
            .applying(NSImage.SymbolConfiguration(variableValueMode: .draw)))
    {
      // The symbol draws its own ring up to the progress (Variable Draw):
      // the arrow in the button's grey, the ring in the accent colour.
      var rect = SymbolView.frame(of: image, in: bounds, scale: scale)
      if let symbol = image.cgImage(forProposedRect: &rect, context: nil, hints: [.ctm: AffineTransform(scale: scale)])
      {
        context.saveGState()
        context.translateBy(x: 0, y: rect.maxY + rect.minY)
        context.scaleBy(x: 1, y: -1)
        context.draw(symbol, in: rect)
        context.restoreGState()
      }
    } else if let plain {
      let rect = SymbolView.frame(of: plain, in: bounds, scale: scale)
      // Upright in this flipped view.
      context.saveGState()
      context.translateBy(x: 0, y: rect.maxY + rect.minY)
      context.scaleBy(x: 1, y: -1)
      SymbolView.draw(plain, color: tint, in: rect, scale: scale, context: context)
      context.restoreGState()
      if let progress {
        // Variable Draw needs macOS 26, and the symbol has no variable layers
        // before it, so macOS 15 draws the progress over the ring: 18 pt
        // across with a stroke of about 1.75 pt.
        let diameter = Metrics.Footer.glyphSize - 1.75
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let path = NSBezierPath()
        path.appendArc(
          withCenter: centre, radius: diameter / 2, startAngle: -90, endAngle: -90 + 360 * progress, clockwise: false)
        path.lineWidth = 2
        path.lineCapStyle = .round
        NSColor.controlAccentColor.setStroke()
        path.stroke()
      }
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
