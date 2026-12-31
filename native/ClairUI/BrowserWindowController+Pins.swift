// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The window's pinned tabs, favorites and tab names.
extension BrowserWindowController {
  // MARK: Keeping the model up to date

  /// Reads the pins, the collapse and the favorites box again.
  func pinsChanged() {
    model.reloadPins()
    refreshPinPreferences()
    if let rename = model.renaming, !isListed(rename.row) {
      model.renaming = nil
    }
    endIconEditOfUnlisted()
    beginNamingNewFolder()
  }

  /// The choosing of an icon ends with its row or tile.
  func endIconEditOfUnlisted() {
    guard let target = model.iconEdit else { return }
    let isListed =
      switch target {
      case .tab(let tabID): model.tabs.contains { $0.tabID == tabID }
      case .pin(let pinID): (model.pins + model.favorites).contains { $0.pinID == pinID }
      }
    if !isListed { model.iconEdit = nil }
  }

  /// A folder New Folder added gets its name field once it's listed, which
  /// may be with a later update than the call's.
  private func beginNamingNewFolder() {
    guard let folderID = pendingNewFolder, isListed(.folder(folderID)) else { return }
    pendingNewFolder = nil
    model.iconEdit = nil
    model.renaming = RowRename(row: .folder(folderID))
  }

  /// The collapse of the shown Space's pinned section and the favorites box,
  /// from the user's preferences. The header's chevron turns, and the rows
  /// slide, when the collapse changes in the Space shown (SpaceHeaderView,
  /// TabListChange).
  func refreshPinPreferences() {
    model.isPinnedSectionCollapsed = model.showsPins && pinsPreferences.isCollapsed(model.shownSpaceID)
    guard model.showsPins, let profileID = model.profileID else {
      model.showsFavoritesHint = false
      return
    }
    // A profile that has had a favorite never shows the box again.
    if !model.favorites.isEmpty {
      pinsPreferences.finishFavoritesHint(for: profileID)
    }
    model.showsFavoritesHint = pinsPreferences.showsFavoritesHint(
      for: profileID, favoriteCount: model.favorites.count)
  }

  func isPinnedSectionCollapsed(in spaceID: SpaceID) -> Bool {
    model.showsPins && pinsPreferences.isCollapsed(spaceID)
  }

  private func isListed(_ row: RowRename.Row) -> Bool {
    switch row {
    case .tab(let tabID): model.tabs.contains { $0.tabID == tabID }
    case .pin(let pinID): model.pins.contains { $0.pinID == pinID } || model.favorites.contains { $0.pinID == pinID }
    case .folder(let folderID):
      // A folder in a closed one has no row.
      PinsLogic.pinnedRows(model.pinnedItems, collapsed: false, highlighted: ClairTabIDNone).contains {
        $0.itemID == folderID
      }
    case .split(let tabID): model.tabs.contains { $0.tabID == tabID }
    case .pinnedSplit(let splitID): model.pins.contains { $0.pinnedSplitID == splitID }
    }
  }

  /// What the Tabs menu's pin items and View › Collapse Pinned Tabs act on.
  var pinMenuState: PinsLogic.MenuState {
    guard model.showsPins else {
      return PinsLogic.MenuState(
        showsPins: false, hasClear: PinsLogic.hasClear(model.profileKind),
        todayRowCount: TabListLogic.rowCount(model.tabs))
    }
    // The row's highlight stays on a split's leading pane; the commands are
    // the focused pane's.
    let highlighted = model.highlightedTab
    let commandTab = model.commandTab
    let pin = model.pin(ofTab: commandTab)
    let rows = TabListLogic.rows(model.tabs)
    return PinsLogic.MenuState(
      showsPins: true,
      activeIsToday: pin == nil && rows.contains { $0.tabID == highlighted || $0.tabID == commandTab },
      activePinIsFavorite: pin?.isFavorite,
      todayRowCount: TabListLogic.rowCount(model.tabs),
      isCollapsed: model.isPinnedSectionCollapsed)
  }

