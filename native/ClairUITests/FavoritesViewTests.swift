// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The favorites' AppKit view: what it shows, where its tiles go, the room
/// they make for a drag, and the drop zone closing when a drag ends.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct FavoritesViewTests {
  /// The tests' windows, kept until the end.
  private static var windows: [NSWindow] = []

  /// Each test's own preferences, by its name, which an earlier test's
  /// window, still finishing, can't write the favorites box's state into.
  private let suite = "FavoritesViewTests." + (Test.current?.name ?? "")
  private let w: PinWindow
  private let view: FavoritesView
  /// The view's width, as the sidebar's column gives it; its height is its
  /// own, from what it shows.
  private let width: NSLayoutConstraint

  init() {
    w = PinWindow(suite: suite)
    view = FavoritesView(model: w.model, actions: w.controller)
    // Whatever this Mac's Reduce Motion says.
    view.reducesMotion = { false }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 400), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let content = FlippedTestView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
    window.contentView = content
    content.addSubview(constrained: view)
    width = view.widthAnchor.constraint(equalToConstant: SidebarState.defaultWidth)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: content.leadingAnchor), view.topAnchor.constraint(equalTo: content.topAnchor),
      width,
    ])
    Self.windows.append(window)
    settle()
  }

  /// Lets the view follow the model, and lays it out.
  private func settle(for seconds: TimeInterval? = nil) {
    if let seconds { RunLoop.main.run(until: .now + seconds) } else { runLoopTurn() }
    view.superview?.layoutSubtreeIfNeeded()
  }

  /// Runs the run loop, laying out after each turn, until `done` holds, for
  /// at most two seconds.
  private func settle(until done: () -> Bool) {
    let deadline = Date.now + 2
    var turns = 0
    repeat {
      // What's still missing after two turns takes time of its own.
      if turns < 2 { runLoopTurn() } else { RunLoop.main.run(mode: .default, before: .now + 0.02) }
      turns += 1
      view.superview?.layoutSubtreeIfNeeded()
    } while !done() && Date.now < deadline
  }

  private func addFavorites(_ count: Int) {
    for index in 0..<count { w.host.addPin(url: "https://\(index).example/", title: "\(index)", inSpace: nil) }
    settle()
  }

  /// A tile's frame in the view.
  private func frame(of tile: NSView) -> CGRect { tile.convert(tile.bounds, to: view) }

  /// One backing pixel, which Auto Layout may round an edge by.
  private var pixel: CGFloat { 1 / (view.window?.backingScaleFactor ?? 1) }

  @Test func itShowsTheBoxThenTheTilesThenNothing() {
    #expect(view.section == .hint)
    #expect(view.box?.isDropZone == false)
    w.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    settle()
    #expect(view.section == .grid(count: 1, slot: nil))
    #expect(view.box == nil)
    #expect(view.tiles.map { $0.accessibilityLabel() } == ["Mail"])
    w.controller.removePin(w.model.favorites[0].pinID)
    settle()
    // Done with the box once the profile had a favorite: a drag opens the
    // zone instead.
    #expect(view.section == .dropZone(isOpen: false))
    #expect(view.tiles.isEmpty)
    #expect(view.box == nil)
  }

  /// A favorite added or removed in the model shows after the next layout
  /// pass, with nothing telling the view.
  @Test func theTilesFollowTheModel() {
    addFavorites(1)
    w.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    #expect(view.needsUpdateConstraints)
    view.superview?.layoutSubtreeIfNeeded()
    #expect(view.tiles.map { $0.accessibilityLabel() } == ["0", "Mail"])
    #expect(view.tiles.allSatisfy { $0.window === view.window })
    w.controller.removePin(w.model.favorites[0].pinID)
    #expect(view.needsUpdateConstraints)
    view.superview?.layoutSubtreeIfNeeded()
    #expect(view.tiles.map { $0.accessibilityLabel() } == ["Mail"])
  }

  @Test func aSplitIsOneTileWithAChipPerPage() {
    w.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    w.host.addSplit(("https://a.example/", "A"), ("https://b.example/", "B"), inSpace: nil)
    settle()
    #expect(view.tiles.count == 2)
    let split = view.tiles[1]
    #expect(split.accessibilityIdentifier() == "clair.favoriteSplitTile")
    #expect(split.accessibilityLabel() == "A, B")
    let chips = (split.accessibilityChildren() ?? []).compactMap { $0 as? NSView }
    #expect(chips.map { $0.accessibilityIdentifier() } == ["clair.splitChip.0", "clair.splitChip.1"])
    #expect(chips.map { $0.accessibilityLabel() } == ["A", "B"])
    // A single favorite's tile is one element.
    #expect(view.tiles[0].accessibilityChildren()?.isEmpty == true)
  }

  /// Five favorites are two rows of three columns, the second holding two
  /// tiles at its leading edge; the tiles are as wide as each other and
  /// share the width less 8 pt at the edges and between them, 47 pt tall
  /// (favorites, "Five favorites").
  @Test func fiveFavoritesAreTwoRowsOfThree() {
    addFavorites(5)
    let frames = view.tiles.map(frame(of:))
    #expect(frames.count == 5)
    #expect(Set(frames.map(\.minY)).count == 2)
    #expect(frames[0].minY == FavoritesLayout.inset)
    #expect(frames[3].minY == frames[0].maxY + FavoritesLayout.gap)
    #expect(frames.allSatisfy { $0.height == FavoritesLayout.tileHeight })
    #expect(frames[0].minX == FavoritesLayout.inset && frames[3].minX == frames[0].minX)
    #expect(nearly(frames[4].minX, frames[1].minX, in: view))
    #expect(nearly(frames[2].maxX, view.bounds.width - FavoritesLayout.inset, in: view))
    for (a, b) in zip(frames.prefix(2), frames.dropFirst().prefix(2)) {
      #expect(nearly(b.minX - a.maxX, FavoritesLayout.gap, in: view))
    }
    let widths = frames.map(\.width)
    #expect((widths.max() ?? 0) - (widths.min() ?? 0) <= pixel)
    // As tall as its rows and their insets.
    #expect(view.frame.height == frames[3].maxY + FavoritesLayout.inset)
  }

  @Test(arguments: [(8, 4, 2), (9, 3, 3)])
  func theGridsRowsFollowTheCount(count: Int, columns: Int, rows: Int) {
    addFavorites(count)
    let frames = view.tiles.map(frame(of:))
    #expect(Set(frames.map(\.minY)).count == rows)
    #expect(Set(frames.map { ($0.minX * 2).rounded() }).count == columns)
  }

  /// The rows are built again only when the favorites, a drag's slot or the
  /// columns the width allows change, not as the sidebar's width changes
  /// within them or a tile's state does.
  @Test func theGridIsRebuiltOnlyWhenTheFavoritesOrTheirColumnsChange() {
    addFavorites(3)
    let builds = view.builds
    width.constant = 400
    settle()
    width.constant = 180
    settle()
    #expect(view.builds == builds)
    // Three across needs 173 pt.
    width.constant = SidebarState.widthRange.lowerBound
    settle()
    #expect(view.builds == builds + 1)
    width.constant = SidebarState.defaultWidth
    settle()
    #expect(view.builds == builds + 2)
    w.model.isWindowKey.toggle()
    settle()
    #expect(view.builds == builds + 2)
    w.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    settle()
    #expect(view.builds == builds + 3)
    w.model.favoritesDropSlot = 1
    settle()
    #expect(view.builds == builds + 4)
  }

  /// Favorites coming and going never leave the grid holding cells whose
  /// tiles are gone, whose empty columns AppKit would ask to be no width at
  /// all, against the grid's own.
  @Test func favoritesComingAndGoingLogNoLayoutErrors() async throws {
    let start = LayoutLogMark()
    let pins = (0..<3).map { w.host.addPin(url: "https://\($0).example/", title: "\($0)", inSpace: nil) }
    settle()
    w.host.removePin(pins[1])
    settle()
    w.host.removePin(pins[0])
    w.host.removePin(pins[2])
    settle()
    addFavorites(4)
    w.model.favoritesDropSlot = 2
    settle()
    w.model.favoritesDropSlot = nil
    settle()
    let errors = try await appKitLayoutErrors(since: start)
    #expect(errors.isEmpty, "\(errors.map { $0.message.prefix(400) })")
  }

  /// The favorites wrap to the width as Arc's do: four square tiles across
  /// at 228 pt, two rows of two at 220, and back, with nothing but the width
  /// telling the view.
  @Test func fourFavoritesWrapAndUnwrapWithTheWidth() {
    addFavorites(4)
    func rows() -> Int { Set(view.tiles.map { frame(of: $0).minY }).count }
    #expect(rows() == 1)
    #expect(view.frame.height == 63)
    width.constant = 220
    settle()
    #expect(rows() == 2)
    #expect(view.frame.height == 118)
    let layout = FavoritesLayout(count: 4, width: 220)
    for (index, tile) in view.tiles.enumerated() {
      let frame = frame(of: tile)
      let expected = layout.frame(of: index)
      #expect(abs(frame.minX - expected.minX) <= pixel && abs(frame.minY - expected.minY) <= pixel, "tile \(index)")
      #expect(abs(frame.width - expected.width) <= pixel, "tile \(index)")
    }
    width.constant = SidebarState.defaultWidth
    settle()
    #expect(rows() == 1)
    #expect(view.frame.height == 63)
  }

  /// In the narrowest sidebar a drag's slot is on the row it would take:
  /// four favorites and a slot after the first are three rows of two, the
  /// second tile at the start of the second row.
  @Test func aDragInANarrowSidebarOpensItsSlotOnItsRow() {
    width.constant = SidebarState.widthRange.lowerBound
    addFavorites(4)
    w.model.favoritesDropSlot = 1
    settle(for: 0.5)
    let layout = FavoritesLayout(count: 5, width: SidebarState.widthRange.lowerBound)
    #expect(layout.columns == 2)
    for (tile, slot) in zip(view.tiles, [0, 2, 3, 4]) {
      let frame = frame(of: tile)
      let expected = layout.frame(of: slot)
      #expect(abs(frame.minX - expected.minX) <= pixel && abs(frame.minY - expected.minY) <= pixel, "slot \(slot)")
    }
    #expect(view.frame.height == layout.height)
  }

  /// A slot that adds a row makes the view taller: four favorites and a
  /// slot are two rows.
  @Test func aSlotThatAddsARowMakesTheViewTaller() {
    addFavorites(4)
    #expect(view.frame.height == 63)
    w.model.favoritesDropSlot = 0
    settle()
    #expect(view.frame.height == 118)
  }

  /// favorites, "Reordering keeps the grid's size": over its own grid, a
  /// favorite's tile hides and the slot stands in for it, so the grid keeps
  /// its rows and the others move along. It lands where the slot is, which
  /// counts a favorited split as one tile.
  @Test func aDraggedFavoritesSlotStandsInForItsTile() {
    w.host.addSplit(("https://news.example/", "News"), ("https://docs.example/", "Docs"), inSpace: nil)
    let pins = ["C", "D", "E"].map {
      w.host.addPin(url: "https://\($0).example/", title: $0, inSpace: nil)
    }
    settle()
    let places = view.tiles.map(frame(of:))
    let tile = view.tiles[1], drag = FakeDrag(.pin(pins[0]), over: view)
    func titles() -> [String] { w.host.favoriteRecords(ofProfile: FakeHost.defaultProfileID).map(\.title) }

    // As the drag starts, over either half of its own place.
    for x in [places[1].minX + 5, places[1].maxX - 5] {
      drag.point = NSPoint(x: x, y: places[1].midY)
      #expect(view.draggingEntered(drag) == .move)
      settle()
      #expect(w.model.favoritesDropSlot == 1)
      #expect(tile.isHidden)
      #expect(view.tiles.map(frame(of:)) == places)
    }
    // Off the grid, its tile is back.
    view.draggingExited(drag)
    settle()
    #expect(!tile.isHidden)
    // Dropped where it was, it stays there, its tile back before the drag's
    // image goes.
    _ = view.draggingEntered(drag)
    settle()
    #expect(view.performDragOperation(drag))
    #expect(!tile.isHidden && view.tiles.map(frame(of:)) == places)
    view.draggingEnded(drag)
    settle()
    #expect(titles() == ["News", "Docs", "C", "D", "E"])

    _ = view.draggingEntered(drag)
    settle()
    drag.point = NSPoint(x: places[3].maxX - 5, y: places[3].midY)
    _ = view.draggingUpdated(drag)
    settle()
    #expect(w.model.favoritesDropSlot == 3)
    #expect(tile.isHidden)
    #expect([0, 2, 3].map { frame(of: view.tiles[$0]) } == Array(places.prefix(3)))
    #expect(view.frame.height == 63)
    #expect(view.performDragOperation(drag))
    view.draggingEnded(drag)
    settle()
    #expect(titles() == ["News", "Docs", "D", "E", "C"])
    #expect(!tile.isHidden && view.tiles.last === tile)
    #expect(view.tiles.map(frame(of:)) == places)
  }

  /// favorites, "A favorite let go in its own place": its tile is clicked,
  /// and nothing moves. Not one that lands elsewhere, or dragged from another
  /// window.
  @Test func aFavoriteLetGoInItsOwnPlaceIsClicked() throws {
    let pins = ["A", "B"].map { w.host.addPin(url: "https://\($0).example/", title: $0, inSpace: nil) }
    settle()
    let places = view.tiles.map(frame(of:))
    let drag = FakeDrag(.pin(pins[1]), over: view)
    func drop(on place: Int) {
      drag.point = NSPoint(x: places[place].midX, y: places[place].midY)
      _ = view.draggingEntered(drag)
      #expect(view.performDragOperation(drag))
      view.draggingEnded(drag)
      settle()
    }
    let moves = { self.w.host.commands.count { $0.hasPrefix("movePin") } }
    var clicks = 0
    view.draggedClick = { clicks += 1 }
    drop(on: 1)
    #expect(clicks == 1 && moves() == 0)
    drop(on: 0)
    #expect(clicks == 1 && moves() == 1)
    view.draggedClick = nil
    drop(on: 0)
    #expect(clicks == 1)
  }

  /// The engine posts a dropped favorite's new order a moment after the drop:
  /// until then its tile shows where it was dropped, or the tiles would jump
  /// back and forth. One that never moves goes back.
  @Test(arguments: [true, false])
  func aDroppedFavoriteStaysWhereItLands(moves: Bool) throws {
    let pins = (0..<3).map { w.host.addPin(url: "https://\($0).example/", title: "\($0)", inSpace: nil) }
    let superview = try #require(view.superview)
    // One that asks nobody to move it: the test does, later.
    let view = FavoritesView(model: w.model, actions: nil)
    superview.addSubview(constrained: view)
    defer { view.removeFromSuperview() }
    view.widthAnchor.constraint(equalToConstant: SidebarState.defaultWidth).isActive = true
    settle()
    func places() -> [CGFloat] { view.tiles.map { $0.convert($0.bounds, to: view).minX } }
    let before = places(), tile = view.tiles[0]
    let drag = FakeDrag(.pin(pins[0]), over: view)
    drag.point = NSPoint(x: before[2] + tile.bounds.width - 5, y: view.bounds.midY)
    _ = view.draggingEntered(drag)
    settle()
    #expect(view.performDragOperation(drag))
    view.draggingEnded(drag)
    SidebarDragItem.endDrag()
    settle()
    #expect(!tile.isHidden && places() == [before[2], before[0], before[1]])
    if moves {
      w.controller.drop(.pin(pins[0]), on: .favorites(2))
      settle()
      #expect(view.tiles[2] === tile && places() == before)
    } else {
      settle { places() == before }
      #expect(view.tiles[0] === tile && places() == before)
    }
  }

  /// In a window that shows it, the dragged favorite's tile hides at once as
  /// the others slide, and shows again at once: it once faded both times.
  @Test func aDraggedFavoritesTileDoesntFade() throws {
    let pins = (0..<2).map { w.host.addPin(url: "https://\($0).example/", title: "\($0)", inSpace: nil) }
    let window = try #require(view.window)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    settle()
    let duration = FavoritesView.roomDuration
    FavoritesView.roomDuration = 5
    defer { FavoritesView.roomDuration = duration }
    let tile = view.tiles[0], other = view.tiles[1], place = frame(of: other)
    func isMoving(_ tile: NSView) -> Bool { tile.layer?.animationKeys()?.isEmpty == false }
    let drag = FakeDrag(.pin(pins[0]), over: view)
    drag.point = NSPoint(x: place.maxX - 5, y: place.midY)
    _ = view.draggingEntered(drag)
    settle(for: 0.02)
    #expect(tile.isHidden && isMoving(other) && !isMoving(tile), "\(tile.layer?.animationKeys() ?? [])")
    view.draggingExited(drag)
    settle(for: 0.02)
    #expect(!tile.isHidden && !isMoving(tile), "\(tile.layer?.animationKeys() ?? [])")
  }

  /// In a window that shows it, the tiles slide to make room; under Reduce
  /// Motion they're there at once.
  @Test(arguments: [false, true])
  func theRoomSlidesUnlessReduceMotionIsOn(reducesMotion: Bool) throws {
    addFavorites(2)
    let window = try #require(view.window)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    view.reducesMotion = { reducesMotion }
    settle()
    let tile = view.tiles[1]
    // So slow that it's still under way when the test looks, however slow
    // the machine; the duration is taken as the room starts to move.
    let duration = FavoritesView.roomDuration
    FavoritesView.roomDuration = 5
    defer { FavoritesView.roomDuration = duration }
    w.model.favoritesDropSlot = 1
    settle(for: 0.02)
    let moving = !(tile.layer?.animationKeys() ?? []).isEmpty
    #expect(moving == !reducesMotion)
    // Where it goes either way.
    let layout = FavoritesLayout(count: 3, width: SidebarState.defaultWidth)
    #expect(abs(frame(of: tile).minX - layout.frame(of: 2).minX) <= pixel)
  }

  /// Out of its window, the view draws no frames, so the tiles go straight
  /// to their new places rather than stopping on the way.
  @Test func tilesLeavingTheirWindowEndTheirMove() throws {
    addFavorites(2)
    let window = try #require(view.window)
    // On screen, so the tiles move a frame at a time.
    window.showOffScreen()
    defer { window.orderOut(nil) }
    let superview = try #require(view.superview)
    w.model.favoritesDropSlot = 1
    runLoopTurn()
    view.removeFromSuperview()
    defer {
      superview.addSubview(constrained: view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: superview.leadingAnchor),
        view.topAnchor.constraint(equalTo: superview.topAnchor), width,
      ])
    }
    view.layoutSubtreeIfNeeded()
    let layout = FavoritesLayout(count: 3, width: SidebarState.defaultWidth)
    #expect(abs(view.tiles[1].frame.minX + FavoritesLayout.inset - layout.frame(of: 2).minX) <= pixel)
  }

  /// Favorites removed while the tiles make room: the room ends with them,
  /// and the box shows, with no slot left in the model.
  @Test func favoritesRemovedWhileTheRoomMoves() throws {
    addFavorites(1)
    let window = try #require(view.window)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    w.model.favoritesDropSlot = 0
    settle(for: 0.02)
    w.controller.removePin(w.model.favorites[0].pinID)
    settle {
      view.tiles.isEmpty && w.model.favoritesDropSlot == nil && view.section == .dropZone(isOpen: false)
        && view.frame.height == 0
    }
    #expect(view.tiles.isEmpty)
    #expect(w.model.favoritesDropSlot == nil)
    #expect(view.section == .dropZone(isOpen: false))
    #expect(view.frame.height == 0)
  }

  @Test func aDragEndingClosesTheZoneAndTheRoom() {
    w.controller.dismissFavoritesHint()
    w.model.favoritesDropZoneOpen = true
    settle()
    #expect(view.section == .dropZone(isOpen: true))
    #expect(view.box?.isDropZone == true)
    SidebarDragItem.endDrag()
    settle()
    #expect(!w.model.favoritesDropZoneOpen)
    #expect(view.section == .dropZone(isOpen: false))
    #expect(view.box == nil)
  }

  @Test func theZoneClosesOnceTheProfileHasAFavorite() {
    w.controller.dismissFavoritesHint()
    w.model.favoritesDropZoneOpen = true
    settle()
    w.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    settle()
    #expect(!w.model.favoritesDropZoneOpen)
    #expect(view.section == .grid(count: 1, slot: nil))
  }

  /// The room each section takes in the sidebar's column, from its content:
  /// the box 8 pt below the URL field and 11.5 pt above the list, a row of
  /// tiles with its insets, and nothing for a closed zone.
  @Test func theSectionTakesItsRoom() throws {
    #expect(view.section == .hint)
    // 113.5 pt, on the window's pixels, with the whole box inside.
    #expect(nearly(view.frame.height, 113.5, in: view))
    #expect(view.box?.frame.minY == FavoritesBoxView.topInset)
    #expect(try #require(view.box).frame.maxY <= view.bounds.height)
    w.controller.dismissFavoritesHint()
    settle()
    #expect(view.section == .dropZone(isOpen: false))
    #expect(!view.section.isShown)
    #expect(view.frame.height == 0)
    w.model.favoritesDropZoneOpen = true
    settle()
    #expect(nearly(view.frame.height, 113.5, in: view))
    #expect(try #require(view.box).frame.maxY <= view.bounds.height)
    addFavorites(4)
    #expect(view.frame.height == 63)
  }

  @Test func theBoxGrowsWhenItsTextNeedsMoreLines() throws {
    // English fits Arc's height at the default width…
    var box = try #require(view.box)
    #expect(box.frame.height == FavoritesBoxView.minimumHeight)
    // …and narrower, where its message takes more lines, the box grows to
    // show them rather than cutting the text.
    width.constant = 100 + 2 * FavoritesLayout.inset
    settle()
    box = try #require(view.box)
    #expect(box.frame.height > FavoritesBoxView.minimumHeight)
    #expect(
      nearly(view.frame.height, FavoritesBoxView.topInset + box.frame.height + FavoritesBoxView.bottomInset, in: view))
    // Nothing of the box cut off by the rounding.
    #expect(box.frame.maxY <= view.bounds.height)
    let texts = box.subviews.flatMap(\.subviews).compactMap { $0 as? NSTextField }
    #expect(texts.count == 2)
    for text in texts {
      let frame = text.convert(text.alignmentRect(forFrame: text.bounds), to: box)
      #expect(frame.maxY <= box.bounds.height - FavoritesBoxView.bottomPadding + pixel)
      #expect(frame.minX >= FavoritesBoxView.horizontalPadding - pixel)
      #expect(frame.maxX <= box.bounds.width - FavoritesBoxView.horizontalPadding + pixel)
      #expect(text.intrinsicContentSize.height <= frame.height + pixel)
    }
  }

  // MARK: Soundness

  /// At both sidebar limits and in a window too short for them, whatever
  /// the favorites show.
  @Test(arguments: [0, 1, 5, 9])
  func theLayoutIsSound(count: Int) {
    addFavorites(count)
    for size in [NSSize(width: 164, height: 300), NSSize(width: 500, height: 300), NSSize(width: 164, height: 40)] {
      let other = FavoritesView(model: w.model, actions: w.controller)
      expectSoundLayout(of: other, sizes: [size])
    }
  }

  @Test func theLayoutIsSoundWithASplitAndTheZone() {
    w.host.addSplit(("https://a.example/", "A"), ("https://b.example/", "B"), inSpace: nil)
    settle()
    expectSoundLayout(
      of: FavoritesView(model: w.model, actions: w.controller),
      sizes: [NSSize(width: 164, height: 300), NSSize(width: 500, height: 30)])
    w.controller.removePin(w.model.favorites[0].pinID)
    w.controller.dismissFavoritesHint()
    w.model.favoritesDropZoneOpen = true
    settle()
    expectSoundLayout(
      of: FavoritesView(model: w.model, actions: w.controller),
      sizes: [NSSize(width: 164, height: 300), NSSize(width: 500, height: 30)])
  }

  // MARK: The recording dot

  /// A favorite's tile showing `content`'s one page, recording or not.
  private func recordingTile(_ isRecording: Bool) -> FavoriteTileView {
    let tile = FavoriteTileView()
    tile.show(
      FavoriteTileView.Content(
        id: "mail", pages: [FavoriteTileView.Page(title: "Mail", icon: nil, menu: { [] })], isSelected: true,
        peek: nil, indicators: isRecording ? .camera : [], dragItem: .pin("mail"), open: {}))
    return tile
  }

  /// The smallest tile, four columns at the narrowest sidebar, (164 − 2 × 8
  /// − 3 × 8) / 4, and the largest, one at the widest, 500 − 2 × 8; 47 pt
  /// tall.
  nonisolated private static let tileSizes = [NSSize(width: 31, height: 47), NSSize(width: 484, height: 47)]

  @Test func aRecordingTileIsSound() {
    expectSoundLayout(of: recordingTile(true), sizes: Self.tileSizes)
  }

  /// The dot's centre is 10 points from the tile's trailing and bottom
  /// edges, and the icon keeps its place.
  @Test(arguments: tileSizes)
  func theDotSitsInTheTilesCornerAndTheIconStays(size: NSSize) throws {
    func laidOut(_ isRecording: Bool) throws -> (tile: FavoriteTileView, icon: CGRect, window: NSWindow) {
      let tile = recordingTile(isRecording)
      let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
      window.isReleasedWhenClosed = false
      let content = FlippedTestView(frame: NSRect(origin: .zero, size: size))
      window.contentView = content
      content.addSubview(constrained: tile)
      NSLayoutConstraint.activate([
        tile.leadingAnchor.constraint(equalTo: content.leadingAnchor), tile.topAnchor.constraint(equalTo: content.topAnchor),
        tile.widthAnchor.constraint(equalToConstant: size.width),
      ])
      content.layoutSubtreeIfNeeded()
      let icon = try #require(tile.subviews.first { $0 is PageIconView })
      return (tile, icon.frame, window)
    }
    let plain = try laidOut(false), recording = try laidOut(true)
    defer {
      plain.window.contentView = nil
      recording.window.contentView = nil
    }
    #expect(plain.tile.recordingDot.isHidden && !recording.tile.recordingDot.isHidden)
    let dot = recording.tile.recordingDot.frame
    #expect(dot.size == NSSize(width: 8, height: 8))
    #expect(dot.midX == size.width - 10 && dot.midY == size.height - 10)
    #expect(recording.icon == plain.icon)
    // VoiceOver finds it in the tile, and it explains itself.
    let children = (recording.tile.accessibilityChildren() ?? []).compactMap { $0 as? NSView }
    #expect(children.map { $0.accessibilityIdentifier() } == ["clair.recordingDot"])
    #expect(recording.tile.recordingDot.tooltip.text == "This tab is using your camera or microphone")
    // A press on it is the tile's.
    let middle = recording.tile.convert(NSPoint(x: dot.midX, y: dot.midY), to: recording.tile.superview)
    #expect(recording.tile.superview?.hitTest(middle) === recording.tile)
  }

  /// favorites, "Recording dot on a favorite's tile": the tile follows its
  /// page's camera and microphone, laid out again with nothing telling it,
  /// whether it's selected or not.
  @Test func aTileFollowsItsPagesRecording() throws {
    let pinID = w.host.addPin(url: "https://call.example/", title: "Call", inSpace: nil)
    let other = w.browser.addTab(title: "Other", url: "https://other.example/")
    settle()
    w.controller.openPin(pinID)
    settle()
    let tab = try #require(w.host.boundTab(of: pinID))
    let tile = try #require(view.tiles.first)
    #expect(tile.recordingDot.isHidden)
    w.browser.change(tab.with(indicators: .camera))
    view.superview?.layoutSubtreeIfNeeded()
    #expect(!tile.recordingDot.isHidden)
    // No longer selected, it still shows it.
    w.browser.setActive(other.tabID)
    settle()
    #expect(tile.isAccessibilitySelected() == false && !tile.recordingDot.isHidden)
    w.browser.change(try #require(w.host.boundTab(of: pinID)).with(indicators: .screenCapture))
    view.superview?.layoutSubtreeIfNeeded()
    #expect(tile.recordingDot.isHidden)
  }

  // MARK: The music notes

  /// A favorite's tile whose page plays on a music site, or not.
  private func musicTile(_ playsMusic: Bool) -> FavoriteTileView {
    let tile = FavoriteTileView()
    tile.show(
      FavoriteTileView.Content(
        id: "music", pages: [FavoriteTileView.Page(title: "Music", icon: nil, menu: { [] })], isSelected: false,
        peek: nil, playsMusic: playsMusic, dragItem: .pin("music"), open: {}))
    return tile
  }

  @Test func aTileWithNotesIsSound() {
    expectSoundLayout(of: musicTile(true), sizes: Self.tileSizes)
  }

  /// The notes sit over the tile, above its icon, and the icon keeps its
  /// place; VoiceOver doesn't find them and a press there is the tile's.
  @Test func theNotesLeaveTheIconInItsPlace() throws {
    let size = NSSize(width: 47, height: 47)
    func laidOut(_ playsMusic: Bool) throws -> (tile: FavoriteTileView, icon: CGRect, window: NSWindow) {
      let tile = musicTile(playsMusic)
      let window = NSWindow(
        contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
      window.isReleasedWhenClosed = false
      let content = FlippedTestView(frame: NSRect(origin: .zero, size: size))
      window.contentView = content
      content.addSubview(constrained: tile)
      NSLayoutConstraint.activate([
        tile.leadingAnchor.constraint(equalTo: content.leadingAnchor), tile.topAnchor.constraint(equalTo: content.topAnchor),
        tile.widthAnchor.constraint(equalToConstant: size.width),
      ])
      content.layoutSubtreeIfNeeded()
      let icon = try #require(tile.subviews.first { $0 is PageIconView })
      return (tile, icon.frame, window)
    }
    let plain = try laidOut(false), music = try laidOut(true)
    defer {
      plain.window.contentView = nil
      music.window.contentView = nil
    }
    #expect(plain.tile.notes.isHidden && !music.tile.notes.isHidden)
    #expect(music.icon == plain.icon)
    let notes = music.tile.notes.frame
    // They start at the icon's top, within the half point a 1x screen rounds.
    #expect(abs(notes.maxY - (size.height / 2 - Metrics.FavoriteTile.iconSize / 2 + 2)) <= 0.5)
    #expect((music.tile.accessibilityChildren() ?? []).isEmpty)
    let middle = music.tile.convert(NSPoint(x: notes.midX, y: notes.midY), to: music.tile.superview)
    #expect(music.tile.superview?.hitTest(middle) === music.tile)
  }

  /// favorites, "Music notes on a favorite's tile": the tile follows its
  /// page's playback, laid out again with nothing telling it, selected or
  /// not, and shows none once its page has left the music site.
  @Test func aTileFollowsItsPagesMusic() throws {
    view.reducesMotion = { false }
    let pinID = w.host.addPin(url: "https://music.youtube.com/", title: "Music", inSpace: nil)
    let other = w.browser.addTab(title: "Other", url: "https://other.example/")
    settle { view.tiles.count == 1 }
    w.controller.openPin(pinID)
    settle { view.tiles.first?.isAccessibilitySelected() == true }
    let tab = try #require(w.host.boundTab(of: pinID))
    let tile = try #require(view.tiles.first)
    #expect(tile.notes.isHidden)
    w.browser.change(tab.with(mediaPlayback: .playing))
    view.superview?.layoutSubtreeIfNeeded()
    #expect(tile.isAccessibilitySelected() && !tile.notes.isHidden && tile.notes.isPlaying)
    // No longer selected, it still shows them.
    w.browser.setActive(other.tabID)
    settle { view.tiles.first?.isAccessibilitySelected() == false }
    #expect(tile.isAccessibilitySelected() == false && !tile.notes.isHidden)
    w.browser.change(try #require(w.host.boundTab(of: pinID)).with(mediaPlayback: .paused))
    view.superview?.layoutSubtreeIfNeeded()
    #expect(tile.notes.isHidden && !tile.notes.isPlaying)
    // Playing again, on a site that isn't a music site.
    w.browser.change(
      try #require(w.host.boundTab(of: pinID)).with(url: "https://www.youtube.com/", mediaPlayback: .playing))
    view.superview?.layoutSubtreeIfNeeded()
    #expect(tile.notes.isHidden)
  }

  /// split-view, "Recording dot on a split": a favorited split's tile shows
  /// no dot while either of its pages records.
  @Test func aFavoritedSplitsTileShowsNoDot() throws {
    let pins = w.host.addSplit(("https://a.example/", "A"), ("https://b.example/", "B"), inSpace: nil)
    settle()
    w.controller.openPin(pins[0])
    settle()
    let tile = try #require(view.tiles.first)
    #expect(tile.accessibilityIdentifier() == "clair.favoriteSplitTile")
    for (index, indicators) in [(0, TabIndicators.microphone), (1, .camera)] {
      let tab = try #require(w.host.boundTab(of: pins[index]))
      w.browser.change(tab.with(indicators: indicators))
      settle()
      #expect(tile.recordingDot.isHidden)
      #expect(w.host.boundTab(of: pins[index])?.indicators == indicators)
    }
  }

  /// A mouse event at `point` of `tile`, in the test's window.
  private func event(
    _ type: NSEvent.EventType, at point: NSPoint, of tile: NSView, modifiers: NSEvent.ModifierFlags = [],
    clickCount: Int = 1
  ) throws -> NSEvent {
    let window = try #require(tile.window)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: tile.convert(point, to: nil), modifierFlags: modifiers, timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clickCount, pressure: 1))
  }

  /// A quick run of `count` clicks at `x`, a share of the tile's width.
  private func click(
    _ tile: FavoriteTileView, at x: CGFloat = 0.5, count: Int = 1, modifiers: NSEvent.ModifierFlags = []
  ) throws {
    let point = NSPoint(x: tile.bounds.width * x, y: tile.bounds.midY)
    for clickCount in 1...count {
      tile.mouseDown(with: try event(.leftMouseDown, at: point, of: tile, modifiers: modifiers, clickCount: clickCount))
      tile.mouseUp(with: try event(.leftMouseUp, at: point, of: tile, modifiers: modifiers, clickCount: clickCount))
    }
    settle()
  }

  /// Opens the favorite and takes its page to another of its site's.
  private func navigateAway(_ pinID: PinID) throws {
    w.controller.openPin(pinID)
    w.browser.change(try #require(w.host.boundTab(of: pinID)).with(url: "https://away.example/settings"))
    // The engine posts the pins again once the navigation commits.
    w.host.rebind(pinID, to: try #require(w.host.boundTab(of: pinID)))
    settle()
  }

  private func goesBack(_ pinID: PinID) -> Int {
    w.host.commands.count { $0 == "returnToPinnedURL \(pinID)" }
  }

  /// favorites, "Double-clicking a favorite goes back to its pinned URL": a
  /// double-click sends a favorite navigated away back, once, and not one at
  /// its pinned URL, which the host would reload.
  @Test(arguments: [true, false])
  func aDoubleClickGoesBackToThePinnedURL(isNavigatedAway: Bool) throws {
    let pinID = w.host.addPin(url: "https://a.example/", title: "A", inSpace: nil)
    settle()
    if isNavigatedAway { try navigateAway(pinID) }
    try click(try #require(view.tiles.first), count: 2)
    #expect(goesBack(pinID) == (isNavigatedAway ? 1 : 0))
  }

  /// split-view, "Clicking the favorite split tile": a click on either half
  /// shows the split with the focus where it was last, as a click on a
  /// split's row does, and a double-click sends back the page under it alone.
  @Test func aClickOnASplitsTileKeepsTheFocusWhereItWasLast() throws {
    let pins = w.host.addSplit(("https://a.example/", "A"), ("https://b.example/", "B"), inSpace: nil)
    settle()
    let tile = try #require(view.tiles.first)
    let focused = { self.w.host.tab(self.w.model.activeTabID)?.pinID }
    // Not open: with its leading page focused.
    try click(tile, at: 0.75)
    #expect(focused() == pins[0])
    for pin in pins { try navigateAway(pin) }
    w.controller.focusPane(try #require(w.host.boundTab(of: pins[0])).tabID)
    w.browser.activate(tab: w.browser.addTab(title: "Other", url: "https://other.example/").tabID)
    settle()
    try click(tile, at: 0.75)
    #expect(focused() == pins[0])
    try click(tile, at: 0.75, count: 2)
    #expect(goesBack(pins[1]) == 1 && goesBack(pins[0]) == 0)
    #expect(focused() == pins[0])
  }

  /// sidebar, "\"New Tab\" while a new tab opens": the open favorite's tile
  /// looks as the others do, and still says it's selected.
  @Test func newTabTakesTheOpenFavoritesLook() throws {
    let pinID = w.host.addPin(url: "https://a.example/", title: "A", inSpace: nil)
    w.controller.openPin(pinID)
    settle()
    let tile = try #require(view.tiles.first)
    #expect(tile.content?.showsActive == true)
    w.controller.newTab()
    settle()
    #expect(tile.content?.showsActive == false && tile.isAccessibilitySelected())
  }

  /// favorites, "Cmd+click on a favorite": the page is left in a new Today
  /// tab, behind the favorite, which goes back to its pinned URL.
  @Test func aCmdClickLeavesThePageInToday() throws {
    let pinID = w.host.addPin(url: "https://a.example/", title: "A", inSpace: nil)
    settle()
    try navigateAway(pinID)
    let old = w.model.tabs.map(\.tabID)
    try click(try #require(view.tiles.first), modifiers: .command)
    let new = w.model.tabs.filter { !old.contains($0.tabID) }
    #expect(new.map(\.urlText) == ["https://away.example/settings"])
    let page = try #require(w.host.boundTab(of: pinID))
    #expect(page.urlText == "https://a.example/")
    #expect(w.model.activeTabID == page.tabID)
  }

  /// favorites, "Option+click on a favorite": the open tab is split with a
  /// copy of the favorite's page, once however many clicks. The favorite opens
  /// where there's no such split to make: over a split, or over itself.
  @Test func anOptionClickSplitsTheOpenTab() throws {
    let pinID = w.host.addPin(url: "https://a.example/", title: "A", inSpace: nil)
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    w.browser.setActive(news.tabID)
    settle()
    let tile = try #require(view.tiles.first)
    try click(tile, count: 2, modifiers: .option)
    let split = try #require(w.model.shownSplit)
    #expect(split.paneIDs.first == news.tabID && split.focusedIndex == 1)
    #expect(w.model.allTabs.first { $0.tabID == split.paneIDs[1] }?.urlText == "https://a.example/")
    // Its own page is still closed, and a click over the split opens it.
    #expect(w.host.boundTab(of: pinID) == nil)
    try click(tile, modifiers: .option)
    #expect(w.model.activeTabID == w.host.boundTab(of: pinID)?.tabID)
    try click(tile, modifiers: .option)
    #expect(w.model.shownSplit == nil)
    #expect(w.model.activeTabID == w.host.boundTab(of: pinID)?.tabID)
  }

  /// favorites, "Favorite tiles show their Peek" and "A pressed favorite
  /// springs": the badge and the press move, or change at once under Reduce
  /// Motion, and a badge on its way out is gone in the end.
  @Test(arguments: [false, true])
  func thePeeksBadgeAndThePressMoveUnlessReduceMotionIsOn(reducesMotion: Bool) throws {
    let superview = try #require(view.superview), window = try #require(view.window)
    let tile = FavoriteTileView()
    tile.reducesMotion = { reducesMotion }
    superview.addSubview(constrained: tile)
    NSLayoutConstraint.activate([
      tile.leadingAnchor.constraint(equalTo: superview.leadingAnchor),
      tile.bottomAnchor.constraint(equalTo: superview.bottomAnchor), tile.widthAnchor.constraint(equalToConstant: 47),
    ])
    window.showOffScreen()
    defer {
      window.orderOut(nil)
      tile.removeFromSuperview()
    }
    func show(peek: FakeTab?) {
      tile.show(
        FavoriteTileView.Content(
          id: "mail", pages: [FavoriteTileView.Page(title: "Mail", icon: nil, menu: { [] })], isSelected: true,
          peek: peek, dragItem: .pin("mail"), open: {}))
    }
    let badge = try #require(tile.subviews.first { $0 is PeekBadgeView })
    func isMoving(_ view: NSView) -> Bool { view.layer?.animationKeys()?.isEmpty == false }

    // There before the tile was, as in a window that opens: it's in place.
    show(peek: FakeTab(id: 1, title: "Peek"))
    superview.layoutSubtreeIfNeeded()
    #expect(!badge.isHidden && !isMoving(badge))
    show(peek: nil)
    #expect(badge.isHidden == reducesMotion)
    settle { badge.isHidden }
    #expect(badge.isHidden && !isMoving(badge))
    show(peek: FakeTab(id: 1, title: "Peek"))
    #expect(!badge.isHidden && isMoving(badge) == !reducesMotion)

    let middle = NSPoint(x: tile.bounds.midX, y: tile.bounds.midY)
    tile.mouseDown(with: try event(.leftMouseDown, at: middle, of: tile))
    #expect((tile.layer?.animation(forKey: "press") != nil) == !reducesMotion)
  }

  /// A pressed tile draws smaller about its middle, as a pressed row does,
  /// and back at its size once the button is released or a drag starts
  /// (sidebar, "Pressing a row").
  @Test func aPressedTileShrinksUntilReleasedOrDragged() throws {
    addFavorites(1)
    let tile = try #require(view.tiles.first)
    let layer = try #require(tile.layer)
    let middle = NSPoint(x: tile.bounds.midX, y: tile.bounds.midY)
    var drags = 0
    tile.onDrag = { _, _, _ in drags += 1 }

    tile.mouseDown(with: try event(.leftMouseDown, at: middle, of: tile))
    #expect(tile.isPressed)
    #expect(!CATransform3DIsIdentity(layer.sublayerTransform))
    // The scale survives a layout pass.
    tile.needsLayout = true
    tile.layoutSubtreeIfNeeded()
    #expect(!CATransform3DIsIdentity(layer.sublayerTransform))
    tile.mouseUp(with: try event(.leftMouseUp, at: middle, of: tile))
    #expect(!tile.isPressed)
    #expect(CATransform3DIsIdentity(layer.sublayerTransform))

    // A drag lifts it at its size.
    tile.mouseDown(with: try event(.leftMouseDown, at: middle, of: tile))
    #expect(tile.isPressed)
    tile.mouseDragged(with: try event(.leftMouseDragged, at: NSPoint(x: middle.x + 10, y: middle.y), of: tile))
    #expect(drags == 1)
    #expect(!tile.isPressed)
    #expect(CATransform3DIsIdentity(layer.sublayerTransform))
  }

  /// The segments the lifted image draws a split's pages in: equal shares
  /// of the tile with a 1 pt line between them.
  @Test func aSplitTilesSegmentsShareItsWidth() {
    let tile = CGRect(x: 154 + 2.0 / 3, y: 0, width: 65 + 1.0 / 3, height: 47)
    #expect(FavoriteTileView.segments(count: 1, in: tile) == [tile])
    let segments = FavoriteTileView.segments(count: 2, in: tile)
    #expect(segments.count == 2)
    #expect(abs(segments[0].width - segments[1].width) < 0.001)
    #expect(abs(segments[0].minX - tile.minX) < 0.001)
    #expect(abs(segments[1].minX - segments[0].maxX - 1) < 0.001)
    #expect(abs(segments[1].maxX - tile.maxX) < 0.001)
    #expect(segments.allSatisfy { $0.height == 47 })
  }
}

/// A drag of one of Clair's rows or tiles over `view`, at `point` of it, with
/// no picture.
@MainActor
final class FakeDrag: NSObject, @MainActor NSDraggingInfo {
  private let view: NSView
  var point = NSPoint.zero
  let draggingPasteboard = NSPasteboard.withUniqueName()

  init(_ item: SidebarDragItem, over view: NSView) {
    self.view = view
    draggingPasteboard.setString(item.payload, forType: SidebarDragItem.pasteboardType)
  }

  var draggingDestinationWindow: NSWindow? { view.window }
  var draggingSourceOperationMask: NSDragOperation { [.move, .generic] }
  var draggingLocation: NSPoint { view.convert(point, to: nil) }
  var draggedImageLocation: NSPoint { draggingLocation }
  var draggedImage: NSImage? { nil }
  var draggingSource: Any? { view }
  let draggingSequenceNumber = 1
  var draggingFormation = NSDraggingFormation.none
  var animatesToDestination = false
  var numberOfValidItemsForDrop = 1
  let springLoadingHighlight = NSSpringLoadingHighlight.none

  func slideDraggedImage(to screenPoint: NSPoint) {}
  func enumerateDraggingItems(
    options: NSDraggingItemEnumerationOptions, for view: NSView?, classes: [AnyClass],
    searchOptions: [NSPasteboard.ReadingOptionKey: Any],
    using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
  ) {}
  func resetSpringLoading() {}
}

/// A container whose top is the top, as the sidebar's.
private final class FlippedTestView: NSView {
  override var isFlipped: Bool { true }
}

