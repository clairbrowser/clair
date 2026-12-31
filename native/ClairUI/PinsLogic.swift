// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The rules behind pinned tabs, favorites and tab names, kept apart from the
/// views so they can be tested.
enum PinsLogic {
  // MARK: A pin's row

  /// The bound tab, or nil while the pin's page isn't open.
  static func tab(of pin: any ClairPin) -> (any ClairTab)? {
    pin.tabs.first { $0.tabID == pin.tabID }
  }

  /// The bound tab's Peek, whose favicon the row or tile shows as a badge.
  static func peek(of pin: any ClairPin) -> (any ClairTab)? {
    guard let tab = tab(of: pin), tab.peekID != ClairTabIDNone else { return nil }
    return pin.tabs.first { $0.tabID == tab.peekID && $0.peekParentID == tab.tabID }
  }

  /// Whether the pin's page is open at another URL than its pinned URL: its
  /// row shows "/" and its icon turns into Back to Pinned URL.
  static func isNavigatedAway(_ pin: any ClairPin) -> Bool {
    pin.tabID != ClairTabIDNone && !pin.isAtPinnedURL
  }

  /// What the row reads: the custom name; or else, while navigated away,
  /// the current page's title; or else the pinned page's title. `tab` is the
  /// bound tab's latest snapshot.
  static func title(of pin: any ClairPin, tab: (any ClairTab)?) -> String {
    if let name = pin.name, !name.isEmpty {
      return name
    }
    if isNavigatedAway(pin), let tab, !tab.title.isEmpty {
      return tab.title
    }
    return pin.title
  }

  /// The icon of a tab, wherever Clair shows the tab and not its page: the
  /// custom one, or the page's (tab-icons spec).
  static func icon(of tab: any ClairTab) -> TabIcon? {
    TabIcon(emoji: tab.customIcon, favicon: tab.favicon)
  }

  /// The icon the pin shows: the custom one; or else the open page's while
  /// it's at the pinned URL; or else the one kept from the pinned page.
  static func icon(of pin: any ClairPin, tab: (any ClairTab)?) -> TabIcon? {
    let page = isNavigatedAway(pin) ? nil : tab?.favicon
    return TabIcon(emoji: pin.customIcon, favicon: page ?? pin.icon)
  }

  /// The icon at rest on the pin's row: the custom one, or the page's it
  /// shows, which away from the pinned URL is the current page's, as its
  /// title is.
  static func rowIcon(of pin: any ClairPin, tab: (any ClairTab)?) -> TabIcon? {
    if isNavigatedAway(pin), let tab { return TabIcon(emoji: pin.customIcon, favicon: tab.favicon) }
    return icon(of: pin, tab: tab)
  }

  /// The button a pinned row shows on hover (pinned-tabs spec, "Closing a
  /// pinned tab keeps it pinned", "Removing a pin").
  enum RowButton: Equatable {
    /// "Close and Keep Pinned", on the selected pinned tab.
    case closeKeepingPin
    /// "Remove Pin", on any other.
    case removePin

    var help: String {
      switch self {
      case .closeKeepingPin:
        String(
          localized: "Close and Keep Pinned", bundle: #bundle,
          comment: "Tooltip of the minus button on the selected pinned tab's row. Closes its page and keeps the pin.")
      case .removePin:
        String(
          localized: "Remove Pin", bundle: #bundle,
          comment: "Tooltip of the x button on a pinned tab's row. Removes the pin.")
      }
    }

    var shortcut: [String] {
      self == .closeKeepingPin ? ["⌘", "W"] : []
    }

    var systemImage: String {
      self == .closeKeepingPin ? "minus" : "xmark"
    }
  }

  static func rowButton(isSelected: Bool) -> RowButton {
    isSelected ? .closeKeepingPin : .removePin
  }

  /// Whether the Space header offers its collapse chevron: while the Space
  /// has pinned items, pinned tabs or folders, or while its section is
  /// collapsed, so a section whose last pin went while it was collapsed can
  /// be expanded again.
  static func offersCollapse(pinCount: Int, collapsed: Bool) -> Bool {
    pinCount > 0 || collapsed
  }

  // MARK: Folders

  /// Every pinned tab of `items`, its folders' and splits' included, in
  /// order.
  static func allPins(_ items: [any ClairPinnedItem]) -> [any ClairPin] {
    items.flatMap { item -> [any ClairPin] in
      if let pin = item.pin { return [pin] }
      if let split = item.split { return split.pins }
      return item.folder.map { allPins($0.items) } ?? []
    }
  }

  /// The pinned or favorited split of `items`, its folders' included, that
  /// holds `pinID`.
  static func split(containing pinID: PinID, in items: [any ClairPinnedItem]) -> (any ClairPinnedSplit)? {
    for item in items {
      if let split = item.split, split.pins.contains(where: { $0.pinID == pinID }) { return split }
      if let folder = item.folder, let split = split(containing: pinID, in: folder.items) { return split }
    }
    return nil
  }

  /// A folder's pinned tabs, at every depth, its splits' two included, in
  /// order.
  static func pins(of folder: any ClairFolder) -> [any ClairPin] {
    allPins(folder.items)
  }

  /// Every folder of `items`, at every depth, each before those in it.
  static func allFolders(_ items: [any ClairPinnedItem]) -> [any ClairFolder] {
    items.compactMap(\.folder).flatMap { [$0] + allFolders($0.items) }
  }

