// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The rows of the tab list as cells.
@MainActor
struct TabListCellTests {
  private func cell<Cell: TabListCell>(_ type: Cell.Type, _ content: TabListContent, id: String = "row") -> Cell {
    let cell = type.init(frame: NSRect(x: 0, y: 0, width: 228, height: Metrics.Row.pitch))
    cell.show(content, id: id, indent: 0)
    lay(out: cell)
    return cell
  }

  private func lay(out cell: TabListCell) {
    cell.layoutSubtreeIfNeeded()
    cell.layout()
    cell.box.layout()
  }

  /// Where `view` is in the row's box: for a label, its text's place, which
  /// is its alignment rectangle.
  private func frame(of view: NSView, in cell: TabListCell) -> NSRect {
    guard let superview = view.superview else { return .zero }
    return superview.convert(view.alignmentRect(forFrame: view.frame), to: cell.box)
  }

  /// The element in the cell with that identifier, unless it's hidden.
  private func element(_ identifier: String, in cell: NSView) -> NSView? {
    for view in cell.subviews where !view.isHidden {
      if view.accessibilityIdentifier() == identifier { return view }
      if let found = element(identifier, in: view) { return found }
    }
    return nil
  }

  private func tab(_ tab: FakeTab, isActive: Bool = false, canPin: Bool = true, rename: RowRename? = nil)
    -> TabListContent
  {
    .tab(TabCell.Content(tab: tab, isActive: isActive, canPin: canPin, rename: rename))
  }

