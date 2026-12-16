// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The rows of the tab list as cells (migrate-sidebar-to-appkit D17).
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
    .tab(TabCell.Content(tab: tab, isActive: isActive, isWindowKey: true, canPin: canPin, rename: rename))
  }

  @Test func aTodayTab() throws {
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "News"), isActive: true))
    #expect(cell.box.accessibilityIdentifier() == "clair.tabRow")
    #expect(cell.box.accessibilityLabel() == "News")
    #expect(cell.box.isAccessibilitySelected())
    #expect(cell.box.frame == NSRect(x: 8, y: 0, width: 212, height: 41))
    let title = try #require(element("clair.tabTitle", in: cell) as? NSTextField)
    #expect(title.stringValue == "News")
    // 9 pt to the favicon, 18 pt wide, 8 pt to the title, which ends 17 pt
    // before the pill's end.
    #expect(frame(of: title, in: cell).minX == 35)
    #expect(frame(of: title, in: cell).maxX == 195)
    #expect(element("clair.tabSpeaker", in: cell) == nil)
    #expect(element("clair.tabClose", in: cell) == nil)
    #expect(element("clair.peekBadge", in: cell) == nil)
  }

  @Test func itsNameReplacesItsTitle() {
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "News", name: "Daily")))
    #expect(cell.box.accessibilityLabel() == "Daily")
    #expect(cell.box.tooltip == "Daily")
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

  @Test func aMutedTabsSpeaker() throws {
    let cell = cell(TabCell.self, tab(FakeTab(id: 1, title: "Song", isMuted: true)))
    #expect(try #require(element("clair.tabSpeaker", in: cell) as? SpeakerButtonView).help == "Unmute this tab")
  }

  @Test func aPeekShowsItsBadge() throws {
    let content = TabCell.Content(
      tab: FakeTab(id: 1, title: "News", peekID: 2), isActive: false, isWindowKey: true,
      peek: FakeTab(id: 2, title: "Story", peekParentID: 1))
    let cell = cell(TabCell.self, .tab(content))
    let badge = try #require(element("clair.peekBadge", in: cell))
    #expect(badge.accessibilityLabel() == "Peek: Story")
    // 24 pt, 6 pt from the pill's end.
    #expect(frame(of: badge, in: cell) == NSRect(x: 182, y: 8, width: 24, height: 24))
  }

  @Test func aRenameTurnsTheTitleIntoAField() throws {
    let rename = RowRename(row: .tab(1), selectsAll: true, caret: nil)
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
      tab(FakeTab(id: 1, title: "News"), rename: RowRename(row: .tab(1), selectsAll: true, caret: nil)), id: "row",
      indent: 0)
    #expect(element("clair.renameField", in: cell) !== field)
    cell.show(tab(FakeTab(id: 1, title: "News")), id: "row", indent: 0)
    #expect(element("clair.renameField", in: cell) == nil)
    #expect(element("clair.tabTitle", in: cell) != nil)
  }

  @Test func aDoubleClickRenamesWhereItClicked() {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News")
    func cell(canPin: Bool) -> TabCell {
      self.cell(
        TabCell.self,
        .tab(TabCell.Content(tab: news, isActive: true, isWindowKey: true, canPin: canPin, actions: w.controller)))
    }
    cell(canPin: false).doubleClick(at: NSPoint(x: 100, y: 20))
    #expect(w.model.renaming == nil)
    cell(canPin: true).doubleClick(at: NSPoint(x: 43, y: 20))
    #expect(w.model.renaming?.row == .tab(news.tabID))
    #expect(w.model.renaming?.selectsAll == false)
    #expect(w.model.renaming?.caret == 0)
    cell(canPin: true).doubleClick(at: NSPoint(x: 150, y: 20))
    #expect(w.model.renaming?.caret == 4)
  }

  @Test func theCaretCountsFromTheTitleInEveryRow() throws {
    let w = PinWindow()
    let song = FakeTab(id: 1, title: "Song", isAudible: true)
    let audible = cell(
      TabCell.self, .tab(TabCell.Content(tab: song, isActive: true, isWindowKey: true, canPin: true, actions: w.controller)))
    audible.doubleClick(at: NSPoint(x: 8 + 63, y: 20))
    #expect(w.model.renaming?.caret == 0)
    let pin = FakePin(id: "mail", url: "https://mail.example/", title: "Mail")
    let pinned = cell(
      PinCell.self,
      .pin(PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: false, isWindowKey: true, actions: w.controller)))
    pinned.doubleClick(at: NSPoint(x: 8 + 35, y: 20))
    #expect(w.model.renaming?.row == .pin("mail"))
    #expect(w.model.renaming?.caret == 0)
  }

  @Test func menusAndMiddleClicksAreInTheRowsBox() {
    let w = PinWindow()
    let news = w.browser.addTab(title: "News")
    let cell = cell(
      TabCell.self,
      .tab(TabCell.Content(tab: news, isActive: true, isWindowKey: true, canPin: true, actions: w.controller)))
    #expect(cell.menuEntries(at: NSPoint(x: 4, y: 20)) == nil)
    #expect(cell.menuEntries(at: NSPoint(x: 60, y: 20))?.contains { $0.title == "Copy Link" } == true)
    #expect(cell.middleClickAction(at: NSPoint(x: 4, y: 20)) == nil)
    #expect(w.host.tab(news.tabID) != nil)
    let action = cell.middleClickAction(at: NSPoint(x: 60, y: 20))
    // The tab that was pressed, though the row shows another by now.
    cell.show(
      .tab(TabCell.Content(tab: FakeTab(id: 99), isActive: false, isWindowKey: true, actions: w.controller)), id: "row",
      indent: 0)
    action?()
    #expect(w.host.tab(news.tabID) == nil)
  }

  @Test func aPinnedTab() throws {
    func cell(_ pin: FakePin, isActive: Bool) -> PinCell {
      self.cell(
        PinCell.self, .pin(PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: isActive, isWindowKey: true)))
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

  @Test func aPinAwayFromItsPageGoesBackToIt() throws {
    let away = FakeTab(id: 1, title: "Away")
    let pin = FakePin(id: "mail", url: "https://mail.example/", title: "Mail", tab: away, isAtPinnedURL: false)
    let cell = cell(
      PinCell.self, .pin(PinCell.Content(pin: pin, tab: away, peek: nil, isActive: true, isWindowKey: true)))
    #expect(cell.box.accessibilityLabel() == "Away")
    let back = try #require(element("clair.backToPinnedURL", in: cell))
    // 38 pt, from 10 pt before the icon to the title.
    #expect(frame(of: back, in: cell) == NSRect(x: -1, y: 1, width: 38, height: 38))
    #expect(frame(of: try #require(element("clair.tabTitle", in: cell)), in: cell).minX == 37)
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
    let rename = RowRename(row: .folder("docs"), selectsAll: true, caret: nil)
    cell.show(
      .folder(FolderCell.Content(folder: folder, rename: rename, actions: w.controller)), id: "row", indent: 0)
    #expect(!cell.box.accessibilityPerformPress())
    cell.show(.folder(FolderCell.Content(folder: FakeFolder(id: "docs", name: "Docs", pins: [open]))), id: "row", indent: 0)
    #expect(element("clair.folderIcon", in: cell)?.accessibilityLabel() == "Open")
  }

  /// nest-tab-folders D10: "•••" and − only while a closed folder lists a
  /// tab.
  @Test func aFolderClosesWhatItLists() {
    let listed = FakePin(id: "spec", url: "https://spec.example/", title: "Spec", tab: FakeTab(id: 1))
    let unlisted = FakePin(id: "plan", url: "https://plan.example/", title: "Plan", tab: FakeTab(id: 2), isListed: false)
    func states(isOpen: Bool, _ pin: FakePin) -> (icon: String?, closes: Bool) {
      let folder = FakeFolder(id: "docs", name: "Docs", isOpen: isOpen, pins: [pin])
      let cell = cell(FolderCell.self, .folder(FolderCell.Content(folder: folder)))
      cell.setButtonHidden(!PinsLogic.showsCloseFolder(folder, isHovered: true))
      return (element("clair.folderIcon", in: cell)?.accessibilityLabel(), element("clair.folderClose", in: cell) != nil)
    }
    #expect(states(isOpen: true, listed) == ("Open", false))
    #expect(states(isOpen: false, listed) == ("Closed, with open tabs", true))
    #expect(states(isOpen: false, unlisted) == ("Closed", false))
  }

  /// A pinned tab that plays sound shows the speaker a Today tab does.
  @Test func aPinnedTabsSpeaker() throws {
    func content(_ tab: FakeTab, navigated: Bool = false) -> TabListContent {
      .pin(
        PinCell.Content(
          pin: FakePin(id: "song", url: "https://song.example/", title: "Song", tab: tab, isAtPinnedURL: !navigated),
          tab: tab, peek: nil, isActive: false, isWindowKey: true))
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

  /// nest-tab-folders D5: at the narrowest sidebar, seven folders deep.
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
      .pin(PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: true, isWindowKey: true)), id: "row",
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
          pin: pin, tab: parent, peek: FakeTab(id: 2, title: "Story", peekParentID: 1), isActive: true,
          isWindowKey: true)), id: "row", indent: 7 * Metrics.Folder.indent)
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
    var closed: [Int] = []
    let content = SplitCell.Content(
      pages: ["A", "B"].map { SplitChipPage(title: $0, icon: nil, tab: nil, pin: nil) }, isActive: true,
      isWindowKey: true, button: nil, onActivate: {}, onButton: {}, onChipClose: { closed.append($0) },
      menuItems: { [.action("Chip \($0)", {})] })
    let cell = cell(SplitCell.self, .split(content))
    #expect(cell.box.accessibilityLabel() == "A, B")
    let chips = try (0...1).map { try #require(element("clair.splitChip.\($0)", in: cell)) }
    // Half the room each, on whole pixels: a point apart at 1x.
    let chipFrames = chips.map { frame(of: $0, in: cell) }
    #expect(chipFrames[0].minX == 4 && nearly(chipFrames[1].minX, 107.5, in: cell))
    #expect(chipFrames.allSatisfy { nearly($0.width, 100.5, in: cell) })
    #expect(nearly(chipFrames[1].minX - chipFrames[0].maxX, Metrics.Split.chipGap, in: cell))
    #expect(chips.map { $0.accessibilityLabel() } == ["A", "B"])
    // Each chip has its own menu and middle click; the row around them has
    // the sidebar's.
    #expect(cell.menuEntries(at: NSPoint(x: 60, y: 20))?.first?.title == "Chip 0")
    #expect(cell.menuEntries(at: NSPoint(x: 160, y: 20))?.first?.title == "Chip 1")
    #expect(cell.menuEntries(at: NSPoint(x: 60, y: 3)) == nil)
    cell.middleClickAction(at: NSPoint(x: 160, y: 20))?()
    #expect(closed == [1])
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

  @Test func theCaretGoesWhereTheClickWas() {
    #expect(RenameField.caret(in: "News", at: -5) == 0)
    #expect(RenameField.caret(in: "News", at: 500) == 4)
    #expect(RenameField.caret(in: "", at: 10) == 0)
    // As `NSRange` counts.
    #expect(RenameField.caret(in: "😀News", at: 500) == 6)
  }
}

