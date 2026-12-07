// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

// MARK: The divider (add-split-view design D3)

/// The gap between a split's panes: a grabber, the resize pointer, a drag
/// that resizes the panes, reporting the divider's centre in the page area,
/// and a double-click that centres it. The grabber stays faint until the
/// pointer is over the divider or drags it.
final class SplitDividerView: NSView {
  /// The divider moved to `x`, from the page area's leading edge; `done` on
  /// the drag's last step.
  var onDrag: ((CGFloat, _ done: Bool) -> Void)?
  /// The divider was double-clicked.
  var onDoubleClick: (() -> Void)?
  /// The page area's leading edge, in the divider's superview.
  var areaMinX: CGFloat = 0

  private let grabber = DynamicFillView(color: SplitDividerView.grabberColor)
  private var dragOffset: CGFloat = 0
  private var isHovered = false
  private var isDragging = false

  /// The grabber under the pointer; it rests at about the colour it always
  /// had, and darkens more under the pointer.
  static let grabberColor = NSColor(name: "clair.splitGrabber") { appearance in
    appearance.isDark ? NSColor(white: 1, alpha: 0.4) : NSColor(white: 0, alpha: 0.3)
  }
  static let grabberSize = CGSize(width: 3, height: 32)
  /// The grabber's opacity while the pointer is elsewhere, and under it.
  static let restingAlpha: CGFloat = 0.25
  static let activeAlpha: CGFloat = 1

  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    grabber.wantsLayer = true
    grabber.layer?.cornerRadius = Self.grabberSize.width / 2
    grabber.alphaValue = Self.restingAlpha
    addSubview(grabber)
    setAccessibilityElement(true)
    setAccessibilityRole(.splitter)
    setAccessibilityLabel(
      String(
        localized: "Split view divider", bundle: #bundle,
        comment: "VoiceOver label of the bar between the pages of a split view, which you drag to resize them."))
    setAccessibilityIdentifier("clair.splitDivider")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// The grabber's opacity now, for tests.
  var grabberAlpha: CGFloat { grabber.alphaValue }

  override func layout() {
    super.layout()
    grabber.frame = CGRect(
      x: (bounds.width - Self.grabberSize.width) / 2, y: (bounds.height - Self.grabberSize.height) / 2,
      width: Self.grabberSize.width, height: Self.grabberSize.height)
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    for area in trackingAreas { removeTrackingArea(area) }
    addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
  }

  override func mouseEntered(with event: NSEvent) {
    isHovered = true
    updateGrabber()
  }

  override func mouseExited(with event: NSEvent) {
    isHovered = false
    updateGrabber()
  }

  override func resetCursorRects() {
    addCursorRect(bounds, cursor: .resizeLeftRight)
  }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2 {
      // The second click centres the divider; it doesn't drag it.
      isDragging = false
      onDoubleClick?()
      return
    }
    let point = convert(event.locationInWindow, from: nil)
    dragOffset = point.x - bounds.midX
    isDragging = true
    updateGrabber()
  }

  override func mouseDragged(with event: NSEvent) {
    guard isDragging else { return }
    report(event, done: false)
  }

  override func mouseUp(with event: NSEvent) {
    let wasDragging = isDragging
    isDragging = false
    if wasDragging {
      report(event, done: true)
    }
    isHovered = bounds.contains(convert(event.locationInWindow, from: nil))
    updateGrabber()
  }

  private func report(_ event: NSEvent, done: Bool) {
    guard let superview else { return }
    let x = superview.convert(event.locationInWindow, from: nil).x - dragOffset - areaMinX
    onDrag?(x, done)
  }

  /// Fades the grabber to its full colour under the pointer or a drag, and
  /// back.
  private func updateGrabber() {
    let alpha = isHovered || isDragging ? Self.activeAlpha : Self.restingAlpha
    guard grabber.alphaValue != alpha else { return }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.15
      grabber.animator().alphaValue = alpha
    }
  }
}

/// Moves a split's divider to a ratio with the sidebar's spring, a frame at
/// a time. `onStep` takes each ratio, `done` with the last, and returns
/// whether to go on.
final class SplitRatioAnimator: NSObject {
  private var spring = SpringValue(0.5)
  private var link: CADisplayLink?
  private var onStep: ((CGFloat, _ done: Bool) -> Bool)?