  /// One of the Tabs menu's pin items, or View › Collapse Pinned Tabs.
  func perform(_ command: PinsLogic.MainMenuCommand) {
    let highlighted = model.commandTab
    switch command {
    case .togglePin:
      if let pin = model.pin(ofTab: highlighted) {
        if !pin.isFavorite {
          unpin(pin.pinID)
        }
      } else if highlighted != ClairTabIDNone {
        pin(tab: highlighted)
      }
    case .pinToFavorites:
      if let pin = model.pin(ofTab: highlighted) {
        if !pin.isFavorite {
          pinToFavorites(pin: pin.pinID)
        }
      } else if highlighted != ClairTabIDNone {
        pinToFavorites(tab: highlighted)
      }
    case .clearToday:
      clearToday()
    case .toggleCollapse:
      togglePinnedSection()
    case .newFolder:
      newFolderWithDialog()
    }
  }

  // MARK: PinActions

  func openPin(_ pinID: PinID) {
    guard let pin = model.spaces.pin(pinID) else {
      browser?.openPin(pinID)
      return
    }
    // A pinned tab with a Peek shows with its Peek.
    if let tab = model.tab(ofPin: pin), tab.peekID != ClairTabIDNone {
      browser?.activate(tab: tab.peekID)
      return
    }
    browser?.openPin(pinID)
  }

  func pin(tab: TabID) {
    guard model.showsPins else { return }
    // At the end of the pinned section, outside any folder.
    model.spaces.pin(tab: tab, at: model.pinnedItems.count)
  }

  func pinToFavorites(tab: TabID) {
    guard model.showsPins else { return }
    model.spaces.favorite(tab: tab, at: model.favorites.count)
  }

  func pinToFavorites(pin: PinID) {
    guard model.showsPins else { return }
    model.spaces.movePin(pin, toFavoritesAt: model.favorites.count)
  }

  func unpin(_ pinID: PinID) {
    browser?.unpin(pinID, to: 0)
  }

  func removePin(_ pinID: PinID) {
    model.spaces.removePin(pinID)
  }

  func folderRowHoverChanged(_ folderID: FolderID, isHovered: Bool, row: NSView) {
    folderPopover.rowHoverChanged(folderID, isHovered: isHovered, row: row)
  }

  func folderRowClicked(_ folderID: FolderID) {
    folderPopover.rowClicked(folderID)
  }

  func closeKeepingPin(_ pinID: PinID) {
    guard let pin = model.spaces.pin(pinID), pin.tabID != ClairTabIDNone else { return }
    browser?.close(tab: pin.tabID)
  }

  func returnToPinnedURL(_ pinID: PinID) {
    let tab = model.spaces.pin(pinID).flatMap { model.tab(ofPin: $0) }
    model.spaces.returnToPinnedURL(pinID)
    // peek spec, "Closing a Peek": it was opened from the page that goes.
    if let tab, tab.peekID != ClairTabIDNone {
      browser?.closePeek(of: tab.tabID)
    }
  }

  func replacePinnedURL(_ pinID: PinID) {
    model.spaces.replacePinnedURLWithCurrent(pinID)
  }

  func editPinnedURL(_ pinID: PinID) {
    guard let pin = model.spaces.pin(pinID) else { return }
    PinDialogs.showEditURL(of: pin, on: dialogs, spaces: model.spaces)
  }

  func copyLink(ofPin pinID: PinID) {
    guard let pin = model.spaces.pin(pinID) else { return }
    copyLinkToPasteboard(model.link(of: pin))
  }