  @Test func aTodayTab() throws {
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "News"), isActive: true))
    #expect(cell.box.accessibilityIdentifier() == "clair.tabRow")
    #expect(cell.box.accessibilityLabel() == "News")
    #expect(cell.box.isAccessibilitySelected())
    #expect(cell.box.frame == NSRect(x: 8, y: 0, width: 212, height: 41))
    let title = try #require(element("clair.tabTitle", in: cell) as? NSTextField)
    #expect(title.stringValue == "News")
    // 9 pt to the favicon, 18 pt wide, 8 pt to the title, which ends 21 pt
    // before the pill's end.
    #expect(frame(of: title, in: cell).minX == 35)
    #expect(frame(of: title, in: cell).maxX == 191)
    #expect(element("clair.tabSpeaker", in: cell) == nil)
    #expect(element("clair.tabClose", in: cell) == nil)
    #expect(element("clair.peekBadge", in: cell) == nil)
  }

  @Test func itsNameReplacesItsTitle() {
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "News", name: "Daily")))
    #expect(cell.box.accessibilityLabel() == "Daily")
    #expect(cell.box.titleTooltip == TitleTooltip(title: "Daily", hint: .rename))
  }

  @Test func theSpeakerMakesRoom() throws {
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "Song", isAudible: true)))
    let speaker = try #require(element("clair.tabSpeaker", in: cell) as? SpeakerButtonView)
    // Between the favicon and the title: 4.5 pt from the favicon, 5.5 pt to
    // the title.
    #expect(nearly(frame(of: speaker, in: cell).minX, 31.5, in: cell))
    #expect(speaker.help == "Mute this tab")
    #expect(frame(of: try #require(element("clair.tabTitle", in: cell)), in: cell).minX == 63)
    // A row shown for another tab is there at once.
    cell.show(tab(FakeTab(id: 2, title: "Quiet")), id: "other", indent: 0)
    lay(out: cell)
    #expect(element("clair.tabSpeaker", in: cell) == nil)
    #expect(frame(of: try #require(element("clair.tabTitle", in: cell)), in: cell).minX == 35)
  }

  @Test func aPeekShowsItsBadge() throws {
    let content = TabCell.Content(
      tab: FakeTab(id: 1, title: "News", peekID: 2), isActive: false,
      peek: FakeTab(id: 2, title: "Story", peekParentID: 1))
    let cell = cell(TabCell.self, .tab(content))
    let badge = try #require(element("clair.peekBadge", in: cell))
    #expect(badge.accessibilityLabel() == "Peek: Story")
    // 24 pt, 6 pt from the pill's end.
    #expect(frame(of: badge, in: cell) == NSRect(x: 182, y: 8, width: 24, height: 24))
  }

  @Test func aRenameTurnsTheTitleIntoAField() throws {
    let rename = RowRename(row: .tab(1))
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "News"), rename: rename))
    let field = try #require(element("clair.renameField", in: cell) as? RenameField)
    #expect(field.stringValue == "News")
    #expect(element("clair.tabTitle", in: cell) == nil)
    // VoiceOver, and the runtime suite, find the field among the row's own.
    let elements = try #require(cell.box.accessibilityChildren() as? [NSObject])
    #expect(elements.contains { $0 === field || $0 === field.cell })
    #expect(!elements.contains { $0 === cell.titleLabel || $0 === cell.titleLabel.cell })
    // It stays through updates, and another rename makes another field.
    field.stringValue = "Draft"
    cell.show(tab(FakeTab(id: 1, title: "News 2"), rename: rename), id: "row", indent: 0)
    #expect(element("clair.renameField", in: cell) === field)
    #expect(field.stringValue == "Draft")
    #expect(field.placeholderString == "News 2")
    cell.show(
      tab(FakeTab(id: 1, title: "News"), rename: RowRename(row: .tab(1))), id: "row",
      indent: 0)
    #expect(element("clair.renameField", in: cell) !== field)
    cell.show(tab(FakeTab(id: 1, title: "News")), id: "row", indent: 0)
    #expect(element("clair.renameField", in: cell) == nil)
    #expect(element("clair.tabTitle", in: cell) != nil)
  }

  @Test func aDoubleClickRenames() {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News")
    func cell(canPin: Bool) -> TabCell {
      self.cell(
        TabCell.self,
        .tab(TabCell.Content(tab: news, isActive: true, canPin: canPin, actions: w.controller)))
    }
    cell(canPin: false).doubleClick(at: NSPoint(x: 100, y: 20), after: nil)
    #expect(w.model.renaming == nil)
    cell(canPin: true).doubleClick(at: NSPoint(x: 43, y: 20), after: nil)
    #expect(w.model.renaming?.row == .tab(news.tabID))
    let pin = FakePin(id: "mail", url: "https://mail.example/", title: "Mail")
    let pinned = self.cell(
      PinCell.self,
      .pin(PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: false, actions: w.controller)))
    pinned.doubleClick(at: NSPoint(x: 43, y: 20), after: nil)
    #expect(w.model.renaming?.row == .pin("mail"))
  }

  @Test func menusAndMiddleClicksAreInTheRowsBox() {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News")
    let cell = cell(
      TabCell.self,
      .tab(TabCell.Content(tab: news, isActive: true, canPin: true, actions: w.controller)))
    #expect(cell.menuEntries(at: NSPoint(x: 4, y: 20)) == nil)
    #expect(cell.menuEntries(at: NSPoint(x: 60, y: 20))?.contains { $0.title == "Copy Link" } == true)
    #expect(cell.middleClickAction(at: NSPoint(x: 4, y: 20)) == nil)
    #expect(w.host.tab(news.tabID) != nil)
    let action = cell.middleClickAction(at: NSPoint(x: 60, y: 20))
    // The tab that was pressed, though the row shows another by now.
    cell.show(
      .tab(TabCell.Content(tab: FakeTab(id: 99), isActive: false, actions: w.controller)), id: "row",
      indent: 0)
    action?()
    #expect(w.host.tab(news.tabID) == nil)
  }

  @Test func aPinnedTab() throws {
    func cell(_ pin: FakePin, isActive: Bool) -> PinCell {
      self.cell(
        PinCell.self, .pin(PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: isActive)))
    }
    let closed = cell(FakePin(id: "mail", url: "https://mail.example/", title: "Mail"), isActive: false)
    #expect(closed.box.accessibilityIdentifier() == "clair.pinRow")
    #expect(closed.button.accessibilityIdentifier() == "clair.pinRemove")
    #expect(element("clair.backToPinnedURL", in: closed) == nil)
    let active = cell(
      FakePin(id: "mail", url: "https://mail.example/", title: "Mail", tab: FakeTab(id: 1)), isActive: true)
    #expect(active.button.accessibilityIdentifier() == "clair.pinClose")
    #expect(active.button.shortcut == ["⌘", "W"])
    #expect(active.box.isAccessibilitySelected())
    // Open but not selected: ×, as on a closed one.
    let open = cell(
      FakePin(id: "mail", url: "https://mail.example/", title: "Mail", tab: FakeTab(id: 1)), isActive: false)
    #expect(open.button.accessibilityIdentifier() == "clair.pinRemove")
    #expect(open.button.shortcut.isEmpty)
    #expect(!open.box.isAccessibilitySelected())
  }

  @Test func aFolder() throws {
    let w = PinWindow()
    let open = FakePin(id: "spec", url: "https://spec.example/", title: "Spec", tab: FakeTab(id: 1))
    let folder = FakeFolder(id: "docs", name: "Docs", isOpen: false, pins: [open])
    let cell = cell(FolderCell.self, .folder(FolderCell.Content(folder: folder, actions: w.controller)))
    #expect(cell.box.accessibilityIdentifier() == "clair.folderRow")
    #expect(element("clair.folderIcon", in: cell)?.accessibilityLabel() == "Closed, with open tabs")
    #expect(element("clair.folderName", in: cell) != nil)
    #expect(element("clair.folderClose", in: cell) == nil)
    #expect(cell.menuEntries(at: NSPoint(x: 60, y: 20))?.isEmpty == false)
    #expect(cell.box.accessibilityPerformPress())
    let rename = RowRename(row: .folder("docs"))
    cell.show(
      .folder(FolderCell.Content(folder: folder, rename: rename, actions: w.controller)), id: "row", indent: 0)
    #expect(!cell.box.accessibilityPerformPress())
    cell.show(.folder(FolderCell.Content(folder: FakeFolder(id: "docs", name: "Docs", pins: [open]))), id: "row", indent: 0)
    #expect(element("clair.folderIcon", in: cell)?.accessibilityLabel() == "Open")
  }

  // MARK: The folder's icon

  /// The kinds of a path's elements, in order.
  private func elements(of path: CGPath) -> [CGPathElementType] {
    var types: [CGPathElementType] = []
    path.applyWithBlock { types.append($0.pointee.type) }
    return types
  }

  /// A shape layer tweens between two paths only when their elements match.
  @Test func theIconsClosedAndOpenPathsTween() {
    #expect(elements(of: FolderIconView.back(isOpen: false)) == elements(of: FolderIconView.back(isOpen: true)))
    #expect(elements(of: FolderIconView.front(isOpen: false)) == elements(of: FolderIconView.front(isOpen: true)))
    #expect(FolderIconView.front(isOpen: false) != FolderIconView.front(isOpen: true))
  }

  /// Tinted in Light Mode; in Dark Mode, the sidebar's own colour, opaque and
  /// lighter, whatever the tint.
  @Test func theIconIsTintedForLightAndDarkMode() {
    typealias Colors = FolderIconView.Colors
    let blue = NSColor(srgbRed: 0.05, green: 0.09, blue: 1, alpha: 1)
    let light = Colors(tint: blue, isDark: false)
    let dark = Colors(tint: blue, isDark: true)
    #expect(light.outline == blue && light.front != blue && light.back != light.front)
    #expect(Colors(tint: .systemGreen, isDark: false) != light)
    #expect(dark.front == dark.back && dark.front.alphaComponent == 1)
    #expect(dark.outline.brightnessComponent > dark.front.brightnessComponent)
    #expect(Colors(tint: .systemGreen, isDark: true) == dark)
  }

  /// The icon animates as its own folder opens or closes in a window, and
  /// shows its state at once for another row's folder, for "•••" coming
  /// alone, and with Reduce Motion.
  @Test func theIconAnimatesOnlyAsItsFolderOpensOrCloses() throws {
    let w = PinWindow()
    func content(open: Bool, listing: Bool = false) -> TabListContent {
      let pin = FakePin(id: "spec", url: "https://spec.example/", title: "Spec", tab: listing ? FakeTab(id: 1) : nil)
      return .folder(
        FolderCell.Content(folder: FakeFolder(id: "docs", name: "Docs", isOpen: open, pins: [pin]), actions: w.controller))
    }
    let cell = cell(FolderCell.self, content(open: false))
    let window = NSWindow(contentRect: cell.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(cell)
    let icon = try #require(element("clair.folderIcon", in: cell) as? FolderIconView)
    func animates() -> Bool { icon.front.isAnimating }
    cell.reducesMotion = { false }
    cell.show(content(open: true), id: "row", indent: 0)
    #expect(animates())
    #expect(icon.front.path == FolderIconView.front(isOpen: true))
    // The same row shown again goes on; another open folder's row doesn't.
    cell.show(content(open: true), id: "row", indent: 0)
    #expect(animates())
    cell.show(content(open: true), id: "reused", indent: 0)
    #expect(!animates())
    cell.show(content(open: true), id: "row", indent: 0)
    cell.show(content(open: false), id: "row", indent: 0)
    cell.show(content(open: true), id: "row", indent: 0)
    #expect(animates())
    cell.show(content(open: false, listing: true), id: "row", indent: 0)
    #expect(animates())
    #expect(icon.dots.opacity == 1)
    // "•••" going alone.
    cell.show(content(open: false), id: "row", indent: 0)
    #expect(!animates())
    #expect(icon.dots.opacity == 0)
    // Another row's folder in the same cell.
    cell.show(content(open: true), id: "other", indent: 0)
    #expect(!animates())
    #expect(icon.front.path == FolderIconView.front(isOpen: true))
    cell.reducesMotion = { true }
    cell.show(content(open: false), id: "other", indent: 0)
    #expect(!animates())
    #expect(icon.front.path == FolderIconView.front(isOpen: false))
  }

  /// A pinned tab that plays sound shows the speaker a Today tab does.
  @Test func aPinnedTabsSpeaker() throws {
    func content(_ tab: FakeTab, navigated: Bool = false) -> TabListContent {
      .pin(
        PinCell.Content(
          pin: FakePin(id: "song", url: "https://song.example/", title: "Song", tab: tab, isAtPinnedURL: !navigated),
          tab: tab, peek: nil, isActive: false))
    }
    let cell = cell(PinCell.self, content(FakeTab(id: 1, title: "Song", isAudible: true)))
    let speaker = try #require(element("clair.tabSpeaker", in: cell) as? SpeakerButtonView)
    #expect(speaker.help == "Mute this tab")
    #expect(nearly(frame(of: speaker, in: cell).minX, 31.5, in: cell))
    #expect(frame(of: try #require(element("clair.tabTitle", in: cell)), in: cell).minX == 27 + TabCell.roomWithSpeaker)
    // After the "/", which starts 10 pt after the icon.
    cell.show(content(FakeTab(id: 1, title: "Song", isMuted: true), navigated: true), id: "row", indent: 0)
    lay(out: cell)
    #expect(speaker.help == "Unmute this tab")
    #expect(frame(of: speaker, in: cell).minX == 37)
    cell.show(content(FakeTab(id: 1, title: "Song"), navigated: true), id: "row", indent: 0)
    lay(out: cell)
    #expect(element("clair.tabSpeaker", in: cell) == nil)
    #expect(frame(of: try #require(element("clair.tabTitle", in: cell)), in: cell).minX == 37)
  }

  /// A middle click does what the row's button does: − on the selected pinned
  /// tab, × on any other.
  @Test func aMiddleClickOnAPinnedTab() throws {
    let w = PinWindow()
    let mail = w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.controller.openPin(mail)
    func middleClick(isActive: Bool) throws {
      let pin = try #require(w.model.spaces.pin(mail))
      let content = PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: isActive, actions: w.controller)
      let cell = self.cell(PinCell.self, .pin(content))
      let action = try #require(cell.middleClickAction(at: NSPoint(x: 60, y: 20)))
      action()
    }
    try middleClick(isActive: true)
    #expect(w.model.spaces.pin(mail).map { $0.tabID == ClairTabIDNone } == true)
    try middleClick(isActive: false)
    #expect(w.model.spaces.pin(mail) == nil)
  }

  /// At the narrowest sidebar, seven folders deep.
  @Test func theDeepestRowKeepsItsIconWhole() throws {
    let pin = FakePin(id: "spec", url: "https://spec.example/", title: "Spec", tab: FakeTab(id: 1, title: "Spec"))
    // A list as wide as the sidebar holds the cell to its width.
    let list = NSView(frame: NSRect(x: 0, y: 0, width: 164, height: Metrics.Row.pitch))
    let cell = PinCell(frame: .zero)
    list.addSubview(constrained: cell)
    NSLayoutConstraint.activate([
      list.widthAnchor.constraint(equalToConstant: 164), list.heightAnchor.constraint(equalToConstant: Metrics.Row.pitch),
      cell.leadingAnchor.constraint(equalTo: list.leadingAnchor), cell.trailingAnchor.constraint(equalTo: list.trailingAnchor),
      cell.topAnchor.constraint(equalTo: list.topAnchor), cell.bottomAnchor.constraint(equalTo: list.bottomAnchor),
    ])
    cell.show(
      .pin(PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: true)), id: "row",
      indent: 7 * Metrics.Folder.indent)
    list.layoutSubtreeIfNeeded()
    let icon = try #require(element("clair.pageIcon", in: cell) ?? cell.box.subviews.first { $0 is PageIconView })
    #expect(cell.box.frame.width == 36)
    #expect(frame(of: icon, in: cell) == NSRect(x: 9, y: 11, width: 18, height: 18))
    // Hovered, it moves past the pill's edge beside the button.
    cell.setButtonHidden(false)
    list.layoutSubtreeIfNeeded()
    let button = try #require(element("clair.pinClose", in: cell))
    #expect(frame(of: icon, in: cell) == NSRect(x: -4, y: 11, width: 18, height: 18))
    #expect(frame(of: button, in: cell).minX == 5)
    #expect(!cell.clipsToBounds && !cell.box.clipsToBounds)
    // A Peek's badge has no room, and leaves the icon where it is.
    let parent = FakeTab(id: 1, title: "Spec", peekID: 2)
    cell.show(
      .pin(
        PinCell.Content(
          pin: pin, tab: parent, peek: FakeTab(id: 2, title: "Story", peekParentID: 1), isActive: true)), id: "row", indent: 7 * Metrics.Folder.indent)
    cell.setButtonHidden(false)
    list.needsLayout = true
    list.layoutSubtreeIfNeeded()
    #expect(frame(of: icon, in: cell) == NSRect(x: -4, y: 11, width: 18, height: 18))
    #expect(cell.badge?.alphaValue == 0)
    // Where the two overlap, the icon's press isn't the button's.
    #expect(button.hitTest(NSPoint(x: 10, y: 20)) == nil)
    #expect(button.hitTest(NSPoint(x: 20, y: 20)) != nil)
  }

  @Test func aSplitsChips() throws {
    var middleClicks = 0
    let content = SplitCell.Content(
      pages: ["A", "B"].map { SplitChipPage(title: $0, icon: nil, tab: nil, pin: nil) }, isActive: true, button: nil, onActivate: {}, onButton: {}, onChipClose: { _ in },
      onMiddleClick: { middleClicks += 1 }, menuItems: { [.action("Split", {})] })
    let cell = cell(SplitCell.self, .split(content))
    #expect(cell.box.accessibilityLabel() == "A, B")
    let chips = try (0...1).map { try #require(element("clair.splitChip.\($0)", in: cell)) }
    // Half the room each, on whole pixels: a point apart at 1x.
    let chipFrames = chips.map { frame(of: $0, in: cell) }
    #expect(chipFrames[0].minX == 4 && nearly(chipFrames[1].minX, 107.5, in: cell))
    #expect(chipFrames.allSatisfy { nearly($0.width, 100.5, in: cell) })
    #expect(nearly(chipFrames[1].minX - chipFrames[0].maxX, Metrics.Split.chipGap, in: cell))
    #expect(chips.map { $0.accessibilityLabel() } == ["A", "B"])
    // The row has the split's one menu, on either chip or between them, and a
    // middle-click closes the split. The gap between the chips, from the
    // box's coordinates to the cell's.
    let gap = cell.convert(NSPoint(x: chipFrames[0].maxX + Metrics.Split.chipGap / 2, y: 20), from: cell.box)
    for point in [NSPoint(x: 60, y: 20), NSPoint(x: gap.x, y: 20), NSPoint(x: 160, y: 20)] {
      #expect(cell.menuEntries(at: point)?.first?.title == "Split")
    }
    cell.middleClickAction(at: NSPoint(x: 160, y: 20))?()
    #expect(middleClicks == 1)
  }

  @Test func theBoundary() throws {
    let w = PinWindow()
    func content(showsDivider: Bool, showsClear: Bool) -> TabListContent {
      .boundary(
        BoundaryCell.Content(
          showsDivider: showsDivider, showsClear: showsClear, isHighlighted: false,
          menuItems: [.action("New Space", {})], actions: w.controller))
    }
    let cell = BoundaryCell(frame: NSRect(x: 0, y: 0, width: 228, height: Metrics.Row.pitch + Metrics.Divider.height))
    cell.show(content(showsDivider: true, showsClear: false), id: "boundary", indent: 0)
    lay(out: cell)
    #expect(element("clair.todayDivider", in: cell) != nil)
    #expect(element("clair.clearToday", in: cell) == nil)
    #expect(!cell.isNewTab(at: NSPoint(x: 60, y: 8)))
    #expect(cell.isNewTab(at: NSPoint(x: 60, y: 30)))
    #expect(cell.menuEntries(at: NSPoint(x: 60, y: 8)) == nil)
    #expect(cell.menuEntries(at: NSPoint(x: 60, y: 30))?.first?.title == "New Space")
    cell.show(content(showsDivider: true, showsClear: true), id: "boundary", indent: 0)
    #expect(element("clair.clearToday", in: cell)?.accessibilityLabel() == "Clear")
    cell.show(content(showsDivider: false, showsClear: false), id: "boundary", indent: 0)
    lay(out: cell)
    #expect(element("clair.todayDivider", in: cell) == nil)
    #expect(cell.isNewTab(at: NSPoint(x: 60, y: 8)))
  }

  @Test func theSplitPreviewReplacesTheRow() {
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "News")))
    cell.setSplitPreview(SplitChipPage(title: "News", icon: nil, tab: nil, pin: nil), side: .leading)
    #expect(cell.box.isHidden)
    #expect(element("clair.splitPreview", in: cell)?.accessibilityLabel() == "News")
    cell.setSplitPreview(nil, side: .leading)
    #expect(!cell.box.isHidden)
    #expect(element("clair.splitPreview", in: cell) == nil)
    // A reused cell shows its new row.
    cell.setSplitPreview(SplitChipPage(title: "News", icon: nil, tab: nil, pin: nil), side: .leading)
    cell.show(tab(FakeTab(id: 2, title: "Docs")), id: "other", indent: 0)
    #expect(!cell.box.isHidden)
  }
}