  /// How many folders deep a folder is, counting itself: 1 without folders.
  static func height(of folder: any ClairFolder) -> Int {
    1 + (folder.items.compactMap(\.folder).map(height).max() ?? 0)
  }

  /// The folders around the items of folder `folderID`, outermost first and
  /// itself last, or nil when `items` don't hold it.
  static func path(toFolder folderID: FolderID, in items: [any ClairPinnedItem]) -> [any ClairFolder]? {
    for folder in items.lazy.compactMap(\.folder) {
      if folder.folderID == folderID { return [folder] }
      if let path = path(toFolder: folderID, in: folder.items) { return [folder] + path }
    }
    return nil
  }

  /// Where a row of the pinned section is.
  struct RowPlace {
    /// The folders the row is listed under, outermost first. Under a closed
    /// one it's listed with that folder's own rows, whatever folder in it
    /// holds its item, so a closed folder is always the last.
    var under: [any ClairFolder] = []
    /// The folder that holds the row's item, where a drop beside it goes.
    var parent: (any ClairFolder)?

    /// How many steps the row is indented.
    var depth: Int { under.count }
  }

  /// One row of the pinned section.
  enum PinnedRow {
    case pin(any ClairPin, at: RowPlace)
    /// A pinned split, one row for its two pages.
    case split(any ClairPinnedSplit, at: RowPlace)
    case folder(any ClairFolder, at: RowPlace)

    var place: RowPlace {
      switch self {
      case .pin(_, let place), .split(_, let place), .folder(_, let place): place
      }
    }

    var id: String {
      switch self {
      case .pin(let pin, _): "pin-\(pin.pinID)"
      case .split(let split, _): "split-\(split.pinnedSplitID)"
      case .folder(let folder, _): "folder-\(folder.folderID)"
      }
    }

    /// The pinned tab, or a pinned split's leading one, which stands for the
    /// split in commands.
    var pin: (any ClairPin)? {
      switch self {
      case .pin(let pin, _): pin
      case .split(let split, _): split.pins.first
      case .folder: nil
      }
    }

    /// The ID of the item the row is: a pin's, a split's or a folder's.
    var itemID: String {
      switch self {
      case .pin(let pin, _): pin.pinID
      case .split(let split, _): split.pinnedSplitID
      case .folder(let folder, _): folder.folderID
      }
    }

    /// Whether the row is listed under the folder `folderID`.
    func isUnder(_ folderID: FolderID) -> Bool {
      place.under.contains { $0.folderID == folderID }
    }
  }

  /// The ID of a pinned item: its pin's, split's or folder's.
  static func itemID(_ item: any ClairPinnedItem) -> String {
    item.pin?.pinID ?? item.split?.pinnedSplitID ?? item.folder?.folderID ?? ""
  }

  /// Whether a pinned split's page shows: either pin's bound tab is
  /// `highlighted`.
  static func isSelected(_ split: any ClairPinnedSplit, highlighted: TabID) -> Bool {
    highlighted != ClairTabIDNone && split.pins.contains { $0.tabID == highlighted }
  }

  /// Whether a closed folder around the item lists it: a pin or a split the
  /// engine says is listed. A folder never is.
  static func isListed(_ item: any ClairPinnedItem) -> Bool {
    item.pin?.isListed ?? item.split?.pins.contains(where: \.isListed) ?? false
  }

  /// The pinned section's rows, as the engine's RowPins lists them for the
  /// tab commands: each pinned tab, and each folder, then its items' rows
  /// while it's open, at any depth. Under a closed folder, only the tabs and
  /// splits it lists, at any depth, without the rows of the folders in it.
  /// A collapsed section lists only the selected tab, without its folder
  /// (pinned-tabs spec, "Collapsing the pinned section"; tab-folders spec,
  /// "Folders in a collapsed pinned section").
  static func pinnedRows(_ items: [any ClairPinnedItem], collapsed: Bool, highlighted: TabID) -> [PinnedRow] {
    var rows: [PinnedRow] = []
    // With `shows`, only the tabs and splits it says, without any folder's row.
    func add(_ items: [any ClairPinnedItem], at place: RowPlace, where shows: ((any ClairPinnedItem) -> Bool)?) {
      for item in items {
        if let folder = item.folder {
          if let shows {
            add(folder.items, at: RowPlace(under: place.under, parent: folder), where: shows)
            continue
          }
          rows.append(.folder(folder, at: place))
          let inside = RowPlace(under: place.under + [folder], parent: folder)
          if folder.isOpen {
            add(folder.items, at: inside, where: nil)
          } else {
            add(folder.items, at: inside, where: { isListed($0) })
          }
        } else if shows?(item) ?? true {
          if let pin = item.pin {
            rows.append(.pin(pin, at: place))
          } else if let split = item.split {
            rows.append(.split(split, at: place))
          }
        }
      }
    }
    let isHighlighted = { (item: any ClairPinnedItem) -> Bool in
      if let split = item.split { return isSelected(split, highlighted: highlighted) }
      guard let pin = item.pin else { return false }
      return pin.tabID != ClairTabIDNone && pin.tabID == highlighted
    }
    if collapsed {
      add(items, at: RowPlace(), where: isHighlighted)
    } else {
      add(items, at: RowPlace(), where: nil)
    }
    return rows
  }

  /// The folder icon's state (tab-folders spec, "The folder row").
  enum FolderIcon: Equatable {
    case open
    case closed
    /// Closed, with "•••" while it lists a tab.
    case closedWithOpenTabs
  }