  func duplicate(pin pinID: PinID) {
    guard let pin = model.spaces.pin(pinID) else { return }
    if pin.tabID != ClairTabIDNone {
      browser?.duplicate(tab: pin.tabID)
    } else {
      // pinned-tabs spec: the same URL as a new Today tab at the top. The
      // engine makes it, with the pin's name and icon, in the background.
      if let copy = copy(ofPin: pinID) { activate(tab: copy) }
    }
  }

  func setMuted(_ muted: Bool, pin pinID: PinID) {
    guard let pin = model.spaces.pin(pinID), pin.tabID != ClairTabIDNone else { return }
    browser?.setMuted(muted, tab: pin.tabID)
  }

  func movePin(_ pinID: PinID, toSpace spaceID: SpaceID) {
    guard let space = model.spaces.space(spaceID), let pin = model.spaces.pin(pinID) else { return }
    let isActive = pin.tabID != ClairTabIDNone && pin.tabID == model.highlightedTab
    // spaces spec: at the end of the other Space's pinned section.
    model.spaces.movePin(pinID, toSpace: spaceID, at: Int.max)
    if !isActive {
      model.notice.show(
        Notice(text: SpacesLogic.movedNotice(space.name), identifier: Self.movedNoticeID))
    }
  }

  func beginRenaming(_ rename: RowRename) {
    guard model.showsPins else { return }
    // Double-click selects the row too, as its first click did.
    model.iconEdit = nil
    model.renaming = rename
  }

  func beginChangingIcon(of target: TabIconTarget) {
    guard model.showsPins else { return }
    revealSidebarForEditing()
    model.renaming = nil
    model.spaceHeaderEdit = nil
    model.newSpaceForm = nil
    model.iconEdit = target
  }

  func setIcon(_ icon: String?, for target: TabIconTarget) {
    model.spaces.setIcon(icon, for: target)
  }

  func endChangingIcon(of target: TabIconTarget) {
    // Another's may have begun, which ended this one.
    if model.iconEdit == target { model.iconEdit = nil }
    returnKeyboardToPage()
  }

  func endRenaming(_ row: RowRename.Row, change: PinsLogic.NameChange) {
    if model.renaming?.row == row {
      model.renaming = nil
    }
    // Return, Esc or a click outside.
    returnKeyboardToPage()
    let name: String?
    switch change {
    case .unchanged: return
    case .rename(let new): name = new
    case .clear: name = nil
    }
    switch row {
    case .tab(let tabID): model.spaces.setName(name, forTab: tabID)
    case .pin(let pinID): model.spaces.setName(name, forPin: pinID)
    case .split(let tabID): model.spaces.setSplitName(name, forTab: tabID)
    case .pinnedSplit(let splitID): model.spaces.setName(name, forPinnedSplit: splitID)
    case .folder(let folderID):
      // An empty name keeps the folder's.
      if let name { model.spaces.renameFolder(folderID, to: name) }
    }
  }

  func renameFavorite(_ pinID: PinID) {
    guard let pin = model.spaces.pin(pinID) else { return }
    PinDialogs.showRename(of: pin, on: dialogs, spaces: model.spaces)
  }

  func renameFavoritedSplit(_ splitID: PinnedSplitID) {
    guard let split = model.favoriteItems.lazy.compactMap(\.split).first(where: { $0.pinnedSplitID == splitID }) else {
      return
    }
    PinDialogs.showRename(ofSplit: split, on: dialogs, spaces: model.spaces)
  }

  func clickFavorite(_ pinID: PinID, _ click: FavoriteClick) {
    // The pin as it is now: the first click of a double-click may have opened
    // it, and the host reloads a page already at its pinned URL.
    guard let pin = model.spaces.pin(pinID) else { return }
    switch click {
    case .open:
      openFavorite(pin)
    case .goBack:
      openFavorite(pin)
      goBackToPinnedURL(pin)
    case .moveToToday:
      // A copy, since the engine moves no page out of its pin and keeps the
      // pin: it has the page's history, but loads again. It's made before the
      // page goes back.
      guard copy(ofPin: pinID) != nil else { return }
      // Opened first: going back closes its Peek, which opening it selects.
      openFavorite(pin)
      goBackToPinnedURL(pin)
    case .split:
      let shown = shownRowTabID
      guard canAddSplitView, model.shownSplit == nil, shown != pin.tabID, let copy = copy(ofPin: pinID) else {
        openFavorite(pin)
        return
      }
      split(tab: shown, with: copy, side: .trailing)
    case .nothing:
      break
    }
  }

