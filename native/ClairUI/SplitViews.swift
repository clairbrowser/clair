// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

// MARK: The divider (add-split-view design D3)

/// Moves a split's divider to a ratio with the sidebar's spring, a frame at
/// a time. `onStep` takes each ratio, `done` with the last, and returns
/// whether to go on. The panes' split view doesn't animate its divider in
/// an animation group (adopt-idiomatic-appkit-window D4, as built), so this
/// steps `setPosition` instead, and the pages resize in step.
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

  /// Whether it's moving the divider.
  var isRunning: Bool { link != nil }

  /// Takes its last step now, as the display link would at the end: for
  /// tests, which can't time a frame against the run loop's other work.
  func finishNow() {
    guard isRunning else { return }
    _ = onStep?(spring.target, true)
    stop()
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
/// it becomes a drop zone, which `onTarget` reports and the page area shows,
/// the drag turns into Arc's portrait card, and a drop makes or changes the
/// split. Clicks go through it to the page.
final class PageDropView: NSView {
  /// The zone under `point`, in the view, for `item`, or nil where a drop
  /// does nothing.
  var zone: ((SidebarDragItem, CGPoint) -> SplitLogic.DropZone?)?
  /// The favicon and title of what's dragged.
  var describe: ((SidebarDragItem) -> (icon: NSImage?, title: String))?
  /// The zone the drag is over, or nil once it leaves or drops.
  var onTarget: ((SplitLogic.DropZone?) -> Void)?
  var onDrop: ((SidebarDragItem, SplitLogic.DropZone) -> Void)?
  /// The drag left the page, or ended, without dropping on it.
  var onLeave: (() -> Void)?

  private var item: SidebarDragItem?
  private var current: SplitLogic.DropZone?
  private var originals: [Int: (offset: CGPoint, size: CGSize, components: [NSDraggingImageComponent])] = [:]
  private var card: NSImage?

  override init(frame: NSRect) {
    super.init(frame: frame)
    registerForDraggedTypes([NSPasteboard.PasteboardType(SidebarDragItem.type.identifier)])
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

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
    onLeave?()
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
    onLeave?()
  }

  private func setZone(_ zone: SplitLogic.DropZone?) {
    guard zone != current else { return }
    current = zone
    onTarget?(zone)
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
/// page"). The page area places it by constraints (adopt-idiomatic-appkit-window
/// D4).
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
    // As wide as its widest line, in whole pixels, and centred on the card,
    // with each line centred in that width.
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
    SymbolDrawing.draw(
      globe, color: .secondaryLabelColor, in: SymbolDrawing.rect(of: globe, centredIn: box, scale: scale),
      scale: scale, context: context)
  }
}

// MARK: The sidebar's split rows (add-split-view design D2, D10)

/// What a split's row in Today or the pinned section shows.
@MainActor
enum SplitRows {
  /// A Today split's row, its chips in pane order, or its name once named
  /// (split-view spec, "Naming a split"). A chip holding a pinned tab's or
  /// favorite's page has that pin's menu, whose Rename… names the split.
  static func today(
    _ tab: any ClairTab, model: BrowserWindowModel, highlighted: TabID, moveTargets: [any ClairSpace],
    actions: (any WindowActions)?
  ) -> TabListContent {
    let panes = TabListLogic.panes(of: tab, in: model.allTabs).map { [$0.leading, $0.trailing] } ?? [tab]
    let pages = panes.map { pane in
      SplitChipPage(
        title: SplitLogic.title(of: pane), icon: pane.favicon, tab: pane, pin: model.pin(ofTab: pane.tabID),
        state: model.rowState(of: pane), describe: { (SplitLogic.title(of: $0), $0.favicon) })
    }
    let tabID = tab.tabID
    let renameRow = RowRename.Row.split(tabID)
    let rename = model.renaming.flatMap { rename -> RowRename? in
      guard case .split(let renamed) = rename.row, panes.contains(where: { $0.tabID == renamed }) else { return nil }
      return rename
    }
    let renameSplit: () -> Void = { [weak actions] in
      actions?.beginRenaming(RowRename(row: renameRow, selectsAll: true, caret: nil))
    }
    let focusedIndex = model.shownSplit.flatMap { split in
      panes.contains { $0.tabID == split.paneIDs[split.focusedIndex] } ? split.focusedIndex : nil
    }
    let isActive = panes.contains { $0.tabID == highlighted }
    let menuItems = { [weak actions] (index: Int) -> [MenuBuilder.Entry] in
      let page = pages[index]
      guard let pane = page.tab else { return [] }
      if let pin = page.pin {
        return pin.isFavorite
          ? PinMenus.items(
            PinsLogic.favoriteMenu(isShown: true, isOpen: true, isMuted: pane.isMuted, inSplit: true), pin: pin,
            actions: actions, renameSplit: renameSplit)
          : PinMenus.pinnedItems(
            pin: pin, tab: pane, moveTargets: moveTargets, actions: actions, inSplit: true, renameSplit: renameSplit)
      }
      return TabMenus.items(
        tab: pane, canPin: model.showsPins, moveTargets: moveTargets, actions: actions, inSplit: true,
        renameSplit: renameSplit)
    }
    let name = panes.lazy.compactMap(\.splitName).first { !$0.isEmpty }
    if name != nil || rename != nil {
      let close: () -> Void = { [weak actions] in actions?.closeSplit(of: tabID) }
      return .namedSplit(
        NamedSplitCell.Content(
          name: name, pageCount: panes.count, isActive: isActive, isWindowKey: model.isWindowKey,
          button: .closeSplit, rename: rename, renameRow: renameRow,
          onActivate: { [weak actions] in actions?.showSplit(of: tabID) }, onButton: close, onMiddleClick: close,
          // The menu of the pane focused while the split shows, or of its
          // leading pane.
          menuItems: { menuItems(focusedIndex ?? 0) },
          onRenameEnd: { [weak actions] row, change in actions?.endRenaming(row, change: change) }))
    }
    return .split(
      SplitCell.Content(
        pages: pages, isActive: isActive, isWindowKey: model.isWindowKey,
        button: nil,
        onActivate: { [weak actions] in actions?.showSplit(of: tabID) },
        onButton: {},
        // Each chip's × closes its page only, as a pane's × does.
        onChipClose: { [weak actions] index in actions?.close(tab: panes[index].tabID) },
        focusedIndex: focusedIndex,
        menuItems: menuItems))
  }

  /// A pinned split's row: its pages' titles from when they were last open,
  /// or its name once named, − while its pages are open and × otherwise
  /// (split-view spec, "The pinned split row").
  static func pinned(
    _ split: any ClairPinnedSplit, model: BrowserWindowModel, highlighted: TabID, moveTargets: [any ClairSpace],
    actions: (any WindowActions)?
  ) -> TabListContent {
    let pins = split.pins
    let pages = pins.map { pin in
      let tab = model.tab(ofPin: pin)
      return SplitChipPage(
        title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.icon(of: pin, tab: tab), tab: tab, pin: pin,
        state: tab.map(model.rowState(of:)),
        describe: { (PinsLogic.title(of: pin, tab: $0), PinsLogic.icon(of: pin, tab: $0)) })
    }
    let isActive = pins.contains { $0.tabID != ClairTabIDNone && $0.tabID == highlighted }
    let openTab = pins.first { $0.tabID != ClairTabIDNone }?.tabID
    let firstPin = pins.first?.pinID
    let renameRow = RowRename.Row.pinnedSplit(split.pinnedSplitID)
    let rename = model.renaming?.row == renameRow ? model.renaming : nil
    let renameSplit: () -> Void = { [weak actions] in
      actions?.beginRenaming(RowRename(row: renameRow, selectsAll: true, caret: nil))
    }
    let button: SplitCell.Button = openTab != nil ? .closeKeepingPins : .removePin
    let onButton: () -> Void = { [weak actions] in
      if let openTab {
        actions?.closeSplit(of: openTab)
      } else if let firstPin {
        actions?.removePin(firstPin)
      }
    }
    let menuItems = { [weak actions] (index: Int) -> [MenuBuilder.Entry] in
      PinMenus.pinnedItems(
        pin: pages[index].pin!, tab: pages[index].tab, moveTargets: moveTargets, actions: actions, inSplit: true,
        renameSplit: renameSplit)
    }
    let name = split.name.flatMap { $0.isEmpty ? nil : $0 }
    if name != nil || rename != nil {
      let focusedIndex = model.shownSplit.flatMap { shown in
        pins.contains { $0.tabID == shown.paneIDs[shown.focusedIndex] } ? shown.focusedIndex : nil
      }
      return .namedSplit(
        NamedSplitCell.Content(
          name: name, pageCount: pins.count, isActive: isActive, isWindowKey: model.isWindowKey, button: button,
          rename: rename, renameRow: renameRow, onActivate: { [weak actions] in open(split, actions: actions) },
          onButton: onButton, menuItems: { menuItems(focusedIndex ?? 0) },
          onRenameEnd: { [weak actions] row, change in actions?.endRenaming(row, change: change) }))
    }
    return .split(
      SplitCell.Content(
        pages: pages, isActive: isActive, isWindowKey: model.isWindowKey, button: button,
        onActivate: { [weak actions] in open(split, actions: actions) }, onButton: onButton, menuItems: menuItems))
  }

  /// Shows an open pinned split with the pane focused last, or opens its
  /// pages: a click on its row or tile.
  static func open(_ split: any ClairPinnedSplit, actions: (any WindowActions)?) {
    open(
      openTab: split.pins.first { $0.tabID != ClairTabIDNone }?.tabID, firstPin: split.pins.first?.pinID,
      actions: actions)
  }

  private static func open(openTab: TabID?, firstPin: PinID?, actions: (any WindowActions)?) {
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