  /// Whether the folder is closed and lists a tab.
  static func listsTabs(_ folder: any ClairFolder) -> Bool {
    !folder.isOpen && pins(of: folder).contains(where: \.isListed)
  }

  static func folderIcon(_ folder: any ClairFolder) -> FolderIcon {
    if folder.isOpen { return .open }
    return listsTabs(folder) ? .closedWithOpenTabs : .closed
  }

  /// Whether a folder's row shows "Close This Folder" (−): on hover, while
  /// it's closed and lists a tab.
  static func showsCloseFolder(_ folder: any ClairFolder, isHovered: Bool) -> Bool {
    isHovered && listsTabs(folder)
  }

  static let closeFolderHelp = String(
    localized: "Close This Folder", bundle: #bundle,
    comment: "Tooltip of the minus button on a folder's row. Closes the open tabs inside it.")
  /// A new folder's name, and its field's placeholder.
  static let newFolderName = String(
    localized: "Untitled", bundle: #bundle,
    comment: "The name a new folder gets, until the user renames it. It's kept as the folder's name.")
  static let folderNamePlaceholder = String(
    localized: "Folder Title", bundle: #bundle,
    comment: "Placeholder of the field that renames a folder in the sidebar.")

  /// What keeping `draft` in a folder's name field does: an empty name keeps
  /// the one it has.
  static func folderNameChange(draft: String, current: String) -> NameChange {
    let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty || trimmed == current ? .unchanged : .rename(trimmed)
  }

  /// Whether the divider shows: while the Space has Today tabs, in a window
  /// with a pinned section (not incognito or guest ones).
  static func showsDivider(todayRowCount: Int, showsPins: Bool) -> Bool {
    showsPins && todayRowCount > 0
  }

  /// Whether Clear shows on the divider: while the pointer is over the
  /// sidebar and the divider shows.
  static func showsClear(todayRowCount: Int, showsPins: Bool, isSidebarHovered: Bool) -> Bool {
    isSidebarHovered && showsDivider(todayRowCount: todayRowCount, showsPins: showsPins)
  }

  /// Whether the window has Clear, which closes its unpinned tabs: a regular
  /// window, on its divider, an incognito one, beside its badge, and a blank
  /// one, in the Tabs menu alone. Not a guest window.
  static func hasClear(_ profileKind: ProfileKind) -> Bool {
    profileKind != .guest
  }

  /// Whether Clear shows beside an incognito window's badge: while the
  /// pointer is over the sidebar and the window lists a tab.
  static func showsIncognitoClear(todayRowCount: Int, profileKind: ProfileKind, isSidebarHovered: Bool) -> Bool {
    profileKind == .incognito && isSidebarHovered && todayRowCount > 0
  }

  // MARK: Tab names (tab-names spec)

  /// What keeping `draft` in the rename field does.
  enum NameChange: Equatable {
    /// The row keeps the name it has.
    case unchanged
    /// The row is named `name`.
    case rename(String)
    /// The custom name goes, and the row shows its page's title again.
    case clear
  }

  static func nameChange(draft: String, current: String?) -> NameChange {
    let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    let current = current ?? ""
    if trimmed.isEmpty {
      return current.isEmpty ? .unchanged : .clear
    }
    return trimmed == current ? .unchanged : .rename(trimmed)
  }

  // MARK: The pinned URL

  /// The schemes a pinned URL may have, as the engine's `IsPinnableURL`.
  static let pinnableSchemes: Set<String> = ["http", "https", "file", "chrome"]

  /// Whether the engine pins a tab at `url`: it refuses any other scheme,
  /// about:blank's among them, and a tab with no URL.
  static func isPinnable(_ url: URL?) -> Bool {
    url?.scheme.map { pinnableSchemes.contains($0.lowercased()) } ?? false
  }

  /// The URL Edit Pinned URL saves for what the user typed, or nil while it
  /// isn't one: an http, https, file or chrome URL, with https added to a
  /// host typed alone, as Chromium's fix-up does.
  static func fixedUpURL(_ text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
    let lowered = trimmed.lowercased()
    if let schemeEnd = lowered.range(of: "://") {
      let scheme = String(lowered[..<schemeEnd.lowerBound])
      guard pinnableSchemes.contains(scheme), let url = URL(string: trimmed) else {
        return nil
      }
      return scheme == "file" || (url.host()?.isEmpty == false) ? url : nil
    }
    // A host, with a dot or as localhost, and maybe a port and a path.
    let host = lowered.split(separator: "/", maxSplits: 1).first.map(String.init) ?? ""
    let name = host.split(separator: ":").first.map(String.init) ?? ""
    guard name == "localhost" || (name.contains(".") && !name.hasPrefix(".") && !name.hasSuffix(".")) else {
      return nil
    }
    guard let url = URL(string: "https://\(trimmed)"), url.host()?.isEmpty == false else { return nil }
    return url
  }

  /// What Copy Link copies: the page's current URL, or the pinned URL while
  /// it's closed.
  /// `tab` is the pin's page as the window last heard of it, where it knows:
  /// the pin's own copy of its tab is as old as the pins' last update.
  static func link(of pin: any ClairPin, tab: (any ClairTab)? = nil) -> String {
    if let tab = tab ?? Self.tab(of: pin), let link = TabListLogic.link(of: tab) {
      return link
    }
    return pin.url.absoluteString
  }

  // MARK: Rows and commands

