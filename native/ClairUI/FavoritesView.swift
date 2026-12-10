// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The profile's favorites between the URL field and the Space header
/// (favorites spec, add-pinned-tabs-and-favorites D11, migrate-sidebar-to-appkit
/// D19): the grid of tiles, the "Drag to add Favorites" box while it has none,
/// or the drop zone a drag opens once the box is gone (show-favorites-drop-zone).
///
/// It takes the drags of rows and tiles: over it a drag turns into the tile
/// it would become, the size of the slot it would take, as in Arc, and the
/// tiles make room for it. Its tiles' drags start here too.
final class FavoritesView: NSView, NSDraggingSource {
  /// What the favorites show.
  enum Section: Equatable {
    /// Nothing: a profile without pins, or the New Space form.
    case none
    /// `count` tiles, and the slot a drag over them would take.
    case grid(count: Int, slot: Int?)
    /// The "Drag to add Favorites" box.
    case hint
    /// No favorites and the box dismissed: a drag above the Space header
    /// opens the drop zone.
    case dropZone(isOpen: Bool)

    @MainActor
    static func of(_ model: BrowserWindowModel) -> Section {
      guard model.showsPins && model.newSpaceForm == nil else { return .none }
      // A favorited split is one tile (add-split-view D10).
      if !model.favoriteItems.isEmpty { return .grid(count: model.favoriteItems.count, slot: model.favoritesDropSlot) }
      if model.showsFavoritesHint { return .hint }
      return .dropZone(isOpen: model.favoritesDropZoneOpen)
    }

    /// Whether it takes room in the sidebar's stack, between the URL field
    /// and the Space header.
    var isShown: Bool {
      switch self {
      case .grid, .hint, .dropZone(isOpen: true): true
      case .none, .dropZone(isOpen: false): false
      }
    }

    /// The room it takes in the sidebar's stack, `width` wide.
    func stackHeight(width: CGFloat) -> CGFloat {
      switch self {
      case .grid(let count, let slot):
        FavoritesLayout(count: count + (slot == nil ? 0 : 1), width: width).height
      case .hint, .dropZone(isOpen: true):
        FavoritesBoxView.sectionHeight(width: max(0, width - 2 * FavoritesLayout.inset))
      case .none, .dropZone(isOpen: false): 0
      }
    }

    /// The view's height below `top`: the drop zone's opener reaches down to
    /// the Space header while the zone is closed.
    func viewHeight(width: CGFloat) -> CGFloat {
      self == .dropZone(isOpen: false) ? FavoritesView.openerGap : stackHeight(width: width)
    }
  }

  /// Under the URL field down to the Space header, where a drag opens the
  /// drop zone too: the room above the list while no favorites show.
  static let openerGap: CGFloat = 9
  /// How fast the tiles make room: `SpringProgress`'s spring over 0.15 s.
  static let roomDuration: CGFloat = 0.15
  /// How long a dropped favorite may take to arrive before the zone closes
  /// anyway.
  static let dropWait: TimeInterval = 1

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private(set) var section: Section = .none