  /// Shows a favorite's page, or the favorited split `pin` is a page of, as a
  /// click on a split's row does.
  private func openFavorite(_ pin: any ClairPin) {
    if let split = PinsLogic.split(containing: pin.pinID, in: model.favoriteItems) {
      SplitRows.open(split, actions: self)
    } else {
      openPin(pin.pinID)
    }
  }

  private func goBackToPinnedURL(_ pin: any ClairPin) {
    if PinsLogic.isNavigatedAway(pin) { returnToPinnedURL(pin.pinID) }
  }

  func clearToday() {
    guard PinsLogic.hasClear(model.profileKind), TabListLogic.rowCount(model.tabs) > 0 else { return }
    browser?.clearToday()
  }

  func togglePinnedSection() {
    guard model.showsPins else { return }
    pinsPreferences.setCollapsed(!model.isPinnedSectionCollapsed, for: model.shownSpaceID)
  }

  func dismissFavoritesHint() {
    guard let profileID = model.profileID else { return }
    pinsPreferences.finishFavoritesHint(for: profileID)
    model.showsFavoritesHint = false
  }

  func drop(_ item: SidebarDragItem, on target: SidebarDropTarget) {
    // A drop leaves nothing selected but the active tab (tab-selection spec,
    // "Ending the selection").
    defer { model.endSelection() }
    if case .rows(let rows) = item {
      drop(rows: rows, on: target)
      return
    }
    if case .split(let onto, let side) = target {
      split(dropping: item, onto: onto, side: side)
      return
    }
    guard model.showsPins else {
      if case .tab(let tabID) = item, case .today(let index) = target {
        move(tab: tabID, to: index)
      }
      return
    }
    switch (item, target) {
    case (.tab(let tabID), .pinned(let index)):
      model.spaces.pin(tab: tabID, at: index)
    case (.tab(let tabID), .folder(let folderID, let index)):
      model.spaces.pin(tab: tabID, inFolder: folderID, at: index)
    case (.tab(let tabID), .today(let index)):
      move(tab: tabID, to: index)
    case (.tab(let tabID), .favorites(let index)):
      model.spaces.favorite(tab: tabID, at: index)
    case (.pin(let pinID), .pinned(let index)):
      model.spaces.movePin(pinID, toSpace: model.shownSpaceID, at: index)
    case (.pin(let pinID), .folder(let folderID, let index)):
      model.spaces.movePin(pinID, toSpace: model.shownSpaceID, folder: folderID, at: index)
    case (.pin(let pinID), .today(let index)):
      browser?.unpin(pinID, to: index)
    case (.pin(let pinID), .favorites(let index)):
      model.spaces.movePin(pinID, toFavoritesAt: index)
    // A folder moves only within the pinned section; dropped anywhere else,
    // it stays where it was.
    case (.folder(let folderID), .pinned(let index)):
      model.spaces.moveFolder(folderID, toSpace: model.shownSpaceID, at: index)
    case (.folder(let folderID), .folder(let outerID, let index)):
      model.spaces.moveFolder(folderID, toSpace: model.shownSpaceID, folder: outerID, at: index)
    case (.folder, _), (_, .split), (.rows, _):
      break
    }
  }

  // MARK: Folders