  /// One of the rows Cmd+1 to Cmd+9 and Next Tab count: every pinned tab of
  /// the Space, open or not, then the Today rows. Favorites aren't rows, and
  /// neither are the tabs a closed folder hides.
  enum CommandRow: Equatable {
    case pin(PinID)
    case tab(TabID)
  }

  static func commandRows(pins: [any ClairPin], today: [any ClairTab]) -> [CommandRow] {
    pins.map { .pin($0.pinID) } + TabListLogic.rows(today).map { .tab($0.tabID) }
  }

  static func commandRows(items: [any ClairPinnedItem], highlighted: TabID, today: [any ClairTab]) -> [CommandRow] {
    let pins = pinnedRows(items, collapsed: false, highlighted: highlighted).compactMap(\.pin)
    return commandRows(pins: pins, today: today)
  }

  // MARK: Dragging

  /// Where a row dropped in the list goes.
  enum ListDrop: Equatable {
    /// At this index among the Space's pinned items, pinned tabs and folders.
    case pinned(Int)
    /// At this index among a folder's items.
    case folder(FolderID, Int)
    /// At this index in the Space's Today list, Peeks counted.
    case today(Int)
  }

  /// Where a row dropped before list item `destination` goes, in a list of
  /// pinned rows, `rows` of `items`, then `boundaryCount` rows that are
  /// neither (the row of the divider and "New Tab"), then the Today rows of
  /// `today`. `movingPinnedRow` is the index of a pinned row being moved
  /// within the list, which no longer counts once it's lifted;
  /// `movingTodayRow` the same for a Today row.
  ///
  /// A gap under the row of a folder that lists something is before the first
  /// row it lists; under any other row it's right after that row's item, in
  /// the folder that holds it. Nil where `folder`, the dragged folder, or
  /// else the one whose row moves, can't go: in itself, deeper than folders
  /// nest, or in Today.
  static func listDrop(
    destination: Int, rows: [PinnedRow], items: [any ClairPinnedItem], collapsed: Bool = false,
    boundaryCount: Int, today: [any ClairTab], movingPinnedRow: Int? = nil, movingTodayRow: Int? = nil,
    folder: (any ClairFolder)? = nil
  ) -> ListDrop? {
    let pinCount = rows.count
    var folder = folder
    if let movingPinnedRow, rows.indices.contains(movingPinnedRow), case .folder(let moving, _) = rows[movingPinnedRow] {
      folder = moving
    }
    if destination <= pinCount {
      let drop = pinnedDrop(
        destination: destination, rows: rows, items: items, collapsed: collapsed, moving: movingPinnedRow)
      if let folder, let drop, !fits(folder, at: drop, in: items) { return nil }
      return drop
    }
    guard folder == nil else { return nil }
    let rows = TabListLogic.rows(today)
    var row = min(max(destination - pinCount - boundaryCount, 0), rows.count)
    if let movingTodayRow, movingTodayRow < row {
      row -= 1
    }
    // Rows before it, each with its Peek and a split's other pane, less the
    // moving row's family.
    var others = rows
    if let movingTodayRow, rows.indices.contains(movingTodayRow) {
      others.remove(at: movingTodayRow)
    }
    // Each row's family, as `TabListLogic.rowFamily` lists it, counted from
    // one index of the tabs: a drag works this out on every new gap.
    let present = Set(today.map(\.tabID))
    let partners = Dictionary(today.map { ($0.tabID, $0) }, uniquingKeysWith: { first, _ in first })
    let familyCount = { (tab: any ClairTab) -> Int in
      var count = 1
      if tab.peekID != ClairTabIDNone, present.contains(tab.peekID) { count += 1 }
      if tab.splitPartnerID != ClairTabIDNone, let partner = partners[tab.splitPartnerID] {
        count += 1
        if partner.peekID != ClairTabIDNone, present.contains(partner.peekID) { count += 1 }
      }
      return count
    }
    let index = others.prefix(row).reduce(0) { $0 + familyCount($1) }
    return .today(index)
  }

  /// The place `row`'s item has.
  static func place(of row: PinnedRow, in items: [any ClairPinnedItem]) -> ListDrop {
    let siblings = row.place.parent?.items ?? items
    let index = siblings.firstIndex { itemID($0) == row.itemID } ?? siblings.count
    return row.place.parent.map { .folder($0.folderID, index) } ?? .pinned(index)
  }

  /// Whether `folder` can go at `drop`: not in itself or a folder it holds,
  /// and no folder in it deeper than folders nest.
  static func fits(_ folder: any ClairFolder, at drop: ListDrop, in items: [any ClairPinnedItem]) -> Bool {
    switch drop {
    case .pinned: return true
    case .today: return false
    case .folder(let target, _):
      guard let path = path(toFolder: target, in: items) else { return false }
      return !path.contains { $0.folderID == folder.folderID } && path.count + height(of: folder) <= ClairMaxFolderDepth
    }
  }