/// The table's mouse: the press, the click and what's dragged.
@MainActor
struct TabListTableMouseTests {
  private final class Log {
    var opened: [Int] = []
    var newTabs = 0
  }

  private let log = Log()
  private let w: PinWindow
  private let window: NSWindow
  private let coordinator: TabListTable.Coordinator
  private let table: TabListTableView

  /// A folder, "New Tab" with the divider over it, and a Today tab.
  init() throws {
    w = PinWindow(suite: "TabListTableMouseTests")
    let folder = w.host.addFolder("Docs")
    let model = w.model
    let tab = w.browser.addTab(title: "News")
    let folderItem = try #require(model.pinnedItems.compactMap(\.folder).first { $0.folderID == folder })
    let log = log
    let rows: [TabListTable.Row] = [
      TabListTable.Row(
        listRow: TabListRow(id: "folder", kind: .folder(folder, isOpen: true)), height: 41, indent: 0,
        dropRow: TabListDropPlace.Row(kind: .folder(listsItems: false)), pressKind: .folder(showsClose: false),
        isRenaming: false, dragItem: .folder(folder), splitPage: nil,
        content: .folder(FolderCell.Content(folder: folderItem, actions: w.controller))),
      TabListTable.Row(
        listRow: TabListRow(id: "boundary", kind: .boundary), height: 58, indent: 0,
        dropRow: TabListDropPlace.Row(kind: .boundary), pressKind: .boundary(dividerHeight: 17), isRenaming: false,
        dragItem: nil, splitPage: nil,
        content: .boundary(
          BoundaryCell.Content(
            showsDivider: true, showsClear: false, isHighlighted: false, menuItems: nil, actions: w.controller))),
      TabListTable.Row(
        listRow: TabListRow(id: "tab", kind: .today), height: 41, indent: 0,
        dropRow: TabListDropPlace.Row(kind: .todayTab), pressKind: .todayTab(showsSpeaker: false), isRenaming: false,
        dragItem: .tab(tab.tabID), splitPage: nil,
        content: .tab(TabCell.Content(tab: tab, isActive: true, canPin: true, actions: w.controller))),
    ]
    coordinator = TabListTable.Coordinator(
      TabListTable(
        space: "home", pinsCollapsed: false, rows: rows, isLive: true, dragged: { _ in nil }, target: { _, _, _ in nil },
        onDrop: { _, _ in },
        onOpen: { [w] row in
          log.opened.append(row)
          if row == 0 { w.controller.toggleFolder(folder) }
        },
        menuItems: [.action("New Space", {})]))
    let scroll = coordinator.makeView()
    scroll.frame = NSRect(x: 0, y: 0, width: 228, height: 400)
    window = NSWindow(contentRect: scroll.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(scroll)
    table = try #require(scroll.documentView as? TabListTableView)
    scroll.layoutSubtreeIfNeeded()
    table.layoutSubtreeIfNeeded()
  }

  private func cell(_ row: Int) throws -> TabListCell {
    try #require(table.view(atColumn: 0, row: row, makeIfNecessary: true) as? TabListCell)
  }

  /// An event at a point of row `row`.
  private func event(
    _ type: NSEvent.EventType, row: Int, x: CGFloat = 100, y: CGFloat = 20, clicks: Int = 1,
    modifiers: NSEvent.ModifierFlags = [], time: TimeInterval = 0
  ) throws -> NSEvent {
    _ = try cell(row)
    let rect = table.rect(ofRow: row)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: table.convert(NSPoint(x: rect.minX + x, y: rect.minY + y), to: nil),
        modifierFlags: modifiers, timestamp: time, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
        clickCount: clicks, pressure: 1))
  }

  /// sidebar, "Opening on the release".
  @Test func aTabShrinksOnThePressAndOpensOnTheRelease() throws {
    #expect(coordinator.mouseDown(try event(.leftMouseDown, row: 2), isFirstClick: false))
    #expect(try cell(2).isPressed)
    #expect(log.opened.isEmpty)
    coordinator.mouseUp(try event(.leftMouseUp, row: 2))
    #expect(!(try cell(2).isPressed))
    #expect(log.opened == [2])
  }

  @Test func aFolderTogglesOnRelease() throws {
    let before = w.browser.commands
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 0), isFirstClick: false)
    #expect(w.browser.commands == before)
    #expect(!(try cell(0).isPressed))
    coordinator.mouseUp(try event(.leftMouseUp, row: 0))
    #expect(log.opened == [0])
    #expect(w.model.pinnedItems.compactMap(\.folder).first?.isOpen == false)
  }

  @Test func aReleaseOnAnotherRowDoesNothing() throws {
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 0), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, row: 2))
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 2), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, row: 0))
    #expect(log.opened.isEmpty)
    #expect(w.model.pinnedItems.compactMap(\.folder).first?.isOpen == true)
  }

  @Test func newTabOpensOnRelease() throws {
    let boundary = try #require(try cell(1) as? BoundaryCell)
    #expect(coordinator.isOnNewTab(try event(.leftMouseDown, row: 1, y: 40)))
    #expect(!coordinator.isOnNewTab(try event(.leftMouseDown, row: 1, y: 8)))
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 1, y: 40), isFirstClick: false)
    #expect(boundary.isPressed)
    // Only "New Tab" draws smaller, not the divider and Clear above it.
    func newTabRow(in view: NSView) -> NewTabRowView? {
      view as? NewTabRowView ?? view.subviews.lazy.compactMap(newTabRow).first
    }
    let newTab = try #require(newTabRow(in: boundary))
    #expect(newTab.isShrunk)
    #expect(CATransform3DIsIdentity(try #require(boundary.layer).sublayerTransform))
    #expect(!CATransform3DIsIdentity(try #require(newTab.layer).sublayerTransform))
    #expect(w.model.commandBar == nil)
    // Out of it and back.
    coordinator.mouseDragged(try event(.leftMouseDragged, row: 1, y: 8))
    #expect(!newTab.isShrunk)
    coordinator.mouseDragged(try event(.leftMouseDragged, row: 1, y: 40))
    #expect(newTab.isShrunk)
    coordinator.mouseUp(try event(.leftMouseUp, row: 1, y: 40))
    #expect(!boundary.isPressed && !newTab.isShrunk)
    #expect(CATransform3DIsIdentity(try #require(newTab.layer).sublayerTransform))
    #expect(w.model.commandBar?.mode == .newTab)
  }

  @Test func aPressOnTheDividerDoesntOpenATab() throws {
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 1, y: 8), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, row: 1, y: 40))
    #expect(w.model.commandBar == nil)
  }

  @Test func aFirstClickOnNewTabDoesntShrinkIt() throws {
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 1, y: 40), isFirstClick: true)
    #expect(!(try cell(1).isPressed))
    coordinator.mouseUp(try event(.leftMouseUp, row: 1, y: 40))
    #expect(w.model.commandBar?.mode == .newTab)
  }

  @Test func onlyNewTabTakesTheFirstClick() throws {
    #expect(table.acceptsFirstMouse(for: try event(.leftMouseDown, row: 1, y: 40)))
    #expect(!table.acceptsFirstMouse(for: try event(.leftMouseDown, row: 0)))
    #expect(!table.acceptsFirstMouse(for: try event(.leftMouseDown, row: 2)))
  }

  /// The first click opens the tab at once, without waiting for a second.
  @Test func aDoubleClickRenames() throws {
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 2), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, row: 2))
    #expect(log.opened == [2] && w.model.renaming == nil)
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 2, clicks: 2), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, row: 2, clicks: 2))
    #expect(w.model.renaming != nil)
  }

  /// Two quick clicks on a folder's name rename it and leave it as it was.
  /// Slower ones, or on its icon, open and close it.
  @Test(arguments: [(100.0, 0.2, true), (100, 0.3, false), (20, 0.1, false)])
  func twoClicksOnAFolder(x: CGFloat, interval: TimeInterval, renames: Bool) throws {
    for (clicks, time) in [(1, 1), (2, 1 + interval)] {
      _ = coordinator.mouseDown(try event(.leftMouseDown, row: 0, x: x, clicks: clicks, time: time), isFirstClick: false)
      coordinator.mouseUp(try event(.leftMouseUp, row: 0, x: x, clicks: clicks, time: time))
    }
    let folder = try #require(w.model.pinnedItems.compactMap(\.folder).first)
    #expect(folder.isOpen)
    #expect((w.model.renaming?.row == .folder(folder.folderID)) == renames)
  }

  @Test func aPressBelowTheRowsIsTheWindows() throws {
    let event = try #require(
      NSEvent.mouseEvent(
        with: .leftMouseDown, location: NSPoint(x: 100, y: 20), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    #expect(!coordinator.mouseDown(event, isFirstClick: false))
    // And its menu is the sidebar's.
    #expect(table.menu(for: event)?.items.map(\.title) == ["New Space"])
  }

  @Test func aRowsButtonsTakeTheirOwnClicks() throws {
    let cell = try cell(2)
    let row = try #require(cell as? TabCell)
    let middle = table.convert(NSPoint(x: 100, y: cell.frame.midY), from: cell.superview)
    let press = try event(.leftMouseDown, row: 2)
    #expect(table.hitView(at: table.convert(middle, to: table.superview), press: press) === table)
    row.button.isHidden = false
    cell.layoutSubtreeIfNeeded()
    let button = row.button.convert(NSPoint(x: 13, y: 13), to: table.superview)
    #expect(table.hitView(at: button, press: press) === row.button)
  }

  /// Without a press, as VoiceOver and XCUITest ask what's under a point, the
  /// row's own views answer, not the table.
  @Test func withoutAPressTheRowAnswers() throws {
    let cell = try cell(2)
    let middle = table.convert(NSPoint(x: 100, y: cell.frame.midY), from: cell.superview)
    let hit = try #require(table.hitView(at: table.convert(middle, to: table.superview), press: nil))
    #expect(hit.isDescendant(of: cell))
  }

  @Test func aMiddleClickClosesTheTabItWasPressedOn() throws {
    let tab = try #require(w.model.tabs.first { $0.title == "News" }).tabID
    coordinator.middleMouseDown(try event(.otherMouseDown, row: 0))
    coordinator.middleMouseUp()
    #expect(w.host.tab(tab) != nil)
    coordinator.middleMouseDown(try event(.otherMouseDown, row: 2))
    #expect(w.host.tab(tab) != nil)
    coordinator.middleMouseUp()
    #expect(w.host.tab(tab) == nil)
  }
}