  /// New Folder in the plus menu, the header's menu and the sidebar's: an
  /// open folder named "Untitled" at the end of the pinned section, whose
  /// name field shows once it's listed.
  func newFolder() {
    guard model.showsPins else { return }
    if model.isPinnedSectionCollapsed {
      pinsPreferences.setCollapsed(false, for: model.shownSpaceID)
    }
    guard
      let folderID = model.spaces.createFolder(
        named: PinsLogic.newFolderName, inSpace: model.shownSpaceID, at: model.pinnedItems.count)
    else { return }
    nameNewFolder(folderID)
  }

  /// Shows a new folder's name field, once it's listed.
  func nameNewFolder(_ folderID: FolderID) {
    pendingNewFolder = folderID
    beginNamingNewFolder()
  }

  /// New Nested Folder…: an open folder named "Untitled" at the end of
  /// `folderID`, which opens, with its name field once it's listed.
  func newNestedFolder(in folderID: FolderID) {
    guard model.showsPins, let outer = model.spaces.folder(folderID) else { return }
    if !outer.isOpen {
      model.spaces.setFolder(folderID, open: true)
    }
    guard
      let nested = model.spaces.createFolder(
        named: PinsLogic.newFolderName, inSpace: outer.spaceID, folder: folderID, at: outer.items.count)
    else { return }
    pendingNewFolder = nested
    beginNamingNewFolder()
  }

  /// Tabs › New Folder…: asks for the name, then adds the folder, without a
  /// name field.
  func newFolderWithDialog() {
    guard model.showsPins else { return }
    let spaces = model.spaces
    let spaceID = model.shownSpaceID
    PinDialogs.showNewFolder(on: dialogs) { [weak self] name in
      guard let self else { return }
      if model.isPinnedSectionCollapsed && model.shownSpaceID == spaceID {
        pinsPreferences.setCollapsed(false, for: spaceID)
      }
      spaces.createFolder(named: name, inSpace: spaceID, at: spaces.pinnedItems(inSpace: spaceID).count)
    }
  }

  func toggleFolder(_ folderID: FolderID) {
    guard let folder = model.spaces.folder(folderID) else { return }
    model.spaces.setFolder(folderID, open: !folder.isOpen)
  }

  func closeTabs(inFolder folderID: FolderID) {
    model.spaces.closeTabs(inFolder: folderID)
  }

  /// The window shows the new Space, with the switching animation.
  func turnFolderIntoSpace(_ folderID: FolderID) {
    guard let spaceID = model.spaces.turnFolderIntoSpace(folderID) else { return }
    showSpace(spaceID)
  }

  func duplicateFolder(_ folderID: FolderID) {
    model.spaces.duplicateFolder(folderID)
  }

  /// At the end of the other Space's pinned section. A window whose
  /// active tab was in it follows it; otherwise a notice says where it went.
  func moveFolder(_ folderID: FolderID, toSpace spaceID: SpaceID) {
    guard let space = model.spaces.space(spaceID), let folder = model.spaces.folder(folderID) else { return }
    let highlighted = model.highlightedTab
    let holdsActive = highlighted != ClairTabIDNone && PinsLogic.pins(of: folder).contains { $0.tabID == highlighted }
    model.spaces.moveFolder(folderID, toSpace: spaceID, at: Int.max)
    if !holdsActive {
      model.notice.show(
        Notice(text: SpacesLogic.folderMovedNotice(space.name), identifier: Self.movedNoticeID))
    }
  }

  /// A folder without tabs goes at once; one with tabs, at any depth,
  /// asks first.
  func deleteFolder(_ folderID: FolderID) {
    guard let folder = model.spaces.folder(folderID) else { return }
    let spaces = model.spaces
    guard PinsLogic.folderDeletionNeedsConfirmation(folder) else {
      spaces.deleteFolder(folderID)
      return
    }
    dialogs.show(ClairDialog(PinDialogs.deleteFolderPage(name: folder.name))) { answer in
      if answer == .accepted {
        spaces.deleteFolder(folderID)
      }
    }
  }
}