  func animate(
    in view: NSView, from start: CGFloat, to target: CGFloat, onStep: @escaping (CGFloat, _ done: Bool) -> Bool
  ) {
    spring = SpringValue(start)
    spring.animate(to: target, at: CACurrentMediaTime())
    self.onStep = onStep
    guard link == nil else { return }
    let link = view.displayLink(target: self, selector: #selector(step))
    link.add(to: .main, forMode: .common)
    self.link = link
  }

  /// Stops where it is, as when the user drags the divider.
  func stop() {
    link?.invalidate()
    link = nil
    onStep = nil
  }

  @objc private func step(_ link: CADisplayLink) {
    let moving = spring.step(at: CACurrentMediaTime())
    let goesOn = onStep?(moving ? spring.value : spring.target, !moving) ?? false
    if !moving || !goesOn {
      stop()
    }
  }
}

// MARK: Dragging a tab onto the page (D8)

/// Takes a sidebar row or tile dragged over the page: the half or pane under
/// it becomes a drop zone, the drag turns into Arc's portrait card, and a
/// drop makes or changes the split. Clicks go through it to the page.
final class PageDropView: NSView {
  /// The zone under `point`, in the view, for `item`, or nil where a drop
  /// does nothing.
  var zone: ((SidebarDragItem, CGPoint) -> SplitLogic.DropZone?)?
  /// The favicon and title of what's dragged.
  var describe: ((SidebarDragItem) -> (icon: NSImage?, title: String))?
  /// The zone the drag is over, or nil once it leaves or drops.
  var onTarget: ((SplitLogic.DropZone?) -> Void)?
  var onDrop: ((SidebarDragItem, SplitLogic.DropZone) -> Void)?

  private let zoneView = DropZoneView()
  private var item: SidebarDragItem?
  private var current: SplitLogic.DropZone?
  private var originals: [Int: (offset: CGPoint, size: CGSize, components: [NSDraggingImageComponent])] = [:]
  private var card: NSImage?

  /// The zone's frame in the view for a zone, set by the window's layout.
  var zoneFrame: ((SplitLogic.DropZone) -> CGRect)?

  override init(frame: NSRect) {
    super.init(frame: frame)
    registerForDraggedTypes([NSPasteboard.PasteboardType(SidebarDragItem.type.identifier)])
    zoneView.isHidden = true
    addSubview(zoneView)
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func layout() {
    super.layout()
    if let current, let frame = zoneFrame?(current) {
      zoneView.frame = frame
    }
  }

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    let payload = sender.draggingPasteboard.string(
      forType: NSPasteboard.PasteboardType(SidebarDragItem.type.identifier))
    item = payload.flatMap(SidebarDragItem.init(payload:))
    originals = [:]
    card = nil
    return update(sender)
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    update(sender)
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    if let sender { restore(sender) }
    setZone(nil)
  }

  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    guard let item, let current else { return false }
    setZone(nil)
    onDrop?(item, current)
    return true
  }

  override func draggingEnded(_ sender: any NSDraggingInfo) {
    item = nil
    originals = [:]
    setZone(nil)
  }

  private func setZone(_ zone: SplitLogic.DropZone?) {
    guard zone != current else { return }
    current = zone
    onTarget?(zone)
    if let zone, let frame = zoneFrame?(zone) {
      zoneView.frame = frame
      zoneView.isHidden = false
    } else {
      zoneView.isHidden = true
    }
  }

  private func update(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard let item else { return [] }
    let point = convert(sender.draggingLocation, from: nil)
    guard let zone = zone?(item, point) else {
      restore(sender)
      setZone(nil)
      return []
    }
    setZone(zone)
    morph(sender, at: point)
    return sender.draggingSourceOperationMask.contains(.move) ? .move : .generic
  }

  /// Arc's portrait card: the favicon above the title, on a white card.
  private func cardImage() -> NSImage? {
    if let card { return card }
    guard let item, let description = describe?(item) else { return nil }
    card = DraggedPageCard.image(
      icon: description.icon, title: description.title, scale: window?.backingScaleFactor ?? 2,
      appearance: effectiveAppearance)
    return card
  }