/// A folder's slide in the table: in a window, since the rows that slide are
/// the table's views.
@MainActor
struct TabListSlideTests {
  private let w = PinWindow(suite: "TabListSlideTests")
  private let window: NSWindow
  private let coordinator: TabListTable.Coordinator
  private let table: TabListTableView

  /// The folder "Docs", closed, over "New Tab".
  init() throws {
    coordinator = TabListTable.Coordinator(Self.list(open: false, actions: w.controller))
    let scroll = coordinator.makeView()
    scroll.frame = NSRect(x: 0, y: 0, width: 228, height: 400)
    window = NSWindow(contentRect: scroll.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(scroll)
    table = try #require(scroll.documentView as? TabListTableView)
    scroll.layoutSubtreeIfNeeded()
    table.layoutSubtreeIfNeeded()
    coordinator.reducesMotion = { false }
  }

  /// "Docs" with "Spec" and "Plan" under it while it's open, and "New Tab".
  private static func list(open: Bool, actions: any WindowActions) -> TabListTable {
    let folder = FakeFolder(id: "docs", name: "Docs", isOpen: open, pins: [])
    var rows = [
      TabListTable.Row(
        listRow: TabListRow(id: "folder", kind: .folder("docs", isOpen: open)), height: 41, indent: 0,
        dropRow: TabListDropPlace.Row(kind: .folder(listsItems: open)), pressKind: .folder(showsClose: false),
        isRenaming: false, dragItem: nil, splitPage: nil,
        content: .folder(FolderCell.Content(folder: folder, actions: actions)))
    ]
    if open {
      for (index, title) in ["Spec", "Plan"].enumerated() {
        rows.append(
          TabListTable.Row(
            listRow: TabListRow(id: title, kind: .pinned, under: ["docs"]), height: 41, indent: 16,
            dropRow: TabListDropPlace.Row(kind: .pinnedTab), pressKind: .todayTab(showsSpeaker: false),
            isRenaming: false, dragItem: nil, splitPage: nil,
            content: .tab(
              TabCell.Content(
                tab: FakeTab(id: TabID(index + 1), title: title), isActive: false, canPin: true,
                actions: actions))))
      }
    }
    rows.append(
      TabListTable.Row(
        listRow: TabListRow(id: "boundary", kind: .boundary), height: 58, indent: 0,
        dropRow: TabListDropPlace.Row(kind: .boundary), pressKind: .boundary(dividerHeight: 17), isRenaming: false,
        dragItem: nil, splitPage: nil,
        content: .boundary(
          BoundaryCell.Content(
            showsDivider: true, showsClear: false, isHighlighted: false, menuItems: nil, actions: actions))))
    return TabListTable(
      space: "home", pinsCollapsed: false, rows: rows, isLive: true, dragged: { _ in nil }, target: { _, _, _ in nil },
      onDrop: { _, _ in }, onOpen: { _ in }, menuItems: nil)
  }

  private func show(open: Bool) {
    coordinator.update(Self.list(open: open, actions: w.controller))
  }

  private func layer(ofRow row: Int) -> CALayer? {
    table.rowView(atRow: row, makeIfNecessary: false)?.layer
  }

  private func slides(_ row: Int) -> Bool {
    layer(ofRow: row)?.animation(forKey: TabListTable.Coordinator.slideKey) != nil
  }

  /// Runs the run loop until the slide's timer has ended it, for at most two
  /// seconds.
  private func waitForTheSlideToEnd() -> Bool {
    let deadline = Date.now + 2
    while coordinator.isSliding, Date.now < deadline { RunLoop.main.run(until: .now + 0.01) }
    return !coordinator.isSliding
  }

  /// The rows are in the table at once; the new ones are masked and move
  /// with "New Tab", and the folder's row stays. The timer leaves no mask.
  @Test func openingSlidesTheNewRowsMasked() {
    show(open: true)
    #expect(table.numberOfRows == 4)
    #expect(coordinator.isSliding)
    #expect(!slides(0))
    #expect(layer(ofRow: 0)?.mask == nil)
    for row in 1...2 {
      #expect(slides(row))
      #expect(layer(ofRow: row)?.mask != nil)
    }
    #expect(slides(3))
    #expect(layer(ofRow: 3)?.mask == nil)
    #expect(waitForTheSlideToEnd())
    for row in 1...3 {
      #expect(!slides(row))
      #expect(layer(ofRow: row)?.mask == nil)
    }
  }

  /// The rows leave the table at once, and their pictures slide in one
  /// clipped view, a row's height each, until the timer takes it away.
  @Test func closingSlidesPicturesOfTheRowsThatWent() throws {
    show(open: true)
    #expect(waitForTheSlideToEnd())
    show(open: false)
    #expect(table.numberOfRows == 2)
    let overlay = try #require(coordinator.slideOverlays.first)
    #expect(coordinator.slideOverlays.count == 1)
    #expect(overlay.superview === table)
    #expect(overlay.frame == NSRect(x: 0, y: 41, width: table.bounds.width, height: 82))
    #expect(overlay.subviews.first?.subviews.map(\.frame.minY) == [0, 41])
    #expect(slides(1))
    #expect(waitForTheSlideToEnd())
    #expect(coordinator.slideOverlays.isEmpty)
    #expect(overlay.superview == nil)
    #expect(!slides(1))
  }

  /// Regression guard: a second click before the first slide ends leaves
  /// nothing of it, and Reduce Motion slides nothing.
  @Test func anotherChangeEndsTheSlideAndReduceMotionHasNone() {
    show(open: true)
    // Regression: an update with the same rows, as a title or a hover makes,
    // ended the slide.
    show(open: true)
    #expect(coordinator.isSliding)
    #expect(slides(1))
    show(open: false)
    #expect(coordinator.slideOverlays.count == 1)
    show(open: true)
    #expect(coordinator.slideOverlays.isEmpty)
    #expect(!table.subviews.contains { $0 is TabListSlideOverlay })
    #expect(waitForTheSlideToEnd())
    coordinator.reducesMotion = { true }
    show(open: false)
    #expect(!coordinator.isSliding)
    #expect(coordinator.slideOverlays.isEmpty)
    #expect(!slides(1))
    show(open: true)
    #expect(table.numberOfRows == 4)
    #expect(layer(ofRow: 1)?.mask == nil)
    #expect(!slides(1))
  }
}

/// The table's motion as tabs come, go and are dragged: in a window, since
/// what moves is the table's views.
@MainActor
struct TabListMotionTests {
  private let w = PinWindow(suite: "TabListMotionTests")
  private let window: NSWindow
  private let coordinator: TabListTable.Coordinator
  private let table: TabListTableView

