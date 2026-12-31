// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Custom icons (tab-icons spec): what choosing, removing and copying one does
/// in a window, on the fake engine.
@MainActor
struct TabIconTests {
  @Test func anIconFollowsItsTabThroughPinning() throws {
    let w = PinWindow()
    let tab = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.setIcon("📚", for: .tab(tab.tabID))
    #expect(w.model.tabs.first?.customIcon == "📚")
    w.controller.pin(tab: tab.tabID)
    let pin = try #require(w.model.pins.first)
    #expect(pin.customIcon == "📚")
    w.controller.setIcon("📐", for: .pin(pin.pinID))
    w.controller.unpin(pin.pinID)
    #expect(w.model.tabs.first?.customIcon == "📐")
    w.controller.setIcon(nil, for: .tab(tab.tabID))
    #expect(w.model.tabs.first?.customIcon == nil)
  }

  @Test func pinningASplitKeepsItsPagesIcons() {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    let docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.setIcon("🗞️", for: .tab(news.tabID))
    w.browser.split(tab: news.tabID, with: docs.tabID, side: .trailing)
    w.controller.pin(tab: news.tabID)
    #expect(w.model.pinnedItems.first?.split?.pins.map(\.customIcon) == ["🗞️", nil])
  }

  /// "A pinned tab whose page isn't open": its copy shows, with its name and
  /// icon, and it stays closed.
  @Test func duplicatingAClosedPinnedTabKeepsItsNameAndIcon() throws {
    let w = PinWindow()
    w.browser.addTab(title: "News")
    let pinID = w.host.addPin(url: "https://docs.example/", title: "Docs", name: "Manual")
    w.controller.setIcon("📚", for: .pin(pinID))
    w.controller.duplicate(pin: pinID)
    let copy = try #require(w.model.tabs.first)
    #expect(w.model.tabs.count == 2)
    #expect(copy.name == "Manual" && copy.customIcon == "📚")
    #expect(w.model.activeTabID == copy.tabID)
    #expect(w.model.pins.first?.tabID == ClairTabIDNone)
    // The copy's icon is its own.
    w.controller.setIcon("📐", for: .tab(copy.tabID))
    #expect(w.model.pins.first?.customIcon == "📚")
  }

  /// Only one thing in the sidebar is edited at a time.
  @Test func anIconEditAndTheOtherEditsEndEachOther() {
    let w = PinWindow()
    let tab = w.browser.addTab(title: "News")
    let target = TabIconTarget.tab(tab.tabID), rename = RowRename(row: .tab(tab.tabID))
    w.controller.beginRenaming(rename)
    w.controller.beginChangingIcon(of: target)
    #expect(w.model.renaming == nil && w.model.iconEdit == target)
    w.controller.beginRenaming(rename)
    #expect(w.model.renaming == rename && w.model.iconEdit == nil)
    w.controller.beginChangingIcon(of: target)
    w.controller.beginChangingSpaceIcon()
    #expect(w.model.spaceHeaderEdit == .icon && w.model.iconEdit == nil)
    w.controller.beginChangingIcon(of: target)
    #expect(w.model.spaceHeaderEdit == nil)
    // The end of an edit another took over from leaves the other.
    w.controller.endChangingIcon(of: .pin("mail"))
    #expect(w.model.iconEdit == target)
    w.controller.close(tab: tab.tabID)
    #expect(w.model.iconEdit == nil)
  }
}

/// How an emoji is drawn in a favicon's place.
@MainActor
struct EmojiDrawingTests {
  private final class Host: NSView {
    let emoji: String
    let drawsFlipped: Bool
    init(_ emoji: String, flipped: Bool) {
      self.emoji = emoji
      drawsFlipped = flipped
      super.init(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { drawsFlipped }
    override func draw(_ dirtyRect: NSRect) { EmojiDrawing.draw(emoji, in: bounds.insetBy(dx: 4, dy: 4)) }
  }

  private func bitmap(of view: NSView) throws -> NSBitmapImageRep {
    let bitmap = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: bitmap)
    return bitmap
  }

  /// The ink fills the square, in its middle, not cut by its edges, upright in
  /// a flipped view, as a row is, and an unflipped one: most of a triangle that
  /// points down is in the upper half.
  @Test(arguments: [true, false])
  func anEmojiFillsItsSquare(flipped: Bool) throws {
    let black = try bitmap(of: Host("⚫️", flipped: flipped))
    let scale = CGFloat(black.pixelsWide) / 24
    var ink = NSRect.null
    for y in 0..<black.pixelsHigh {
      for x in 0..<black.pixelsWide where (black.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.2 {
        ink = ink.union(NSRect(x: CGFloat(x) / scale, y: CGFloat(y) / scale, width: 1 / scale, height: 1 / scale))
      }
    }
    #expect(abs(ink.midX - 12) <= 0.75 && abs(ink.midY - 12) <= 0.75, "\(ink)")
    #expect(ink.width > 14 && ink.width <= 17 && ink.height > 14 && ink.height <= 17, "\(ink)")
    let triangle = try bitmap(of: Host("🔻", flipped: flipped))
    func red(_ rows: Range<Int>) -> Int {
      rows.reduce(0) { count, y in
        count
          + (0..<triangle.pixelsWide).filter { x in
            guard let color = triangle.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
            return color.alphaComponent > 0.5 && color.redComponent > 0.6 && color.greenComponent < 0.4
          }.count
      }
    }
    let half = triangle.pixelsHigh / 2
    #expect(red(0..<half) > red(half..<triangle.pixelsHigh))
  }

  /// "A black emoji in Dark Mode": it isn't inked white, as a black favicon is,
  /// nor is a menu's a template.
  @Test func aBlackEmojiStaysBlack() throws {
    let icon = PageIconView()
    icon.appearance = NSAppearance(named: .darkAqua)
    icon.frame = NSRect(x: 0, y: 0, width: 18, height: 18)
    icon.icon = PageIconView.Icon(.emoji("⚫️"))
    let bitmap = try bitmap(of: icon)
    let middle = try #require(
      bitmap.colorAt(x: bitmap.pixelsWide / 2, y: bitmap.pixelsHigh / 2)?.usingColorSpace(.sRGB))
    #expect(middle.alphaComponent > 0.9 && middle.brightnessComponent < 0.5)
    #expect(!HistoryMenuBuilder.icon(.emoji("⚫️")).isTemplate)
  }