  private func morph(_ sender: any NSDraggingInfo, at point: CGPoint) {
    guard let image = cardImage() else { return }
    sender.enumerateDraggingItems(
      options: [], for: self, classes: [NSPasteboardItem.self], searchOptions: [:]
    ) { [self] draggingItem, index, _ in
      if originals[index] == nil {
        let frame = draggingItem.draggingFrame
        originals[index] = (
          CGPoint(x: frame.minX - point.x, y: frame.minY - point.y), frame.size, draggingItem.imageComponents ?? []
        )
      }
      let size = image.size
      draggingItem.setDraggingFrame(
        NSRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
        contents: image)
    }
  }

  private func restore(_ sender: any NSDraggingInfo) {
    guard !originals.isEmpty else { return }
    let point = convert(sender.draggingLocation, from: nil)
    sender.enumerateDraggingItems(
      options: [], for: self, classes: [NSPasteboardItem.self], searchOptions: [:]
    ) { [self] draggingItem, index, _ in
      guard let original = originals[index] else { return }
      let components = original.components
      draggingItem.draggingFrame = NSRect(
        origin: CGPoint(x: point.x + original.offset.x, y: point.y + original.offset.y), size: original.size)
      draggingItem.imageComponentsProvider = { components }
    }
    originals = [:]
  }
}

/// The drop zone: the accent colour at low opacity with a 2 pt accent
/// border, as Arc's (arc-reference/README.md, "Dragging a tab onto the
/// page").
final class DropZoneView: NSView {
  override init(frame: NSRect) {
    super.init(frame: frame)
    wantsLayer = true
    layer?.cornerRadius = PageCardView.cornerRadius
    layer?.cornerCurve = .continuous
    layer?.borderWidth = 2
    updateColors()
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityIdentifier("clair.splitDropZone")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    updateColors()
  }

  private func updateColors() {
    effectiveAppearance.performAsCurrentDrawingAppearance {
      layer?.borderColor = NSColor.controlAccentColor.cgColor
      layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.06).cgColor
    }
  }
}

/// A tab dragged over the page, as Arc draws it: a white portrait card with
/// the favicon above the title in bold, drawn into an image for the drag
/// (migrate-window-to-appkit D15).
enum DraggedPageCard {
  static let cornerRadius: CGFloat = 14
  static let padding: CGFloat = 16
  /// The favicon's box, and the favicon in it.
  static let iconBox: CGFloat = 18
  static let iconSize: CGFloat = 16
  /// Between the favicon's box and the title.
  static let spacing: CGFloat = 14
  static let maximumLines = 3
  static let font = NSFont.systemFont(ofSize: 13, weight: .bold)

