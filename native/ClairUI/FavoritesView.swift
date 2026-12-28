// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The profile's favorites between the URL field and the Space header
/// (favorites spec): the grid of tiles, the "Drag to add Favorites" box while
/// it has none, or the drop zone a drag opens once the box is gone.
///
/// It takes the drags of rows and tiles: over it a drag turns into the tile
/// it would become, the size of the slot it would take, as in Arc, and the
/// tiles make room for it. Its tiles' drags start here too: a favorite dragged
/// over its own grid hides, and the slot stands in for it, so the grid keeps
/// its size.
///
/// The tiles are a grid view, whose columns follow the width and how many
/// tiles there are: `layout()` takes the column count from `FavoritesLayout`
/// for its width, before its views are laid out, and builds the rows again
/// only when the count, the tiles or the slot a drag makes room for change,
/// which settles in one more pass. The view is as tall as what it shows,
/// which the sidebar's column lets it give up, clipped, in a window too short
/// for it. It reads the model in `updateConstraints()`; the room's opening,
/// an animation, and what it writes back to the model are effects of the
/// model.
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
      // A favorited split is one tile.
      if !model.favoriteItems.isEmpty { return .grid(count: model.favoriteItems.count, slot: model.favoritesDropSlot) }
      if model.showsFavoritesHint { return .hint }
      return .dropZone(isOpen: model.favoritesDropZoneOpen)
    }

    /// Whether it takes room in the sidebar's column, between the URL field
    /// and the Space header.
    var isShown: Bool {
      switch self {
      case .grid, .hint, .dropZone(isOpen: true): true
      case .none, .dropZone(isOpen: false): false
      }
    }
  }

  /// Under the URL field down to the Space header, where a drag opens the
  /// drop zone too: the room above the list while no favorites show.
  static let openerGap: CGFloat = 9
  /// How long the tiles take to make room, with ease-out. Tests lengthen
  /// it.
  static var roomDuration: CGFloat = 0.15
  /// How long a dropped favorite may take to arrive before the zone closes,
  /// or the tiles go back, anyway.
  static let dropWait: TimeInterval = 1
  /// How firmly the view keeps its content's height: below the list's least
  /// room, which the sidebar keeps at 999, so the favorites give way before
  /// it in a window too short for both, clipped rather than in conflict.
  static let heightPriority = NSLayoutConstraint.Priority(900)

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private(set) var section: Section = .none

  /// The tiles' group, which VoiceOver reads, holding the grid.
  private let grid = ElementView(.group, identifier: "clair.favorites")
  private let tileGrid = NSGridView()
  /// The empty cell a drag's slot takes among the tiles.
  private let slotCell = NSView()
  /// The tiles, in order.
  private(set) var tiles: [FavoriteTileView] = []
  private(set) var box: FavoritesBoxView?
  /// What makes the view as tall as what it shows: the grid, the box, or
  /// nothing; one is on at a time.
  private var gridHeight: NSLayoutConstraint!
  private var boxHeight: NSLayoutConstraint?
  private var noHeight: NSLayoutConstraint!
  /// What makes each cell as wide as the first, for the rows built.
  private var equalWidths: [NSLayoutConstraint] = []
  /// The column count and the cells the grid's rows were built for.
  private var built: (columns: Int, cells: [ObjectIdentifier])?
  /// The tiles in the order they show, with the slot's cell, which
  /// `updateConstraints()` finds and `layout()` builds.
  private var cells: [NSView] = []
  /// How many times the rows were built, for tests.
  private(set) var builds = 0
  /// The room the tiles make for a drag: its slot among the other tiles, and
  /// the favorite it carries, as its tile's content names it, when it's one of
  /// them.
  private struct Room {
    let slot: Int
    let favorite: String?
    /// Whether the favorite was dropped there: its tile shows in the slot
    /// until the favorites come in that order, which the engine posts later.
    var isDropped = false
  }
  /// Set by the room's effect as the model's slot changes, so it can animate.
  private var room: Room?
  /// Follows the model for what isn't drawing or layout.
  private var effect: ModelEffect?
  /// Whether the effect has run since the view joined its window: the room
  /// it finds on its first run, in a window that was elsewhere, is where the
  /// tiles go at once.
  private var hasFollowed = false
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  /// What a drag over the view carries.
  private var dragItem: SidebarDragItem?
  /// Each dragging item's own image and its frame from the pointer, to put
  /// back if the drag leaves.
  private var originals: [Int: (offset: CGPoint, size: CGSize, components: [NSDraggingImageComponent])] = [:]
  /// The tile the drag shows, by slot size, so it's drawn once per size.
  private var lifted: (size: CGSize, image: NSImage)?
  /// A drop on the drop zone, until its favorite arrives.
  private var dropTimer: Timer?
  /// A favorite dropped on its own grid, until it's in its place.
  private var moveTimer: Timer?

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: .zero)
    // In a window too short for them, the favorites are cut at the bottom.
    clipsToBounds = true
    tileGrid.rowSpacing = FavoritesLayout.gap
    tileGrid.columnSpacing = FavoritesLayout.gap
    tileGrid.xPlacement = .fill
    tileGrid.yPlacement = .fill
    slotCell.translatesAutoresizingMaskIntoConstraints = false
    grid.addSubview(constrained: tileGrid)
    addSubview(constrained: grid)
    let inset = FavoritesLayout.inset
    gridHeight = bottomAnchor.constraint(equalTo: grid.bottomAnchor)
    gridHeight.priority = Self.heightPriority
    noHeight = heightAnchor.constraint(equalToConstant: 0)
    noHeight.priority = Self.heightPriority
    NSLayoutConstraint.activate([
      grid.leadingAnchor.constraint(equalTo: leadingAnchor), grid.trailingAnchor.constraint(equalTo: trailingAnchor),
      grid.topAnchor.constraint(equalTo: topAnchor),
      tileGrid.leadingAnchor.constraint(equalTo: grid.leadingAnchor, constant: inset),
      tileGrid.trailingAnchor.constraint(equalTo: grid.trailingAnchor, constant: -inset),
      tileGrid.topAnchor.constraint(equalTo: grid.topAnchor, constant: inset),
      tileGrid.bottomAnchor.constraint(equalTo: grid.bottomAnchor, constant: -inset), noHeight,
    ])
    grid.isHidden = true
    registerForDraggedTypes([SidebarDragItem.pasteboardType])
    NotificationCenter.default.addObserver(
      self, selector: #selector(sidebarDragEnded), name: SidebarDragItem.dragEnded, object: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window == nil {
      effect = nil
    } else if effect == nil {
      hasFollowed = false
      effect = ModelEffect { [weak self] in self?.followModel() }
    }
  }

  // MARK: The model

  /// Shows the section the model says: the tiles, the box or nothing, and
  /// makes the view as tall as it.
  override func updateConstraints() {
    let section = Section.of(model)
    self.section = section
    if case .grid = section {
      showTiles(model.favoriteItems)
    } else {
      showTiles([])
    }
    // With the slot the room effect last set. New tiles or a new slot are
    // built at once, for the width the view has, so the grid never keeps a
    // cell whose tile is gone: its empty column would ask for no width,
    // against the grid's. `layout()` builds again if the width then allows
    // another count.
    arrangeCells()
    buildIfNeeded()
    grid.isHidden = tiles.isEmpty
    switch section {
    case .hint: showBox(isDropZone: false)
    case .dropZone(isOpen: true): showBox(isDropZone: true)
    case .none, .grid, .dropZone(isOpen: false):
      box?.removeFromSuperview()
      box = nil
      boxHeight = nil
    }
    box?.isWindowKey = model.isWindowKey
    gridHeight.isActive = !tiles.isEmpty
    boxHeight?.isActive = box != nil && tiles.isEmpty
    noHeight.isActive = tiles.isEmpty && box == nil
    super.updateConstraints()
  }

  /// Builds the rows again when the columns the width allows changed, before
  /// the grid is laid out.
  override func layout() {
    buildIfNeeded()
    super.layout()
  }

  /// The tile the slot is for: the dragged or just dropped favorite's own.
  private var roomTile: FavoriteTileView? {
    room?.favorite.flatMap { favorite in tiles.first { $0.content?.id == favorite } }
  }

  /// The tile the slot stands in for: the dragged favorite's own.
  private var hiddenTile: FavoriteTileView? { room?.isDropped == true ? nil : roomTile }

  /// Puts the tiles in order, with the slot's cell among them, or the dragged
  /// favorite's own tile there.
  private func arrangeCells() {
    let tile = roomTile
    if let room, room.isDropped, tile == nil || tiles.firstIndex(where: { $0 === tile }) == room.slot {
      // It's there, or gone.
      self.room = nil
    }
    cells = tiles
    guard let room else { return }
    cells.removeAll { $0 === tile }
    cells.insert(tile ?? slotCell, at: min(room.slot, cells.count))
  }

  /// Builds the rows again when the columns the width allows or the cells
  /// changed.
  private func buildIfNeeded() {
    let columns = FavoritesLayout(count: cells.count, width: bounds.width).columns
    let ids = cells.map(ObjectIdentifier.init)
    if built?.columns != columns || built?.cells != ids {
      build(columns: columns)
      built = (columns, ids)
    }
    // Last: the grid view shows a view it's given.
    let hidden = hiddenTile
    for tile in tiles { tile.setHidden(tile === hidden) }
  }

  /// What isn't drawing or layout: the zone closes once a favorite is there,
  /// the slot goes with the grid, and the tiles make room for a drag's slot.
  private func followModel() {
    let section = Section.of(model)
    let dropZoneOpen = model.favoritesDropZoneOpen
    let dropSlot = model.favoritesDropSlot
    ModelEffect.untracked { [weak self] in
      guard let self else { return }
      var isDropZone = false
      var isGrid = false
      var slot: Int?
      switch section {
      case .dropZone: isDropZone = true
      case .grid(_, let gridSlot):
        isGrid = true
        slot = gridSlot
      case .none, .hint: break
      }
      if dropZoneOpen && !isDropZone {
        self.model.favoritesDropZoneOpen = false
        self.endDropWait()
      }
      if !isGrid && dropSlot != nil { self.model.favoritesDropSlot = nil }
      let roomSlot = self.room.flatMap { $0.isDropped ? nil : $0.slot }
      if slot != roomSlot { self.moveRoom(to: slot, animated: self.hasFollowed) }
      self.hasFollowed = true
    }
  }

  /// The tiles make room for `slot`, or close it, sliding to their places
  /// in a window that shows them, unless Reduce Motion is on. The views'
  /// frames are their new ones at once, so nothing waits for the slide to
  /// end: a change during it, or the view leaving its window, lays them out
  /// where the model says.
  private func moveRoom(to slot: Int?, animated: Bool) {
    let hidden = hiddenTile
    room = slot.map { Room(slot: $0, favorite: draggedIndex.flatMap { tiles[$0].content?.id }) }
    needsUpdateConstraints = true
    guard animated, window?.isVisible == true, !reducesMotion() else { return }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Self.roomDuration
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      context.allowsImplicitAnimation = true
      // The list below moves with the room.
      (superview ?? self).layoutSubtreeIfNeeded()
    }
    // The dragged favorite's tile hides, and shows where it goes, at once: it
    // neither fades (AppKit's "transition") nor slides there.
    for tile in [hidden, hiddenTile] {
      for key in ["transition", "position", "bounds"] { tile?.layer?.removeAnimation(forKey: key) }
    }
  }

  private func showBox(isDropZone: Bool) {
    guard box?.isDropZone != isDropZone else { return }
    box?.removeFromSuperview()
    let box = FavoritesBoxView(isDropZone: isDropZone) { [weak actions] in actions?.dismissFavoritesHint() }
    addSubview(constrained: box)
    let inset = FavoritesLayout.inset
    let height = bottomAnchor.constraint(equalTo: box.bottomAnchor, constant: FavoritesBoxView.bottomInset)
    height.priority = Self.heightPriority
    NSLayoutConstraint.activate([
      box.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
      box.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
      box.topAnchor.constraint(equalTo: topAnchor, constant: FavoritesBoxView.topInset),
    ])
    self.box = box
    boxHeight = height
  }

  private func showTiles(_ items: [any ClairPinnedItem]) {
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
  }

  /// Puts the cells in rows of `columns`, in order, which is also
  /// VoiceOver's, each as wide as the first.
  private func build(columns: Int) {
    builds += 1
    NSLayoutConstraint.deactivate(equalWidths)
    equalWidths = []
    while tileGrid.numberOfRows > 0 { tileGrid.removeRow(at: 0) }
    while tileGrid.numberOfColumns > 0 { tileGrid.removeColumn(at: 0) }
    for view in [slotCell] + tiles where view.superview != nil && !cells.contains(where: { $0 === view }) {
      view.removeFromSuperview()
    }
    guard columns > 0, let first = cells.first else { return }
    for start in stride(from: 0, to: cells.count, by: columns) {
      let row = Array(cells[start..<min(start + columns, cells.count)])
      tileGrid.addRow(with: row + Array(repeating: NSGridCell.emptyContentView, count: columns - row.count))
    }
    equalWidths = cells.dropFirst().map { $0.widthAnchor.constraint(equalTo: first.widthAnchor) }
    // The empty cell is a tile's height, as a row of it alone is.
    equalWidths.append(slotCell.heightAnchor.constraint(equalToConstant: FavoritesLayout.tileHeight))
    NSLayoutConstraint.activate(equalWidths)
  }

  private func makeTile() -> FavoriteTileView {
    let tile = FavoriteTileView()
    tile.reducesMotion = { [weak self] in self?.reducesMotion() ?? true }
    tile.onDrag = { [weak self] tile, event in self?.beginDrag(of: tile, with: event) }
    return tile
  }

  /// A favorite's tile, or a favorited split's.
  private func content(of item: any ClairPinnedItem, highlighted: TabID) -> FavoriteTileView.Content? {
    let actions = actions
    if let split = item.split {
      let pins = split.pins
      let tabs = pins.map { model.tab(ofPin: $0) }
      let shownPage = pins.firstIndex { $0.tabID != ClairTabIDNone && $0.tabID == highlighted }
      let splitID = split.pinnedSplitID
      let chipPages = zip(pins, tabs).map { pin, tab in
        SplitChipPage(
          title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.icon(of: pin, tab: tab), tab: tab, pin: pin)
      }
      // The split's one menu, on either segment.
      let menu = { [weak actions] in
        SplitMenus.items(
          kind: .favorite, pages: chipPages, pinnedSplitID: splitID, canPin: true, moveTargets: [], actions: actions,
          rename: { [weak actions] in actions?.renameFavoritedSplit(splitID) })
      }
      return FavoriteTileView.Content(
        id: PinsLogic.itemID(item),
        pages: chipPages.map { FavoriteTileView.Page(title: $0.title, icon: $0.icon, menu: menu) },
        isSelected: shownPage != nil, shownPage: shownPage ?? 0, peek: nil,
        dragItem: .pin(pins.first?.pinID ?? ""),
        open: { [weak actions] in SplitRows.open(split, actions: actions) },
        onClick: { [weak actions] click, page in actions?.clickFavorite(pins[page].pinID, click) })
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
              PinsLogic.favoriteMenu(isAudible: tab?.isAudible == true, isMuted: tab?.isMuted == true), pin: pin,
              actions: actions)
          })
      ],
      isSelected: isSelected, peek: peek,
      indicators: tab?.indicators ?? [],
      // Where its page is now, not where it's pinned.
      playsMusic: tab.map { $0.mediaPlayback == .playing && MusicSites.contains($0.url) } ?? false,
      dragItem: .pin(pinID),
      open: { [weak actions] in actions?.openPin(pinID) },
      onClick: { [weak actions] click, _ in actions?.clickFavorite(pinID, click) })
  }

  // MARK: Clicks

  /// Only the tiles and the box take clicks: between them, the sidebar
  /// behind moves the window, and above the box, the top row's controls take
  /// them.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point), ![self, grid, tileGrid, slotCell].contains(where: { $0 === hit }) else {
      return nil
    }
    return hit
  }

  // MARK: Drops

  /// Where a drop at a point lands.
  private enum DropPlace: Equatable {
    /// Among the tiles, a dragged one of them not counted, at this slot.
    case slot(Int)
    /// The box, or the open drop zone, as the first favorite.
    case box
    /// Above the Space header, which opens the drop zone, and above it once
    /// it's open; a drop there is the first favorite too.
    case opener
  }

  /// The place among the tiles of the one the drag carries, if it's one.
  private var draggedIndex: Int? {
    dragItem.flatMap { item in tiles.firstIndex { $0.content?.dragItem == item } }
  }

  /// How many of the tiles the drag doesn't carry.
  private var otherCount: Int { tiles.count - (draggedIndex == nil ? 0 : 1) }

  private func place(at point: NSPoint) -> DropPlace? {
    switch section {
    case .grid:
      guard grid.frame.contains(point) else { return nil }
      // Through the cells as they show, the open slot's among them. A
      // favorite's own place is one before its slot opens there.
      return .slot(
        FavoritesLayout.dropIndex(
          at: CGPoint(x: point.x - grid.frame.minX, y: point.y - grid.frame.minY), count: otherCount,
          openSlot: room.map { min($0.slot, otherCount) } ?? draggedIndex, width: bounds.width))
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
    // A folder stays in the pinned section (tab-folders spec, "Reordering
    // folders"), and so do rows selected with one (tab-selection spec, "A
    // selection with a folder").
    dragItem = sender.draggingSource == nil ? nil : SidebarDragItem(sender.draggingPasteboard)
    if dragItem?.holdsFolder == true { dragItem = nil }
    // Rows selected together in another window aren't this one's to place.
    if let item = dragItem, !model.takesDrop(of: item) { dragItem = nil }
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
      if let from = draggedIndex { holdMove(of: tiles[from], to: slot) }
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
      let size = FavoritesLayout(count: otherCount + 1, width: bounds.width).frame(of: slot).size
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
  /// closes, unless a favorite dropped on it is on its way.
  @objc private func sidebarDragEnded() {
    dragItem = nil
    originals = [:]
    setTarget(nil)
    if dropTimer == nil, model.favoritesDropZoneOpen { model.favoritesDropZoneOpen = false }
  }

  /// Shows `tile`'s dropped favorite at `slot`, and keeps it there until the
  /// favorites come in that order, or a while.
  private func holdMove(of tile: FavoriteTileView, to slot: Int) {
    room = Room(slot: slot, favorite: tile.content?.id, isDropped: true)
    needsUpdateConstraints = true
    // Before the drag's image goes, or the slot would show empty.
    layoutSubtreeIfNeeded()
    moveTimer?.invalidate()
    let timer = Timer(timeInterval: Self.dropWait, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, self.room?.isDropped == true else { return }
        self.moveRoom(to: nil, animated: true)
      }
    }
    RunLoop.main.add(timer, forMode: .common)
    moveTimer = timer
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

  /// Lifts `tile`: the view is the drag source, and the image is the tile as
  /// it's drawn, until the drag is over the grid.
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
/// Arc: over the sidebar's top, down to the favorites' bottom, and past the
/// closed zone's room to the Space header. It takes only drags, which the
/// favorites handle as their own, and lets every click through.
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