  /// The place of a gap among the pinned rows, nil among the rows of the
  /// folder being moved.
  private static func pinnedDrop(
    destination: Int, rows: [PinnedRow], items: [any ClairPinnedItem], collapsed: Bool, moving: Int?
  ) -> ListDrop? {
    let lifted = moving.flatMap { rows.indices.contains($0) ? rows[$0] : nil }
    /// `offset` places after the item of `row`, in the folder that holds it
    /// or at the top level, once the lifted row's item is out of the way.
    func place(of row: PinnedRow, offset: Int = 0) -> ListDrop {
      let parent = row.place.parent
      let siblings = parent?.items ?? items
      let at = siblings.firstIndex { itemID($0) == row.itemID } ?? siblings.count
      let before = siblings.prefix(at).count { itemID($0) != lifted?.itemID }
      let index = row.itemID == lifted?.itemID ? before : before + offset
      return parent.map { .folder($0.folderID, index) } ?? .pinned(index)
    }
    let end = ListDrop.pinned(items.count { itemID($0) != lifted?.itemID })
    let gap = min(max(destination, 0), rows.count)
    if collapsed {
      // Only the selected tab shows: before it is its own place, after it
      // the end of the section. Dragged itself, it stays.
      return lifted.map { place(of: $0) } ?? (gap < rows.count ? place(of: rows[gap]) : end)
    }
    if let moving, let lifted, gap > moving {
      // A dragged folder leaves with every row under it.
      let below: Int
      if case .folder(let folder, _) = lifted {
        below = rows[(moving + 1)...].prefix { $0.isUnder(folder.folderID) }.count
      } else {
        below = 0
      }
      if gap <= moving + 1 + below {
        // Where it is, or in itself.
        return below == 0 ? place(of: lifted) : nil
      }
    }
    guard gap > 0 else { return .pinned(0) }
    let above = rows[gap - 1]
    if case .folder(let folder, _) = above, gap < rows.count, rows[gap].isUnder(folder.folderID) {
      return place(of: rows[gap])
    }
    return place(of: above, offset: 1)
  }

  // MARK: Menus (sidebar, pinned-tabs and favorites specs)

  enum MenuCommand: Equatable {
    case copyLink
    case changeIcon
    case removeIcon
    case rename
    case duplicate
    case mute
    case unmute
    case pin
    case editPinnedPage
    /// Edit Pinned Page › Back to Pinned URL.
    case backToPinnedURL
    case replacePinnedURL
    case editPinnedURL
    /// Move to ›, whose items `MoveToMenu` gives.
    case moveTo
    case closeTab
    case closeTabsBelow
    case removePin
    case removeFavorite
    // A folder's.
    case newNestedFolder
    case turnIntoSpace
    case deleteFolder
    // Split view's.
    case splitWithTab
    case separateTabs
    /// A split's menu: Close Split View, and the heading over its pages and
    /// the submenu of the page at this index, in pane order.
    case closeSplit
    case pagesHeading
    case page(Int)
    /// New Folder with N Items, and Remove or Remove Pins, in the menu of rows
    /// selected together.
    case newFolderWithItems
    case remove
  }

  struct MenuItem: Equatable {
    let title: String
    let command: MenuCommand
    var isEnabled = true
  }

