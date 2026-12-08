// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The favorites' AppKit view: what it shows, where its tiles go, the room
/// they make for a drag, and the drop zone closing when a drag ends
/// (migrate-sidebar-to-appkit D19).
@MainActor
@Suite(.serialized)
struct FavoritesViewTests {
  /// The tests' windows, kept until the end.
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "FavoritesViewTests")
  private let view: FavoritesView

  init() {
    view = FavoritesView(model: w.model, actions: w.controller)
    view.frame = NSRect(x: 0, y: 0, width: SidebarState.defaultWidth, height: 200)
    let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(view)
    Self.windows.append(window)
    settle()
  }

  /// Lets the view follow the model, and lays it out.
  private func settle(for seconds: TimeInterval = 0.05) {
    RunLoop.main.run(until: .now + seconds)
    view.layoutSubtreeIfNeeded()
  }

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

  @Test func tilesSitAsTheLayoutPlacesThemOnWholePixels() {
    for index in 0..<5 { w.host.addPin(url: "https://\(index).example/", title: "\(index)", inSpace: nil) }
    settle()
    // Three columns of 65⅓ pt, each edge on the window's nearest pixel.
    let scale = view.window?.backingScaleFactor ?? 2
    let layout = FavoritesLayout(count: 5, width: SidebarState.defaultWidth)
    let edges = (0..<5).map { index in
      let frame = layout.frame(of: index)
      return (
        FavoriteTileView.onPixel(frame.minX, offset: 0, scale: scale),
        FavoriteTileView.onPixel(frame.maxX, offset: 0, scale: scale))
    }
    #expect(view.tiles.map(\.frame.minX) == edges.map(\.0))
    #expect(view.tiles.map(\.frame.width) == edges.map { $0.1 - $0.0 })
    #expect(view.tiles.map(\.frame.minY) == [8, 8, 8, 63, 63])
    // On a Retina display, SwiftUI's tiles were 65.5, 65 and 65.5 pt wide.
    if scale == 2 {
      #expect(view.tiles.map(\.frame.minX) == [8, 81.5, 154.5, 8, 81.5])
      #expect(view.tiles.map(\.frame.width) == [65.5, 65, 65.5, 65.5, 65])
    }
  }

  @Test func tilesMakeRoomForADrag() {
    for index in 0..<2 { w.host.addPin(url: "https://\(index).example/", title: "\(index)", inSpace: nil) }
    settle()
    w.model.favoritesDropSlot = 1
    settle(for: 0.5)
    #expect(view.section == .grid(count: 2, slot: 1))
    // Three slots, the second left empty.
    let layout = FavoritesLayout(count: 3, width: SidebarState.defaultWidth)
    #expect(abs(view.tiles[0].frame.minX - layout.frame(of: 0).minX) < 0.5)
    #expect(abs(view.tiles[1].frame.minX - layout.frame(of: 2).minX) < 0.5)
    #expect(FavoritesView.Section.grid(count: 4, slot: 0).stackHeight(width: SidebarState.defaultWidth) == 118)
  }

  /// Out of its window, the view draws no frames, so the tiles go straight
  /// to their new places rather than stopping on the way.
  @Test func tilesLeavingTheirWindowEndTheirMove() throws {
    for index in 0..<2 { w.host.addPin(url: "https://\(index).example/", title: "\(index)", inSpace: nil) }
    settle()
    let window = try #require(view.window)
    // On screen, so the tiles move a frame at a time.
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    w.model.favoritesDropSlot = 1
    RunLoop.main.run(until: .now + 0.01)
    view.removeFromSuperview()
    defer { window.contentView?.addSubview(view) }
    view.layoutSubtreeIfNeeded()
    let layout = FavoritesLayout(count: 3, width: SidebarState.defaultWidth)
    #expect(abs(view.tiles[1].frame.minX - layout.frame(of: 2).minX) < 0.5)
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

  @Test func theSectionTakesItsRoom() {
    let width = SidebarState.defaultWidth
    #expect(FavoritesView.Section.hint.stackHeight(width: width) == 113.5)
    #expect(FavoritesView.Section.dropZone(isOpen: true).stackHeight(width: width) == 113.5)
    #expect(FavoritesView.Section.dropZone(isOpen: false).stackHeight(width: width) == 0)
    // Closed, the zone's opener still reaches down to the Space header.
    #expect(FavoritesView.Section.dropZone(isOpen: false).viewHeight(width: width) == FavoritesView.openerGap)
    #expect(!FavoritesView.Section.dropZone(isOpen: false).isShown)
    #expect(FavoritesView.Section.none.stackHeight(width: width) == 0)
  }

  @Test func theBoxGrowsWhenItsTextNeedsMoreLines() {
    // English fits Arc's height at the default width…
    let boxWidth = SidebarState.defaultWidth - 2 * FavoritesLayout.inset
    #expect(FavoritesBoxView.height(width: boxWidth) == FavoritesBoxView.minimumHeight)
    // …and narrower, where its message takes more lines, the box grows to
    // show them rather than cutting the text.
    #expect(FavoritesBoxView.height(width: 100) > FavoritesBoxView.minimumHeight)
    #expect(FavoritesView.Section.hint.stackHeight(width: 100 + 2 * FavoritesLayout.inset) == FavoritesBoxView.sectionHeight(width: 100))
  }

  @Test func iconsAndSegmentsAreRoundedAsSwiftUIRoundsThem() {
    // SwiftUI rounds where a view was laid out, from the window's edge, half
    // a pixel going up. Five tiles at 228 pt are 65⅓ pt wide, the third laid
    // out 154⅔ pt in and drawn from 154.5: its 15 pt globe went 25.5 pt in,
    // the first tile's 25 pt in.
    #expect(FavoriteTileView.onPixel(8 + 25 + 1.0 / 6, offset: 0, scale: 2) == 33)
    #expect(FavoriteTileView.onPixel(154 + 2.0 / 3 + 25 + 1.0 / 6, offset: 0, scale: 2) == 180)
    // That tile as a split: its first globe was laid out at 163.25 pt and
    // drawn at 163.5.
    let segments = FavoriteTileView.segments(
      count: 2, in: CGRect(x: 154 + 2.0 / 3, y: 0, width: 65 + 1.0 / 3, height: 47))
    #expect(FavoriteTileView.onPixel(segments[0].midX - 7.5, offset: 0, scale: 2) == 163.5)
    // Its chips, as SwiftUI's accessibility frames gave them: 154.5 to 187,
    // and 188 to 220.
    #expect(segments.map { FavoriteTileView.onPixel($0.minX, offset: 0, scale: 2) } == [154.5, 188])
    #expect(segments.map { FavoriteTileView.onPixel($0.maxX, offset: 0, scale: 2) } == [187, 220])
  }
}
