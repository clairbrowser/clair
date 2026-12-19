// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// One row of a closed folder's popover (add-folder-hover-list D3): a pinned
/// tab, or one page of a pinned split.
struct FolderPopoverRow {
  let pin: any ClairPin
  /// Its name, or else its title, as its row in the sidebar reads.
  let title: String
  let icon: NSImage?
  let isLoading: Bool
  /// What the search looks in: the name, the titles, the pinned URL and the
  /// open page's URL.
  let searchTexts: [String]
  /// The button under the pointer, as its row in the sidebar shows it (D4).
  let button: PinsLogic.RowButton
  let buttonAction: FolderPopoverList.ButtonAction
  /// What a click or Return does.
  let choice: FolderPopoverList.Choice

  var id: PinID { pin.pinID }

  /// What the row's view shows, to tell whether it changed.
  var shown: Shown {
    Shown(id: id, title: title, icon: icon.map(ObjectIdentifier.init), isLoading: isLoading, button: button)
  }

  struct Shown: Equatable {
    let id: PinID
    let title: String
    let icon: ObjectIdentifier?
    let isLoading: Bool
    let button: PinsLogic.RowButton
  }
}

/// The rules of a closed folder's popover, kept apart from its views
/// (add-folder-hover-list D3, D4).
enum FolderPopoverList {
  /// What a row's button does: what it does on the tab's row in the sidebar.
  enum ButtonAction: Equatable {
    case closeKeepingPin(PinID)
    case removePin(PinID)
    /// The − of an open split's page, which closes both its pages.
    case closeSplit(TabID)
  }

  /// How a row shows its tab.
  enum Choice: Equatable {
    /// Opens the pin, or shows its open page.
    case openPin(PinID)
    /// Shows a split's open page, with the keyboard in it.
    case activate(TabID)
    /// Opens a split that isn't open, with the keyboard in this page.
    case openSplitPage(PinID)
  }

  /// Every pinned tab of `folder`, at every depth, its splits' pages each a
  /// row, in the sidebar's order. `highlighted` is the window's highlighted
  /// row, which is the selected tab, and `tab` gives a pin's open page as
  /// last reported.
  static func rows(
    of folder: any ClairFolder, highlighted: TabID, tab: (any ClairPin) -> (any ClairTab)?
  ) -> [FolderPopoverRow] {
    entries(folder.items).map { pin, split in
      row(pin, in: split, highlighted: highlighted, tab: tab(pin))
    }
  }

  /// Each pinned tab of `items` with the split that holds it, if any.
  private static func entries(_ items: [any ClairPinnedItem]) -> [(any ClairPin, (any ClairPinnedSplit)?)] {
    items.flatMap { item -> [(any ClairPin, (any ClairPinnedSplit)?)] in
      if let pin = item.pin { return [(pin, nil)] }
      if let split = item.split { return split.pins.map { ($0, split) } }
      return item.folder.map { entries($0.items) } ?? []
    }
  }

  private static func row(
    _ pin: any ClairPin, in split: (any ClairPinnedSplit)?, highlighted: TabID, tab: (any ClairTab)?
  ) -> FolderPopoverRow {
    let title = PinsLogic.title(of: pin, tab: tab)
    let button: PinsLogic.RowButton
    let action: ButtonAction
    let choice: Choice
    if let split {
      // The split's own button, for both its pages (split-view).
      let openTab = split.pins.first { $0.tabID != ClairTabIDNone }?.tabID
      let isActive = split.pins.contains { $0.tabID != ClairTabIDNone && $0.tabID == highlighted }
      button = PinsLogic.rowButton(isSelected: isActive)
      if isActive, let openTab {
        action = .closeSplit(openTab)
      } else {
        action = .removePin(pin.pinID)
      }
      choice = pin.tabID != ClairTabIDNone ? .activate(pin.tabID) : .openSplitPage(pin.pinID)
    } else {
      button = PinsLogic.rowButton(isSelected: pin.tabID != ClairTabIDNone && pin.tabID == highlighted)
      action = button == .closeKeepingPin ? .closeKeepingPin(pin.pinID) : .removePin(pin.pinID)
      choice = .openPin(pin.pinID)
    }
    var texts = [title, pin.title, pin.url.absoluteString]
    if let name = pin.name, !name.isEmpty { texts.append(name) }
    if let tab {
      texts.append(tab.title)
      texts.append(tab.url?.absoluteString ?? tab.urlText)
    }
    return FolderPopoverRow(
      pin: pin, title: title, icon: PinsLogic.icon(of: pin, tab: tab), isLoading: tab?.isLoading == true,
      searchTexts: texts, button: button, buttonAction: action, choice: choice)
  }

  /// The rows whose texts hold `text`, ignoring case and accents, in their
  /// order; all of them while it's empty.
  static func filter(_ rows: [FolderPopoverRow], by text: String) -> [FolderPopoverRow] {
    guard !text.isEmpty else { return rows }
    return rows.filter { row in row.searchTexts.contains { $0.localizedStandardContains(text) } }
  }

  /// The highlight moved `delta` rows from `index`, round the ends.
  static func move(_ index: Int?, by delta: Int, count: Int) -> Int? {
    guard count > 0 else { return nil }
    guard let index else { return delta > 0 ? 0 : count - 1 }
    return ((index + delta) % count + count) % count
  }

  /// The highlight once the rows change under it: the row of the same tab,
  /// or else the row now in its place.
  static func keptHighlight(id: PinID?, index: Int?, in rows: [FolderPopoverRow]) -> Int? {
    guard !rows.isEmpty else { return nil }
    if let id, let kept = rows.firstIndex(where: { $0.id == id }) { return kept }
    return min(index ?? 0, rows.count - 1)
  }

  /// The tabs a closed folder's popover lists: none for an open folder.
  static func showsPopover(for folder: any ClairFolder) -> Bool {
    !folder.isOpen && !PinsLogic.pins(of: folder).isEmpty
  }
}