  /// "The shown favorite's ring": the emoji's main colour.
  @Test func anEmojiTintsItsTile() throws {
    let green = try #require(IconColor.tint(of: TabIcon.emoji("🍏").image))
    #expect(green.greenComponent > green.redComponent && green.greenComponent > green.blueComponent)
    #expect(IconColor.tint(of: TabIcon.emoji("⚫️").image) == nil)
  }
}

/// The dashed square on a row and on a tile while its icon is chosen.
@MainActor
@Suite(.readsTheLayoutLogAfterEachTest)
struct TabIconPickerTests {
  private func edit(_ target: TabIconTarget) -> TabIconEdit { TabIconEdit(target: target, icon: nil, actions: nil) }

  private func tile(picking: Bool) -> FavoriteTileView {
    let tile = FavoriteTileView()
    tile.show(
      FavoriteTileView.Content(
        id: "mail", pages: [FavoriteTileView.Page(title: "Mail", icon: .emoji("📬"), menu: { [] })], isSelected: true,
        peek: nil, iconEdit: picking ? edit(.pin("mail")) : nil, dragItem: .pin("mail"), open: {}))
    return tile
  }

  @Test func aRowAndATileAreSoundWhileTheirIconIsChosen() {
    let row = TabCell(frame: .zero)
    row.show(
      .tab(
        TabCell.Content(
          tab: FakeTab(id: 1, title: String(repeating: "A long page title ", count: 6), isAudible: true),
          isActive: true, canPin: true, iconEdit: edit(.tab(1)))), id: "tab", indent: 0)
    #expect(row.iconPicker != nil)
    expectSoundLayout(of: row, sizes: [164, 500].map { NSSize(width: $0, height: Metrics.Row.pitch) })
    // The smallest and the largest tile (FavoritesViewTests).
    expectSoundLayout(of: tile(picking: true), sizes: [31, 484].map { NSSize(width: $0, height: 47) })
  }

  /// A favorited split's segments each say their page's icon.
  @Test func aSplitsTileReadsEachPagesIcon() {
    let tile = FavoriteTileView()
    tile.show(
      FavoriteTileView.Content(
        id: "split",
        pages: [("News", TabIcon.emoji("🗞️")), ("Docs", nil)].map {
          FavoriteTileView.Page(title: $0.0, icon: $0.1, menu: { [] })
        }, isSelected: false, peek: nil, dragItem: .pin("news"), open: {}))
    let chips = (tile.accessibilityChildren() ?? []).compactMap { $0 as? NSView }
    #expect(chips.map { $0.accessibilityValue() as? String } == ["🗞️", nil])
    #expect(tile.accessibilityValue() == nil)
  }

  /// A cell or a tile given another tab, or whose edit ended, puts the picker
  /// away; its own row's change keeps it.
  @Test func thePickerGoesWithItsTab() async throws {
    let row = TabCell(frame: .zero)
    func show(_ id: TabID, edit: TabIconEdit?) {
      row.show(
        .tab(TabCell.Content(tab: FakeTab(id: id, title: "\(id)"), isActive: false, canPin: true, iconEdit: edit)),
        id: "tab-\(id)", indent: 0)
    }
    show(1, edit: edit(.tab(1)))
    let picker = try #require(row.iconPicker)
    show(1, edit: TabIconEdit(target: .tab(1), icon: "🍎", actions: nil))
    #expect(row.iconPicker === picker && picker.picker.icon == "🍎" && picker.picker.isPicking)
    show(2, edit: nil)
    #expect(row.iconPicker == nil)
    // It gives the keyboard up a turn later.
    for _ in 0..<100 where picker.superview != nil { try await Task.sleep(for: .milliseconds(10)) }
    #expect(picker.superview == nil && !picker.picker.isPicking)
  }

  /// The tile follows the model: the picker, and then the icon.
  @Test func aTileFollowsItsPinsIcon() throws {
    let w = PinWindow()
    let pinID = w.host.addPin(url: "https://mail.example/", title: "Mail", inSpace: nil)
    let view = FavoritesView(model: w.model, actions: w.controller)
    view.frame = NSRect(x: 0, y: 0, width: 240, height: 80)
    view.updateConstraintsForSubtreeIfNeeded()
    view.layoutSubtreeIfNeeded()
    let tile = try #require(view.tiles.first)
    #expect(tile.iconPicker == nil)
    w.controller.beginChangingIcon(of: .pin(pinID))
    view.updateConstraintsForSubtreeIfNeeded()
    let picker = try #require(tile.iconPicker?.picker)
    #expect((tile.accessibilityChildren() ?? []).contains { $0 as? NSView === picker })
    w.controller.setIcon("📬", for: .pin(pinID))
    w.controller.endChangingIcon(of: .pin(pinID))
    view.updateConstraintsForSubtreeIfNeeded()
    #expect(tile.iconPicker == nil)
    #expect(tile.content?.pages.first?.icon == .emoji("📬"))
  }
}