  private let grid = ElementView(.group, identifier: "clair.favorites")
  /// The tiles, in order.
  private(set) var tiles: [FavoriteTileView] = []
  private(set) var box: FavoritesBoxView?
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }
  /// The tiles making room for a drag, or closing it again.
  private lazy var roomSpring = SpringProgress(self, duration: Self.roomDuration) { [weak self] in
    self?.needsLayout = true
  }
  /// Where each tile was as the room last changed, by its item's ID.
  private var roomStart: [String: CGRect] = [:]
  /// The slot the tiles last made room for.
  private var shownSlot: Int?

  /// What a drag over the view carries.
  private var dragItem: SidebarDragItem?
  /// Each dragging item's own image and its frame from the pointer, to put
  /// back if the drag leaves.
  private var originals: [Int: (offset: CGPoint, size: CGSize, components: [NSDraggingImageComponent])] = [:]
  /// The tile the drag shows, by slot size, so it's drawn once per size.
  private var lifted: (size: CGSize, image: NSImage)?
  /// A drop on the favorites, until its favorite arrives.
  private var dropTimer: Timer?

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    registerForDraggedTypes([SidebarDragItem.pasteboardType])
    NotificationCenter.default.addObserver(
      self, selector: #selector(sidebarDragEnded), name: SidebarDragItem.dragEnded, object: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
    // As the root's slot: no frames out of a window.
    if window == nil { roomSpring.finish() }
  }

  // MARK: The model

  private func update() {
    let section = Section.of(model)
    self.section = section
    // The zone closes once a favorite is there, and the room once the grid
    // goes.
    var isDropZone = false
    if case .dropZone = section { isDropZone = true }
    if model.favoritesDropZoneOpen && !isDropZone {
      model.favoritesDropZoneOpen = false
      endDropWait()
    }
    if case .grid(_, let slot) = section {
      showTiles(slot: slot)
    } else {
      if model.favoritesDropSlot != nil { model.favoritesDropSlot = nil }
      showTiles(slot: nil, items: [])
    }
    switch section {
    case .hint: showBox(isDropZone: false)
    case .dropZone(isOpen: true): showBox(isDropZone: true)
    case .none, .grid, .dropZone(isOpen: false):
      box?.removeFromSuperview()
      box = nil
    }
    box?.isWindowKey = model.isWindowKey
    invalidateIntrinsicContentSize()
    needsLayout = true
  }

  /// The room it takes in the sidebar's column.
  override var intrinsicContentSize: NSSize {
    NSSize(width: NSView.noIntrinsicMetric, height: section.stackHeight(width: bounds.width))
  }

  private func showBox(isDropZone: Bool) {
    guard box?.isDropZone != isDropZone else { return }
    box?.removeFromSuperview()
    let box = FavoritesBoxView(isDropZone: isDropZone) { [weak actions] in actions?.dismissFavoritesHint() }
    addSubview(box)
    self.box = box
  }

  private func showTiles(slot: Int?, items: [any ClairPinnedItem]? = nil) {
    let items = items ?? model.favoriteItems
    let highlighted = model.highlightedTab
    var old = Dictionary(tiles.compactMap { tile in tile.content.map { ($0.id, tile) } }, uniquingKeysWith: { a, _ in a })
    var shown: [FavoriteTileView] = []
    for item in items {
      guard let content = content(of: item, highlighted: highlighted) else { continue }
      let tile = old.removeValue(forKey: content.id) ?? makeTile()
      tile.show(content)
      shown.append(tile)
    }
    for tile in old.values { tile.removeFromSuperview() }
    tiles = shown
    // In order, which VoiceOver reads them in.
    if !grid.subviews.elementsEqual(shown, by: ===) { grid.subviews = shown }
    if shown.isEmpty {
      grid.removeFromSuperview()
    } else if grid.superview == nil {
      addSubview(grid, positioned: .below, relativeTo: nil)
    }
    if slot != shownSlot {
      shownSlot = slot
      startRoomChange()
    }
  }

  private func makeTile() -> FavoriteTileView {
    let tile = FavoriteTileView()
    tile.onDrag = { [weak self] tile, event in self?.beginDrag(of: tile, with: event) }
    return tile
  }

  /// A favorite's tile, or a favorited split's.
  private func content(of item: any ClairPinnedItem, highlighted: TabID) -> FavoriteTileView.Content? {
    let actions = actions
    if let split = item.split {
      let pins = split.pins
      let tabs = pins.map { model.tab(ofPin: $0) }
      let isShown = pins.contains { $0.tabID != ClairTabIDNone && $0.tabID == highlighted }
      return FavoriteTileView.Content(
        id: PinsLogic.itemID(item),
        pages: zip(pins, tabs).map { pin, tab in
          FavoriteTileView.Page(
            title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.icon(of: pin, tab: tab),
            menu: { [weak actions] in
              PinMenus.items(
                PinsLogic.favoriteMenu(isShown: isShown, isOpen: tab != nil, isMuted: tab?.isMuted == true, inSplit: true),
                pin: pin, actions: actions)
            })
        },
        isSelected: isShown, isLoading: false, peek: nil, dragItem: .pin(pins.first?.pinID ?? ""),
        open: { [weak actions] in SplitRows.open(split, actions: actions) })
    }
    guard let pin = item.pin else { return nil }
    let tab = model.tab(ofPin: pin)
    let isSelected = pin.tabID != ClairTabIDNone && pin.tabID == highlighted
    let peek = tab.flatMap { $0.peekID == ClairTabIDNone ? nil : model.pinTabs[$0.peekID] }
    let pinID = pin.pinID
    return FavoriteTileView.Content(
      id: PinsLogic.itemID(item),
      pages: [
        FavoriteTileView.Page(
          title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.icon(of: pin, tab: tab),
          menu: { [weak actions] in
            PinMenus.items(
              PinsLogic.favoriteMenu(isShown: isSelected, isOpen: tab != nil, isMuted: tab?.isMuted == true), pin: pin,
              actions: actions)
          })
      ],
      isSelected: isSelected, isLoading: tab?.isLoading == true, peek: peek, dragItem: .pin(pinID),
      open: { [weak actions] in actions?.openPin(pinID) })
  }

  // MARK: Layout

  /// The tiles slide to make room, from wherever they are now.
  private func startRoomChange() {
    roomStart = Dictionary(
      tiles.compactMap { tile in tile.content.map { ($0.id, tile.frame) } }, uniquingKeysWith: { a, _ in a })
    roomSpring.go(to: 0, animated: false)
    // A window out of sight may never draw the frames that end it.
    roomSpring.go(to: 1, animated: window?.isVisible == true)
  }

  override func layout() {
    super.layout()
    let width = bounds.width
    if case .grid(let count, let slot) = section {
      let room = slot.map { min($0, count) }
      let layout = FavoritesLayout(count: count + (room == nil ? 0 : 1), width: width)
      grid.frame = NSRect(x: 0, y: 0, width: width, height: layout.height)
      let progress = roomSpring.value
      for (index, tile) in tiles.enumerated() {
        let target = layout.frame(of: room.map { index >= $0 ? index + 1 : index } ?? index)
        var frame = target
        if progress != 1, let id = tile.content?.id, let start = roomStart[id] {
          frame = CGRect(
            x: start.minX + (target.minX - start.minX) * progress, y: start.minY + (target.minY - start.minY) * progress,
            width: start.width + (target.width - start.width) * progress,
            height: start.height + (target.height - start.height) * progress)
        }
        tile.layoutFrame = frame
        tile.frame = onPixels(frame)
      }
    }
    box?.frame = NSRect(
      x: FavoritesLayout.inset, y: FavoritesBoxView.topInset, width: max(0, width - 2 * FavoritesLayout.inset),
      height: FavoritesBoxView.height(width: max(0, width - 2 * FavoritesLayout.inset)))
  }

  override func setFrameSize(_ newSize: NSSize) {
    let widthChanged = newSize.width != frame.width
    super.setFrameSize(newSize)
    // The box's height follows its width.
    if widthChanged { invalidateIntrinsicContentSize() }
    needsLayout = true
  }

  // MARK: Clicks

  /// Only the tiles and the box take clicks: between them, the sidebar
  /// behind moves the window, and above the box, the top row's controls take
  /// them.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point), hit !== self, hit !== grid else { return nil }
    return hit
  }

  // MARK: Drops

  /// Where a drop at a point lands.
  private enum DropPlace: Equatable {
    /// Among the tiles, at this slot.
    case slot(Int)
    /// The box, or the open drop zone, as the first favorite.
    case box
    /// Above the Space header, which opens the drop zone, and above it once
    /// it's open; a drop there is the first favorite too.
    case opener
  }

  private func place(at point: NSPoint) -> DropPlace? {
    switch section {
    case .grid(let count, _):
      guard grid.frame.contains(point) else { return nil }
      return .slot(
        FavoritesLayout(count: count, width: bounds.width)
          .dropIndex(at: CGPoint(x: point.x - grid.frame.minX, y: point.y - grid.frame.minY)))
    case .hint:
      guard let box, box.frame.contains(point) else { return nil }
      return .box
    case .dropZone(let isOpen):
      if isOpen, let box {
        let area = FavoritesBoxView.dropArea(in: box.frame.size, isDropZone: true)
          .offsetBy(dx: box.frame.minX, dy: box.frame.minY)
        if area.contains(point) { return .box }
      }
      // Above the view too, where its opener reaches up over the top.
      let end = isOpen ? FavoritesBoxView.topInset - FavoritesBoxView.dropZoneOvershoot : Self.openerGap
      return point.y < end ? .opener : nil
    case .none:
      return nil
    }
  }

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    // Only Clair's own drags, which say when they end and so close the zone:
    // another app's has no source here.
    dragItem = sender.draggingSource == nil ? nil : SidebarDragItem(sender.draggingPasteboard)
    originals = [:]
    lifted = nil
    // A new drag of Clair's: the zone stays open for it until it ends.
    if dragItem != nil { endDropWait() }
    return dragUpdated(sender)
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    dragUpdated(sender)
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    if let sender { restore(sender) }
    setTarget(nil)
  }

  /// Not passed on: `NSView` has no form of its own.
  override func draggingEnded(_ sender: any NSDraggingInfo) {
    dragItem = nil
    originals = [:]
    setTarget(nil)
  }

  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    guard let item = dragItem, let place = place(at: convert(sender.draggingLocation, from: nil)) else {
      return false
    }
    setTarget(nil)
    switch place {
    case .slot(let slot):
      actions?.drop(item, on: .favorites(slot))
    case .box, .opener:
      // The zone stays until its favorite arrives, or a while.
      if case .dropZone(isOpen: true) = section { waitForDrop() }
      actions?.drop(item, on: .favorites(0))
    }
    return true
  }

  private func dragUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    guard let item = dragItem else { return [] }
    let point = convert(sender.draggingLocation, from: nil)
    let place = place(at: point)
    setTarget(place)
    switch place {
    case .slot(let slot):
      guard case .grid(let count, _) = section else { return [] }
      let size = FavoritesLayout(count: count + 1, width: bounds.width).frame(of: slot).size
      morph(sender, at: point, into: liftedImage(of: item, size: size))
    case .box:
      // Over the drop zone, Arc's drag shows a square tile.
      let width = section == .hint ? box?.frame.width ?? 0 : FavoritesLayout.tileHeight
      morph(sender, at: point, into: liftedImage(of: item, size: CGSize(width: width, height: FavoritesLayout.tileHeight)))
    case .opener:
      restore(sender)
      if section == .dropZone(isOpen: false) { model.favoritesDropZoneOpen = true }
    case nil:
      restore(sender)
      return []
    }
    // A move, which every sidebar drag allows, draws no badge.
    return sender.draggingSourceOperationMask.contains(.move) ? .move : .generic
  }

  /// Shows where a drag is: the slot the tiles make room for, or the box
  /// under it.
  private func setTarget(_ place: DropPlace?) {
    var slot: Int?
    if case .slot(let index) = place { slot = index }
    if model.favoritesDropSlot != slot { model.favoritesDropSlot = slot }
    box?.isTargeted = place == .box
  }

  private func liftedImage(of item: SidebarDragItem, size: CGSize) -> NSImage? {
    if let lifted, lifted.size == size { return lifted.image }
    guard size.width > 0, size.height > 0 else { return nil }
    let image = FavoriteTileView.liftedImage(
      icons: model.icons(of: item), size: size, scale: window?.backingScaleFactor ?? 2, appearance: effectiveAppearance)
    lifted = (size, image)
    return image
  }

  /// Shows `image`, centred on the pointer, for every dragging item.
  private func morph(_ sender: any NSDraggingInfo, at point: CGPoint, into image: NSImage?) {
    guard let image else { return }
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

  /// Puts each dragging item's own image back, as far from the pointer as
  /// it was.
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

  /// A sidebar drag ended, in any window, dropped or not: the drop zone
  /// closes (show-favorites-drop-zone D2), unless a favorite dropped on it
  /// is on its way.
  @objc private func sidebarDragEnded() {
    dragItem = nil
    originals = [:]
    setTarget(nil)
    if dropTimer == nil, model.favoritesDropZoneOpen { model.favoritesDropZoneOpen = false }
  }

  private func waitForDrop() {
    dropTimer?.invalidate()
    let timer = Timer(timeInterval: Self.dropWait, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        self.endDropWait()
        if self.model.favoritesDropZoneOpen { self.model.favoritesDropZoneOpen = false }
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    dropTimer = timer
  }

  private func endDropWait() {
    dropTimer?.invalidate()
    dropTimer = nil
  }

  // MARK: Dragging a tile

  /// Lifts `tile`: the view is the drag source, the tile stays where it is
  /// until the drop, and the image is the tile as it's drawn.
  private func beginDrag(of tile: FavoriteTileView, with event: NSEvent) {
    guard let content = tile.content else { return }
    let pasteboardItem = NSPasteboardItem()
    pasteboardItem.setString(content.dragItem.payload, forType: SidebarDragItem.pasteboardType)
    let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem)
    draggingItem.setDraggingFrame(convert(tile.bounds, from: tile), contents: tile.snapshot())
    let session = beginDraggingSession(with: [draggingItem], event: event, source: self)
    session.animatesToStartingPositionsOnCancelOrFail = true
    session.draggingFormation = .none
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    // Within Clair only: the favorites, the sidebar's lists and the page's
    // split.
    context == .withinApplication ? [.move, .generic] : []
  }

  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    SidebarDragItem.endDrag()
    for tile in tiles { tile.updateHover() }
  }
}