  /// Tabs 1 to 5, the first active, in a list that has room for four.
  init() throws {
    coordinator = TabListTable.Coordinator(Self.list([1, 2, 3, 4, 5], active: 1))
    let scroll = coordinator.makeView()
    scroll.frame = NSRect(x: 0, y: 0, width: 228, height: 164)
    window = NSWindow(contentRect: scroll.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(scroll)
    // Before the window is anyone's to close.
    guard let table = scroll.documentView as? TabListTableView else {
      window.close()
      throw CancellationError()
    }
    self.table = table
    scroll.layoutSubtreeIfNeeded()
    table.layoutSubtreeIfNeeded()
    coordinator.reducesMotion = { false }
  }

  /// Runs the run loop until `condition`, for at most two seconds.
  private func run(until condition: () -> Bool) -> Bool {
    let deadline = Date.now + 2
    while !condition(), Date.now < deadline { RunLoop.main.run(until: .now + 0.005) }
    return condition()
  }

  private static func list(
    _ tabs: [TabID], active: TabID, selected: Set<TabID> = [], onOpen: @escaping (Int) -> Void = { _ in },
    onDrop: @escaping (SidebarDropTarget) -> Void = { _ in }
  ) -> TabListTable {
    let rows = tabs.map { tabID in
      TabListTable.Row(
        listRow: TabListRow(id: "tab-\(tabID)", kind: .today), height: 41, indent: 0,
        dropRow: TabListDropPlace.Row(kind: .todayTab), pressKind: .todayTab(showsSpeaker: false), isRenaming: false,
        dragItem: .tab(tabID), splitPage: SplitChipPage(title: "\(tabID)", icon: nil, tab: nil, pin: nil),
        content: .tab(TabCell.Content(tab: FakeTab(id: tabID, title: "\(tabID)"), isActive: tabID == active)),
        isSelected: selected.contains(tabID))
    }
    return TabListTable(
      space: "home", pinsCollapsed: false, rows: rows, isLive: true,
      dragged: { item in
        switch item {
        case .tab(let tabID): (.todayTab(inSplit: false), tabs.firstIndex(of: tabID))
        case .rows: (.several(folderHeight: 0, rows: []), nil)
        default: nil
        }
      },
      target: { place, _, row in
        switch place {
        case .split: .split(onto: .tab(tabs[0]), side: .leading)
        case .gap(let gap): .today(row.map { $0 < gap } == true ? gap - 1 : gap)
        case .ownRow: row.map { .today($0) }
        case .intoFolder, .nowhere: nil
        }
      },
      onDrop: { _, target in onDrop(target) }, onOpen: onOpen, menuItems: nil,
      subjects: TabListReveal.Subjects(
        active: TabListReveal.Subjects.Tab(id: active, row: tabs.contains(active) ? "tab-\(active)" : nil)))
  }

  private func cell(_ row: Int) throws -> TabListCell {
    try #require(table.view(atColumn: 0, row: row, makeIfNecessary: false) as? TabListCell)
  }

  private func moves(_ row: Int) -> Bool {
    table.rowView(atRow: row, makeIfNecessary: false)?.layer?.animationKeys()?.isEmpty == false
  }

  /// sidebar, "Tab rows coming and going": the row that goes leaves the table
  /// at once, and its picture fades over the rows that move up, until the
  /// timer takes it away.
  @Test func aRowThatGoesFadesOverThoseMovingUp() throws {
    defer { window.close() }
    coordinator.update(Self.list([1, 3, 4, 5], active: 1))
    #expect(table.numberOfRows == 4)
    let picture = try #require(coordinator.fadingPictures.first)
    #expect(coordinator.fadingPictures.count == 1)
    #expect(picture.superview === table && picture.frame == NSRect(x: 0, y: 41, width: table.bounds.width, height: 41))
    #expect(!moves(0) && moves(1) && moves(2))
    #expect(run { coordinator.fadingPictures.isEmpty } && picture.superview == nil)
    // Reduce Motion fades nothing.
    coordinator.reducesMotion = { true }
    coordinator.update(Self.list([1, 4, 5], active: 1))
    #expect(coordinator.fadingPictures.isEmpty)
  }

  /// sidebar, "Scrolling to the active tab", but not under a press, whose row
  /// stays under the pointer until the release, nor under a drag.
  @Test func theListScrollsToTheActiveTab() throws {
    defer { window.close() }
    let clip = try #require(table.enclosingScrollView?.contentView)
    #expect(clip.bounds.minY == 0)
    coordinator.update(Self.list([1, 2, 3, 4, 5], active: 5))
    #expect(clip.bounds.minY == 41)
    let event = { (type: NSEvent.EventType) in
      try #require(
        NSEvent.mouseEvent(
          with: type, location: self.table.convert(NSPoint(x: 100, y: 60), to: nil), modifierFlags: [], timestamp: 0,
          windowNumber: self.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    _ = coordinator.mouseDown(try event(.leftMouseDown), isFirstClick: false)
    coordinator.update(Self.list([1, 2, 3, 4, 5], active: 1))
    #expect(clip.bounds.minY == 41)
    coordinator.mouseUp(try event(.leftMouseUp))
    #expect(clip.bounds.minY == 0)
    _ = coordinator.updateDrag(FakeDrag(.tab(1), over: table))
    coordinator.update(Self.list([1, 2, 3, 4, 5], active: 5))
    coordinator.dragEnded()
    #expect(clip.bounds.minY == 0)
  }

  /// sidebar, "Opening on the release": the release opens the row that was
  /// pressed, wherever it's listed by then, and never one that moved under
  /// the pointer in its place.
  @Test func aRowThatMovesUnderAPressOpensNoOther() throws {
    defer { window.close() }
    var opened: [Int] = []
    let show = { (tabs: [TabID]) in
      self.coordinator.update(Self.list(tabs, active: tabs[0], onOpen: { opened.append($0) }))
    }
    show([1, 2, 3])
    // The second row, tab 2, closes, and tab 3 takes its place.
    _ = coordinator.mouseDown(try mouseEvent(.leftMouseDown), isFirstClick: false)
    show([1, 3])
    coordinator.mouseUp(try mouseEvent(.leftMouseUp))
    #expect(opened.isEmpty)
    // Tab 3 moves under a tab that opened, and the pointer follows it.
    _ = coordinator.mouseDown(try mouseEvent(.leftMouseDown), isFirstClick: false)
    show([1, 4, 3])
    coordinator.mouseUp(try mouseEvent(.leftMouseUp, y: 101))
    #expect(opened == [2])
  }

  /// sidebar, "A row let go in its own place": it opens, but only a row of
  /// this list dragged alone.
  @Test func aRowLetGoInItsOwnPlaceOpens() throws {
    defer { window.close() }
    var opened: [Int] = []
    var dropped: [SidebarDropTarget] = []
    coordinator.update(
      Self.list([1, 2, 3], active: 1, onOpen: { opened.append($0) }, onDrop: { dropped.append($0) }))
    let drag = FakeDrag(.tab(2), over: table)
    let drop = { (y: CGFloat) in
      drag.point = NSPoint(x: 60, y: y)
      #expect(self.coordinator.tableView(self.table, acceptDrop: drag, row: 0, dropOperation: .above))
    }
    coordinator.draggedClick = "tab-2"
    // Either half of its own row, and the near halves of those beside it.
    for y in [45, 75, 35, 90] as [CGFloat] { drop(y) }
    #expect(opened == [1, 1, 1, 1] && dropped.isEmpty)
    drop(5)
    #expect(opened.count == 4 && dropped == [.today(0)])
    // Another window's, or several rows.
    coordinator.draggedClick = nil
    drop(45)
    #expect(opened.count == 4 && dropped == [.today(0), .today(1)])
  }

  /// sidebar, "Dragging a row": the rows a drag carries are faint while it's
  /// over the list, and a split shows only once the drag has rested.
  @Test func aDragDimsItsRowsAndRestsToSplit() throws {
    defer { window.close() }
    var time: TimeInterval = 0
    coordinator.now = { time }
    let drag = FakeDrag(.tab(2), over: table)
    drag.point = NSPoint(x: 60, y: 20)
    _ = coordinator.updateDrag(drag)
    #expect(try cell(1).isDimmed && !cell(0).isDimmed && !cell(0).showsSplitPreview)
    time = 0.25
    _ = coordinator.updateDrag(drag)
    #expect(try cell(0).showsSplitPreview)
    coordinator.dragEnded()
    #expect(try !cell(1).isDimmed && !cell(0).showsSplitPreview)
    // Each selected row of several.
    coordinator.update(Self.list([1, 2, 3, 4, 5], active: 1, selected: [1, 3]))
    _ = coordinator.updateDrag(FakeDrag(.rows([.tab(1), .tab(3)]), over: table))
    #expect(try (0..<4).map { try cell($0).isDimmed } == [true, false, true, false])
    coordinator.dragEnded()
  }

  private func mouseEvent(_ type: NSEvent.EventType, y: CGFloat = 60) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: table.convert(NSPoint(x: 100, y: table.visibleRect.minY + y), to: nil),
        modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
        clickCount: 1, pressure: 1))
  }