  /// The card for a page with `icon` and `title`, in `appearance`, as an
  /// image of `SplitLogic.dragCardSize` with `scale` pixels to the point.
  static func image(icon: NSImage?, title: String, scale: CGFloat, appearance: NSAppearance) -> NSImage {
    let size = SplitLogic.dragCardSize
    let width = Int((size.width * scale).rounded()), height = Int((size.height * scale).rounded())
    guard
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return NSImage(size: size) }
    // In points from the top-leading corner, as the card is laid out.
    context.scaleBy(x: scale, y: scale)
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    let previous = NSGraphicsContext.current
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
    appearance.performAsCurrentDrawingAppearance {
      draw(icon: icon, title: title, in: CGRect(origin: .zero, size: size), scale: scale, context: context)
    }
    NSGraphicsContext.current = previous
    guard let image = context.makeImage() else { return NSImage(size: size) }
    return NSImage(cgImage: image, size: size)
  }

  private static func draw(icon: NSImage?, title: String, in card: CGRect, scale: CGFloat, context: CGContext) {
    let isDark = NSAppearance.currentDrawing().isDark
    context.addPath(CGPath.continuousRoundedRect(card, cornerRadius: cornerRadius))
    context.setFillColor((isDark ? NSColor.sRGBGrey(0.2) : .white).cgColor)
    context.fillPath()
    // The title, centred on up to three lines, then the favicon's box and
    // the title as one column in the middle of the card's padding.
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    let text = NSTextStorage(
      string: title,
      attributes: [.font: font, .foregroundColor: isDark ? NSColor.white : .black, .paragraphStyle: paragraph])
    let layout = NSLayoutManager()
    text.addLayoutManager(layout)
    let room = card.insetBy(dx: padding, dy: padding)
    let container = NSTextContainer(size: NSSize(width: room.width, height: .greatestFiniteMagnitude))
    container.lineFragmentPadding = 0
    container.lineBreakMode = .byTruncatingTail
    container.maximumNumberOfLines = maximumLines
    layout.addTextContainer(container)
    layout.ensureLayout(for: container)
    // As wide as its widest line, in whole pixels, and centred on the card
    // as SwiftUI placed it, with each line centred in that width.
    let used = layout.usedRect(for: container).size
    let textWidth = (used.width * scale).rounded(.up) / scale
    let textHeight = (used.height * scale).rounded(.up) / scale
    container.size = NSSize(width: textWidth, height: .greatestFiniteMagnitude)
    layout.ensureLayout(for: container)
    let pixel = { (value: CGFloat) in (value * scale + 0.5).rounded(.down) / scale }
    let top = room.minY + (room.height - (iconBox + spacing + textHeight)) / 2
    let box = CGRect(x: card.midX - iconBox / 2, y: top, width: iconBox, height: iconBox)
    drawIcon(icon, in: box, scale: scale, context: context)
    layout.drawGlyphs(
      forGlyphRange: layout.glyphRange(for: container),
      at: NSPoint(x: pixel(card.midX - textWidth / 2), y: pixel(box.maxY + spacing)))
    // The storage owns its layout manager, not the other way round.
    withExtendedLifetime(text) {}
  }

  /// The favicon in the middle of `box`, or the globe that stands for one.
  private static func drawIcon(_ icon: NSImage?, in box: CGRect, scale: CGFloat, context: CGContext) {
    let pixel = { (value: CGFloat) in (value * scale + 0.5).rounded(.down) / scale }
    if let icon {
      NSGraphicsContext.current?.imageInterpolation = .high
      icon.draw(
        in: CGRect(
          x: pixel(box.midX - iconSize / 2), y: pixel(box.midY - iconSize / 2), width: iconSize, height: iconSize),
        from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
      return
    }
    guard
      let globe = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)?
        .withSymbolConfiguration(
          NSImage.SymbolConfiguration(pointSize: iconSize * PageIconView.pinGlobeShare, weight: .regular))
    else { return }
    SymbolView.draw(
      globe, color: .secondaryLabelColor, in: SymbolView.frame(of: globe, in: box, scale: scale), scale: scale,
      context: context)
  }
}

// MARK: The sidebar's split rows (add-split-view design D2, D10)

/// What a split's row in Today or the pinned section shows.
@MainActor
enum SplitRows {
  /// A Today split's row, its chips in pane order. A chip holding a pinned
  /// tab's or favorite's page has that pin's menu.
  static func today(
    _ tab: any ClairTab, model: BrowserWindowModel, highlighted: TabID, moveTargets: [any ClairSpace],
    actions: (any SidebarActions)?
  ) -> SplitCell.Content {
    let panes = TabListLogic.panes(of: tab, in: model.allTabs).map { [$0.leading, $0.trailing] } ?? [tab]
    let pages = panes.map { pane in
      SplitChipPage.editable(
        title: SplitLogic.title(of: pane), icon: pane.favicon, tab: pane, pin: model.pin(ofTab: pane.tabID),
        renaming: model.renaming)
    }
    let tabID = tab.tabID
    let focusedIndex = model.shownSplit.flatMap { split in
      panes.contains { $0.tabID == split.paneIDs[split.focusedIndex] } ? split.focusedIndex : nil
    }
    return SplitCell.Content(
      pages: pages, isActive: panes.contains { $0.tabID == highlighted }, isWindowKey: model.isWindowKey,
      button: nil,
      onActivate: { [weak actions] in actions?.showSplit(of: tabID) },
      onButton: {},
      // Each chip's × closes its page only, as a pane's × does.
      onChipClose: { [weak actions] index in actions?.close(tab: panes[index].tabID) },
      focusedIndex: focusedIndex,
      menuItems: { [weak actions] index in
        let page = pages[index]
        guard let pane = page.tab else { return [] }
        if let pin = page.pin {
          return pin.isFavorite
            ? PinMenus.items(
              PinsLogic.favoriteMenu(isShown: true, isOpen: true, isMuted: pane.isMuted, inSplit: true), pin: pin,
              actions: actions)
            : PinMenus.pinnedItems(pin: pin, tab: pane, moveTargets: moveTargets, actions: actions, inSplit: true)
        }
        return TabMenus.items(
          tab: pane, canPin: model.showsPins, moveTargets: moveTargets, actions: actions, inSplit: true)
      },
      onRenameEnd: { [weak actions] row, change in actions?.endRenaming(row, change: change) })
  }