/// The table's mouse: the press, the click and what's dragged
/// (migrate-sidebar-to-appkit D8, D12, D17).
@MainActor
struct TabListTableMouseTests {
  private final class Log {
    var pressed: [Int] = []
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
        content: .tab(TabCell.Content(tab: tab, isActive: true, isWindowKey: true, canPin: true, actions: w.controller))),
    ]
    coordinator = TabListTable.Coordinator(
      TabListTable(
        space: "home", pinsCollapsed: false, rows: rows, isLive: true, dragged: { _ in nil }, target: { _, _, _ in nil },
        onDrop: { _, _ in }, onPress: { row, _ in log.pressed.append(row) },
        menuItems: [.action("New Space", {})], onOverflow: nil))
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
    modifiers: NSEvent.ModifierFlags = []
  ) throws -> NSEvent {
    _ = try cell(row)
    let rect = table.rect(ofRow: row)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: table.convert(NSPoint(x: rect.minX + x, y: rect.minY + y), to: nil),
        modifierFlags: modifiers, timestamp: 0, windowNumber: window.windowNumber, context: nil, eventNumber: 0,
        clickCount: clicks, pressure: 1))
  }

  @Test func aTabIsSelectedAndShrinksOnThePress() throws {
    #expect(coordinator.mouseDown(try event(.leftMouseDown, row: 2), isFirstClick: false))
    #expect(log.pressed == [2])
    #expect(try cell(2).isPressed)
    coordinator.mouseUp(try event(.leftMouseUp, row: 2))
    #expect(!(try cell(2).isPressed))
    #expect(log.pressed == [2])
  }

  @Test func aFolderTogglesOnRelease() throws {
    let before = w.browser.commands
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 0), isFirstClick: false)
    #expect(w.browser.commands == before)
    #expect(!(try cell(0).isPressed))
    coordinator.mouseUp(try event(.leftMouseUp, row: 0))
    #expect(log.pressed.isEmpty)
    #expect(w.model.pinnedItems.compactMap(\.folder).first?.isOpen == false)
  }

  @Test func aReleaseOnAnotherRowDoesNothing() throws {
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 0), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, row: 2))
    #expect(w.model.pinnedItems.compactMap(\.folder).first?.isOpen == true)
  }

  @Test func newTabOpensOnRelease() throws {
    let boundary = try #require(try cell(1) as? BoundaryCell)
    #expect(coordinator.isOnNewTab(try event(.leftMouseDown, row: 1, y: 40)))
    #expect(!coordinator.isOnNewTab(try event(.leftMouseDown, row: 1, y: 8)))
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 1, y: 40), isFirstClick: false)
    #expect(boundary.isPressed && boundary.isNewTabPressed)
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
    #expect(!boundary.isNewTabPressed)
    coordinator.mouseDragged(try event(.leftMouseDragged, row: 1, y: 40))
    #expect(boundary.isNewTabPressed)
    coordinator.mouseUp(try event(.leftMouseUp, row: 1, y: 40))
    #expect(!boundary.isPressed && !boundary.isNewTabPressed && !newTab.isShrunk)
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

  @Test func aDoubleClickRenames() throws {
    _ = coordinator.mouseDown(try event(.leftMouseDown, row: 2, clicks: 2), isFirstClick: false)
    coordinator.mouseUp(try event(.leftMouseUp, row: 2, clicks: 2))
    #expect(w.model.renaming != nil)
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

  @Test func aRowHasItsOwnMenu() throws {
    #expect(table.menu(for: try event(.rightMouseDown, row: 2))?.items.contains { $0.title == "Copy Link" } == true)
    #expect(table.menu(for: try event(.rightMouseDown, row: 2, x: 4))?.items.map(\.title) == ["New Space"])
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

  /// Esc during a drag ends it without a drop.
  @Test func aCancelledDragEnds() {
    table.draggingEnded(FakeDraggingInfo())
    table.draggingExited(FakeDraggingInfo())
  }
}

/// A drag over the table, for its end.
private final class FakeDraggingInfo: NSObject, NSDraggingInfo {
  var draggingDestinationWindow: NSWindow?
  var draggingSourceOperationMask = NSDragOperation.move
  var draggingLocation = NSPoint.zero
  var draggedImageLocation = NSPoint.zero
  var draggedImage: NSImage?
  var draggingPasteboard = NSPasteboard(name: .init("TabListTableMouseTests"))
  var draggingSource: Any?
  var draggingSequenceNumber = 0
  var draggingFormation = NSDraggingFormation.none
  var animatesToDestination = false
  var numberOfValidItemsForDrop = 1
  var springLoadingHighlight = NSSpringLoadingHighlight.none
  func slideDraggedImage(to screenPoint: NSPoint) {}
  func resetSpringLoading() {}
  func enumerateDraggingItems(
    options enumOpts: NSDraggingItemEnumerationOptions, for view: NSView?, classes classArray: [AnyClass],
    searchOptions: [NSPasteboard.ReadingOptionKey: Any],
    using block: @escaping (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void
  ) {}
}