  /// Regressions, in a window that shows, where the layers move: a press
  /// during a scroll to a row left the list moving under the pointer, and a
  /// row closed while it was still moving up faded where it would have ended.
  /// Each motion that something interrupts is so long that it's under way even
  /// on a Mac that stalls for seconds.
  @Test func aPressStopsTheScrollAndAMovingRowFadesWhereItIs() throws {
    defer { window.close() }
    let (duration, deadline) = (TabListChange.fadeDuration, WindowMotion.deadline)
    defer { (TabListChange.fadeDuration, WindowMotion.deadline) = (duration, deadline) }
    window.showOffScreen()
    let clip = try #require(table.enclosingScrollView?.contentView)
    coordinator.update(Self.list(Array(1...30), active: 1))
    (TabListChange.fadeDuration, WindowMotion.deadline) = (20, 60)
    coordinator.update(Self.list(Array(1...30), active: 30))
    try #require(run { clip.bounds.minY > 0 }, "The scroll didn't start")
    _ = coordinator.mouseDown(try mouseEvent(.leftMouseDown), isFirstClick: false)
    let stopped = clip.bounds.minY
    #expect(stopped < 30 * 41 - 164)
    // Long enough for a scroll still under way to move on.
    RunLoop.main.run(until: .now + 0.3)
    #expect(clip.bounds.minY == stopped)
    coordinator.mouseUp(try mouseEvent(.leftMouseUp))

    TabListChange.fadeDuration = duration
    coordinator.update(Self.list([1, 2, 3, 4], active: 1))
    #expect(run { coordinator.fadingPictures.isEmpty })
    TabListChange.fadeDuration = 20
    coordinator.update(Self.list([1, 3, 4], active: 1))
    let row = try #require(table.rowView(atRow: 1, makeIfNecessary: false)?.layer)
    // Under way: it starts 41 pt down.
    try #require(
      run { row.presentation().map { (1..<40).contains($0.position.y - row.position.y) } == true }, "Row 3 didn't move up")
    coordinator.update(Self.list([1, 4], active: 1))
    let picture = try #require(coordinator.fadingPictures.last)
    #expect(picture.frame.minY > 41 && picture.frame.minY < 82)
  }
}