  /// A pinned split's row: its pages' titles from when they were last open,
  /// − while selected and × otherwise (split-view spec, "The pinned split
  /// row").
  static func pinned(
    _ split: any ClairPinnedSplit, model: BrowserWindowModel, highlighted: TabID, moveTargets: [any ClairSpace],
    actions: (any SidebarActions)?
  ) -> SplitCell.Content {
    let pins = split.pins
    let pages = pins.map { pin in
      let tab = model.tab(ofPin: pin)
      return SplitChipPage.editable(
        title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.icon(of: pin, tab: tab), tab: tab, pin: pin,
        renaming: model.renaming)
    }
    let isActive = pins.contains { $0.tabID != ClairTabIDNone && $0.tabID == highlighted }
    let openTab = pins.first { $0.tabID != ClairTabIDNone }?.tabID
    let firstPin = pins.first?.pinID
    return SplitCell.Content(
      pages: pages, isActive: isActive, isWindowKey: model.isWindowKey,
      button: isActive ? .closeKeepingPins : .removePin,
      onActivate: { [weak actions] in open(split, actions: actions) },
      onButton: { [weak actions] in
        if isActive, let openTab {
          actions?.closeSplit(of: openTab)
        } else if let firstPin {
          actions?.removePin(firstPin)
        }
      },
      menuItems: { [weak actions] index in
        PinMenus.pinnedItems(
          pin: pages[index].pin!, tab: pages[index].tab, moveTargets: moveTargets, actions: actions, inSplit: true)
      },
      onRenameEnd: { [weak actions] row, change in actions?.endRenaming(row, change: change) })
  }

  /// Shows an open pinned split with the pane focused last, or opens its
  /// pages: a click on its row or tile.
  static func open(_ split: any ClairPinnedSplit, actions: (any SidebarActions)?) {
    open(
      openTab: split.pins.first { $0.tabID != ClairTabIDNone }?.tabID, firstPin: split.pins.first?.pinID,
      actions: actions)
  }

  private static func open(openTab: TabID?, firstPin: PinID?, actions: (any SidebarActions)?) {
    if let openTab {
      actions?.showSplit(of: openTab)
    } else if let firstPin {
      actions?.openPin(firstPin)
    }
  }

  /// A favicon sized for a menu item, or the globe that stands for a page
  /// without one elsewhere, at the same size so titles stay aligned.
  static func menuIcon(_ image: NSImage?) -> NSImage {
    HistoryMenuBuilder.icon(image)
  }
}

extension NSMenuItem {
  /// Shows a page's favicon, or the globe, beside the title: macOS 27 hides
  /// menu item images unless they're asked to show.
  func setFavicon(_ favicon: NSImage?) {
    image = SplitRows.menuIcon(favicon)
    if #available(macOS 27, *) {
      preferredImageVisibility = .visible
    }
  }
}

/// A pin's icon in the SwiftUI views that still show one, the tab switcher
/// and the page's split drop: its favicon, a spinner while it loads without
/// one, or a globe.
struct PinIcon: View {
  let icon: NSImage?
  var isLoading = false
  let size: CGFloat

  var body: some View {
    Group {
      if isLoading && icon == nil {
        ProgressView().controlSize(.small)
      } else if let icon {
        Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
      } else {
        Image(systemName: "globe").font(.system(size: size * 0.8)).foregroundStyle(.secondary)
      }
    }
    .accessibilityElement()
    .accessibilityIdentifier("clair.tabFavicon")
  }
}