/// Where a drag above the Space header opens the favorites' drop zone, as in
/// Arc (show-favorites-drop-zone D1): over the sidebar's top, down to the
/// favorites' bottom, and past the closed zone's room to the Space header.
/// It takes only drags, which the favorites handle as their own, and lets
/// every click through.
final class FavoritesOpenerView: NSView {
  private weak var favorites: FavoritesView?

  init(favorites: FavoritesView) {
    self.favorites = favorites
    super.init(frame: .zero)
    registerForDraggedTypes([SidebarDragItem.pasteboardType])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override func isAccessibilityElement() -> Bool { false }

  override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
    favorites?.draggingEntered(sender) ?? []
  }

  override func draggingUpdated(_ sender: any NSDraggingInfo) -> NSDragOperation {
    favorites?.draggingUpdated(sender) ?? []
  }

  override func draggingExited(_ sender: (any NSDraggingInfo)?) {
    favorites?.draggingExited(sender)
  }

  override func draggingEnded(_ sender: any NSDraggingInfo) {
    favorites?.draggingEnded(sender)
  }

  override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
    favorites?.performDragOperation(sender) ?? false
  }
}

extension SidebarDragItem {
  /// Posted when a drag of a row or a tile ends, dropped or not, anywhere:
  /// every sidebar drag starts in AppKit, which says so.
  static let dragEnded = Notification.Name("ClairSidebarDragEnded")

  /// Tells every window that a sidebar drag ended.
  @MainActor
  static func endDrag() {
    NotificationCenter.default.post(name: dragEnded, object: nil)
  }
}