  static let splitWithTab = MenuItem(
    title: String(
      localized: "Split with Tab", bundle: #bundle,
      comment: "Menu item of a tab, in the sidebar and the Tabs menu. Shows it side by side with another tab."),
    command: .splitWithTab)
  static let separateTabs = MenuItem(
    title: String(
      localized: "Separate Tabs", bundle: #bundle,
      comment: "Menu item of a split view, in the sidebar and the menu bar. Ends the split, keeping its tabs."),
    command: .separateTabs)
  /// Copy Link's title, which a folder's popover's rows reuse.
  static var copyLinkTitle: String { copyLink.title }
  /// Copy Links' title, for several tabs selected together and for a split in a
  /// folder's popover.
  static let copyLinksTitle = String(
    localized: "Copy Links", bundle: #bundle,
    comment: "Menu item of several tabs selected together in the sidebar. Copies their pages' addresses.")
  private static let copyLink = MenuItem(
    title: String(
      localized: "Copy Link", bundle: #bundle, comment: "Menu item of a tab in the sidebar. Copies its page's address."),
    command: .copyLink)
  private static let duplicate = MenuItem(
    title: String(
      localized: "Duplicate", bundle: #bundle,
      comment: "Menu item of a tab or folder in the sidebar. Makes a copy of it."), command: .duplicate)
  /// Change Icon…, and Remove Icon for a tab that has one of its own
  /// (tab-icons spec).
  private static func icon(isCustom: Bool) -> [MenuItem] {
    let change = MenuItem(
      title: String(
        localized: "Change Icon…", bundle: #bundle,
        comment: "Menu item of a tab in the sidebar. Opens macOS's emoji picker, to choose the tab's icon."),
      command: .changeIcon)
    let remove = MenuItem(
      title: String(
        localized: "Remove Icon", bundle: #bundle,
        comment: "Menu item of a tab whose icon the user chose. Brings back its website's own icon."),
      command: .removeIcon)
    return isCustom ? [change, remove] : [change]
  }
  private static let rename = MenuItem(
    title: String(localized: "Rename…", bundle: #bundle, comment: "Menu item that starts renaming the thing it's on."),
    command: .rename)
  private static var moveTo: MenuItem { MenuItem(title: MoveToMenu.title, command: .moveTo) }
  private static let closeTab = MenuItem(
    title: String(
      localized: "Close Tab", bundle: #bundle, comment: "Menu item of a tab in the sidebar. Closes that tab."),
    command: .closeTab)
  private static let pinTab = MenuItem(
    title: String(
      localized: "Pin Tab", bundle: #bundle,
      comment: "Menu item of an unpinned tab, in the sidebar and the Tabs menu. Pins it to the Space."), command: .pin)
  private static let removePin = MenuItem(
    title: String(
      localized: "Remove Pin", bundle: #bundle,
      comment: "Menu item of a pinned tab or pinned split view in the sidebar. Removes it and closes its page."),
    command: .removePin)
  private static let editPinnedPage = MenuItem(
    title: String(
      localized: "Edit Pinned Page", bundle: #bundle,
      comment: "Menu item of a pinned tab or favorite, with a submenu that changes the address it's pinned to."),
    command: .editPinnedPage)

  /// What the pages of a menu's rows sound like, which its Mute follows, and
  /// a row's speaker.
  enum Sound {
    /// None plays or is muted, or is open.
    case none
    case playing
    /// None is heard, muted.
    case muted

    init(of tabs: [any ClairTab]) {
      let heard = tabs.filter { $0.isAudible || $0.isMuted }
      self = heard.isEmpty ? .none : heard.allSatisfy(\.isMuted) ? .muted : .playing
    }

    init(of tab: (any ClairTab)?) { self.init(of: tab.map { [$0] } ?? []) }
  }

  /// Mute, only while there's a sound to mute, or Unmute.
  private static func mute(_ sound: Sound) -> MenuItem {
    let isMuted = sound == .muted
    return MenuItem(
      title: isMuted
        ? String(localized: "Unmute", bundle: #bundle, comment: "Menu item of a muted tab. Lets it play sound again.")
        : String(localized: "Mute", bundle: #bundle, comment: "Menu item of a tab. Silences its sound."),
      command: isMuted ? .unmute : .mute, isEnabled: sound != .none)
  }

  /// A menu of `groups`, with a divider (nil) between each; a group left
  /// empty drops out with its divider.
  static func joined(_ groups: [[MenuItem]]) -> [MenuItem?] {
    var items: [MenuItem?] = []
    for group in groups where !group.isEmpty {
      if !items.isEmpty {
        items.append(nil)
      }
      items += group.map { Optional($0) }
    }
    return items
  }

  private static let closeTabsBelow = MenuItem(
    title: String(
      localized: "Close Tabs Below", bundle: #bundle,
      comment: "Menu item of an unpinned tab or split view in the sidebar. Closes the unpinned tabs below it."),
    command: .closeTabsBelow)
  private static let removeFavorite = MenuItem(
    title: String(
      localized: "Remove Favorite", bundle: #bundle, comment: "Menu item of a favorite. Removes it from the favorites."),
    command: .removeFavorite)

  /// A Today tab's menu (sidebar spec, "Today tab menu"): nil entries are
  /// dividers. Incognito and guest windows (`canPin` false) have no Pin Tab,
  /// Change Icon…, Rename… or Move to ›. `hasIcon` is whether it has a custom
  /// icon.
  static func todayMenu(sound: Sound, canPin: Bool, hasIcon: Bool = false) -> [MenuItem?] {
    joined([
      [copyLink] + (canPin ? [pinTab] : []),
      (canPin ? icon(isCustom: hasIcon) + [rename] : []) + [mute(sound)],
      [splitWithTab, duplicate] + (canPin ? [moveTo] : []),
      [closeTab, closeTabsBelow],
    ])
  }

  /// A pinned tab's menu (pinned-tabs spec, "Pinned tab menu").
  static func pinnedMenu(sound: Sound, hasIcon: Bool = false) -> [MenuItem?] {
    joined([
      [copyLink],
      icon(isCustom: hasIcon) + [rename, mute(sound), editPinnedPage],
      [splitWithTab, duplicate, moveTo],
      [removePin],
    ])
  }

  /// A favorite's menu (favorites spec, "Favorite menu").
  static func favoriteMenu(sound: Sound, hasIcon: Bool = false) -> [MenuItem?] {
    joined([
      [copyLink],
      icon(isCustom: hasIcon) + [rename, mute(sound), editPinnedPage],
      [splitWithTab, duplicate],
      [removeFavorite],
    ])
  }

  /// The × on a Today split's row, and the split's menu item.
  static let closeSplitView = String(
    localized: "Close Split View", bundle: #bundle,
    comment: """
      Tooltip of the × on a split view's row in the sidebar's Today section, and menu item of the row. Closes both \
      its tabs.
      """)

  /// Which split a split's menu is for.
  enum SplitKind {
    case today
    /// A pinned split, in a Space's pinned section.
    case pinned
    /// A favorited split, a tile among the favorites.
    case favorite
  }

  /// A page of a split, as its menu shows it: its title, as its chip shows
  /// it, and what it sounds like.
  struct SplitMenuPage: Equatable {
    let title: String
    var sound = Sound.none
  }

  /// The heading over a split's pages in its menu.
  static let pagesHeading = String(
    localized: "Tabs", bundle: #bundle,
    comment: "Heading over the two tabs of a split view, in its menu in the sidebar. Can't be chosen.")
  /// How much of a page's title a split's menu shows, in characters.
  static let splitPageTitleLimit = 25

  /// A page's title in its split's menu (split-view spec, "How a split's menu
  /// shows its pages"). Cut by characters, where a menu cuts by width.
  static func splitPageTitle(_ title: String) -> String {
    guard title.count > splitPageTitleLimit else { return title }
    var start = title.prefix(splitPageTitleLimit)
    while start.last?.isWhitespace == true { start.removeLast() }
    return start + "…"
  }

  /// A split's menu, one for the whole split, as Arc's (split-view spec, "The
  /// split row's menu" and "The menu of a pinned or favorited split"), with a
  /// submenu per page (`.page`, whose items `splitPageMenu` gives). Rename…
  /// names the split. Incognito and guest windows (`canPin` false) have no Pin
  /// Tab, Rename… or Move to ›, as a tab's menu.
  static func splitMenu(kind: SplitKind, canPin: Bool, pages: [SplitMenuPage]) -> [MenuItem?] {
    let last: [MenuItem] =
      switch kind {
      case .today: [MenuItem(title: closeSplitView, command: .closeSplit), closeTabsBelow]
      case .pinned: [removePin]
      case .favorite: [removeFavorite]
      }
    return joined([
      [separateTabs] + (canPin && kind == .today ? [pinTab] : []) + (canPin ? [rename] : []),
      [MenuItem(title: pagesHeading, command: .pagesHeading, isEnabled: false)]
        + pages.indices.map { MenuItem(title: splitPageTitle(pages[$0].title), command: .page($0)) },
      [duplicate] + (canPin && kind != .favorite ? [moveTo] : []),
      last,
    ])
  }

  /// A page's submenu in its split's menu: Copy Link, Duplicate, and Mute or
  /// Unmute (split-view spec, "A page's submenu in the split's menu").
  static func splitPageMenu(_ page: SplitMenuPage) -> [MenuItem] {
    [copyLink, duplicate, mute(page.sound)]
  }

  // MARK: The menu of rows selected together

  /// What the rows selected together hold, as their menu needs it.
  struct SelectionMenuState: Equatable {
    /// How many rows are selected.
    var count = 0
    /// Whether every row is in Today, or every row a pinned tab or split.
    var allToday = false
    var allPinned = false
    /// How many folders deep the tallest selected folder is, counting
    /// itself; 0 without a folder.
    var tallestFolder = 0
    /// What the selected tabs' pages sound like.
    var sound = Sound.none
    /// Whether the window shows pins: not an incognito or guest window.
    var showsPins = true
    var canMoveToSpace = false
  }

  /// The menu of rows selected together (tab-selection spec, "The menu of
  /// selected tabs", "The menu of a selection with a folder" and "Selections
  /// in incognito and guest windows"): nil entries are dividers. Each
  /// command is one a single row's menu has, worded for several, and acts on
  /// every selected row.
  static func selectionMenu(_ state: SelectionMenuState) -> [MenuItem?] {
    let copyLinks = MenuItem(title: copyLinksTitle, command: .copyLink)
    let newFolder = MenuItem(
      title: String(
        localized: "New Folder with \(state.count) Items", bundle: #bundle,
        comment: """
          Menu item of several rows selected together in the sidebar, tabs and folders. Makes a folder and moves them \
          into it. The placeholder is how many rows are selected, two or more.
          """),
      command: .newFolderWithItems,
      // The new folder is one deeper than the folders that go in it.
      isEnabled: 1 + state.tallestFolder <= ClairMaxFolderDepth)
    let closeTabs = MenuItem(
      title: String(
        localized: "Close Tabs", bundle: #bundle,
        comment: "Menu item of several tabs selected together in the sidebar. Closes them all."),
      command: .closeTab)
    guard state.tallestFolder == 0 else {
      let remove = MenuItem(
        title: String(
          localized: "Remove", bundle: #bundle,
          comment: """
            Menu item of several rows selected together in the sidebar, with a folder among them. Removes them all.
            """),
        command: .remove)
      // Favorites hold no folders, so Move to › has only Spaces to list.
      return joined([[copyLinks], (state.canMoveToSpace ? [moveTo] : []) + [newFolder], [remove]])
    }
    let pinTabs = MenuItem(
      title: String(
        localized: "Pin Tabs", bundle: #bundle,
        comment: "Menu item of several unpinned tabs selected together in the sidebar. Pins them to the Space."),
      command: .pin)
    let removePins = MenuItem(
      title: String(
        localized: "Remove Pins", bundle: #bundle,
        comment: """
          Menu item of several pinned tabs selected together in the sidebar. Removes them and closes their pages.
          """),
      command: .remove)
    return joined([
      [copyLinks] + (state.showsPins && state.allToday ? [pinTabs] : []),
      [mute(state.sound), duplicate] + (state.showsPins ? [moveTo, newFolder] : []),
      [state.allPinned ? removePins : closeTabs],
    ])
  }

  /// A folder's menu (tab-folders spec, "Folder menu"): Move to › only
  /// with another Space, and New Nested Folder… disabled on a folder as deep
  /// as folders nest (`canNest` false).
  static func folderMenu(name: String, canNest: Bool, canMoveToSpace: Bool) -> [MenuItem?] {
    var items: [MenuItem?] = [
      MenuItem(
        title: String(
          localized: "New Nested Folder…", bundle: #bundle,
          comment: "Menu item of a folder in the sidebar. Adds a folder inside it, with its name in a field."),
        command: .newNestedFolder, isEnabled: canNest),
      MenuItem(
        title: String(
          localized: "Turn “\(name)” into Space", bundle: #bundle,
          comment:
            "Menu item of a folder in the sidebar. Makes a new Space of its tabs. The placeholder is the folder's name."
        ),
        command: .turnIntoSpace),
      nil,
      rename,
      nil,
      duplicate,
    ]
    if canMoveToSpace {
      items.append(moveTo)
    }
    items += [
      nil,
      MenuItem(
        title: String(
          localized: "Delete", bundle: #bundle,
          comment: "Button or menu item that deletes the thing it's on, after confirming where the dialog says so."),
        command: .deleteFolder),
    ]
    return items
  }

  // MARK: Folder dialogs

  static let newFolderDialogTitle = String(
    localized: "New Folder…", bundle: #bundle,
    comment: "Title of the dialog that makes a folder, and the Tabs menu item that opens it.")
  static let newFolderDialogPlaceholder = String(
    localized: "What are you organizing?", bundle: #bundle,
    comment: "Placeholder of the New Folder dialog's name field.")
  static let newFolderDialogButton = String(
    localized: "Create", bundle: #bundle, comment: "Button in the New Folder dialog. Makes the folder.")

  /// Create needs a name (tab-folders spec, "New Folder dialog").
  static func canCreateFolder(_ text: String) -> Bool {
    !SpacesLogic.cleanName(text).isEmpty
  }

  /// Whether Delete asks first: only for a folder with tabs, at any depth.
  static func folderDeletionNeedsConfirmation(_ folder: any ClairFolder) -> Bool {
    !pins(of: folder).isEmpty
  }

  /// Whether Remove asks first for rows selected together: as for one folder.
  static func removalNeedsConfirmation(_ rows: [SelectedRow]) -> Bool {
    rows.contains { row in
      if case .folder(let folder) = row { return folderDeletionNeedsConfirmation(folder) }
      return false
    }
  }

  static func folderDeletionTitle(_ name: String) -> String {
    String(
      localized: "Delete your “\(name)” folder?", bundle: #bundle,
      comment: "Title of the dialog that confirms deleting a folder with tabs. The placeholder is the folder's name.")
  }

  /// Clair has no archive: the tabs go.
  static let folderDeletionMessage = String(
    localized: "Deleting this folder removes the tabs inside it.", bundle: #bundle,
    comment: "Message of the dialog that confirms deleting a folder with tabs.")
  static let folderDeletionButton = String(
    localized: "Delete Folder", bundle: #bundle,
    comment: "Button in the dialog that confirms deleting a folder with tabs. Deletes it and its tabs.")

  /// Edit Pinned Page's items; Back to Pinned URL and Replace need the page
  /// open away from its pinned URL.
  static func editPinnedPageMenu(_ pin: any ClairPin) -> [MenuItem] {
    [
      MenuItem(
        title: String(
          localized: "Back to Pinned URL", bundle: #bundle,
          comment: "Edit Pinned Page submenu item. Goes back to the address the tab is pinned to."),
        command: .backToPinnedURL, isEnabled: isNavigatedAway(pin)),
      MenuItem(
        title: String(
          localized: "Replace Pinned URL with Current", bundle: #bundle,
          comment: "Edit Pinned Page submenu item. Pins the tab to the page it shows now."),
        command: .replacePinnedURL, isEnabled: isNavigatedAway(pin)),
      MenuItem(
        title: String(
          localized: "Edit…", bundle: #bundle,
          comment: "Edit Pinned Page submenu item. Opens a dialog to type the address the tab is pinned to."),
        command: .editPinnedURL),
    ]
  }

  // MARK: The main menu's items

  /// What the Tabs and View menus' Clair items act on in a window.
  struct MenuState: Equatable {
    var showsPins = true
    /// Whether the window has Clear (`hasClear(_:)`).
    var hasClear = true
    /// The selected row is a Today tab.
    var activeIsToday = false
    /// The selected row is a pinned tab, or a favorite.
    var activePinIsFavorite: Bool?
    var todayRowCount = 0
    var isCollapsed = false
  }

  enum MainMenuCommand: Int, CaseIterable {
    case togglePin = 1
    /// Tabs › Move to › Favorites.
    case pinToFavorites
    /// Tabs › Clear Unpinned Tabs.
    case clearToday
    case toggleCollapse
    /// Tabs › New Folder….
    case newFolder
  }

  static func title(of command: MainMenuCommand, in state: MenuState) -> String {
    switch command {
    case .togglePin:
      state.activePinIsFavorite == false
        ? String(
          localized: "Unpin Tab", bundle: #bundle,
          comment: "Tabs menu item, on a pinned tab. Turns it back into an unpinned tab.")
        : pinTab.title
    case .pinToFavorites: MoveToMenu.favoritesTitle
    case .clearToday:
      String(
        localized: "Clear Unpinned Tabs", bundle: #bundle, comment: "Tabs menu item. Closes the Space's unpinned tabs.")
    case .toggleCollapse:
      state.isCollapsed
        ? String(
          localized: "Expand Pinned Tabs", bundle: #bundle,
          comment: "View menu item. Shows the Space's pinned tabs again.")
        : String(
          localized: "Collapse Pinned Tabs", bundle: #bundle,
          comment: "View menu item. Folds the Space's pinned tabs away.")
    case .newFolder: newFolderDialogTitle
    }
  }

  /// tabs-menu spec, "Pin items" and "Clear Unpinned Tabs": no pin item in
  /// an incognito or guest window, and no Clear in a guest one; the pin items
  /// on a Today or pinned tab, not a favorite.
  static func isEnabled(_ command: MainMenuCommand, in state: MenuState) -> Bool {
    if command == .clearToday { return state.hasClear && state.todayRowCount > 0 }
    guard state.showsPins else { return false }
    switch command {
    case .togglePin, .pinToFavorites: return state.activeIsToday || state.activePinIsFavorite == false
    case .clearToday: return false
    case .toggleCollapse: return true
    case .newFolder: return true
    }
  }
}
