// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// One row of a closed folder's popover: a pinned tab or a pinned split.
struct FolderPopoverRow {
  /// Its pinned tab, or the split's.
  let pins: [any ClairPin]
  /// An icon per page.
  let icons: [Icon]
  /// The tab's name, or else its title, as its row in the sidebar reads; a
  /// split's name, or else its pages' titles.
  let titles: [String]
  /// What the search looks in: the names, the titles, the pinned URLs and the
  /// open pages' URLs.
  let searchTexts: [String]
  /// The button under the pointer, as its row in the sidebar shows it.
  let button: PinsLogic.RowButton
  let buttonAction: FolderPopoverList.ButtonAction
  /// What a click or Return does.
  let choice: FolderPopoverList.Choice

  /// A page's icon.
  struct Icon: Equatable {
    let image: NSImage?
    let isLoading: Bool
  }

  var id: PinID { pins.first?.pinID ?? "" }

  /// What VoiceOver reads.
  var title: String { titles.joined(separator: ", ") }

  /// What the row's view shows, to tell whether it changed.
  var shown: Shown { Shown(id: id, titles: titles, icons: icons, button: button) }

  struct Shown: Equatable {
    let id: PinID
    let titles: [String]
    let icons: [Icon]
    let button: PinsLogic.RowButton
  }
}

/// The rules of a closed folder's popover, kept apart from its views.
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
    /// Shows an open split, by one of its pages, with the keyboard where it
    /// was last.
    case showSplit(TabID)
    /// Opens a split that isn't open, with the keyboard in this page.
    case openSplitPage(PinID)
  }

  /// Every pinned tab and pinned split of `folder`, at every depth, in the
  /// sidebar's order. `highlighted` is the window's highlighted row, which is
  /// the selected tab, and `tab` gives a pin's open page as last reported.
  static func rows(
    of folder: any ClairFolder, highlighted: TabID, tab: (any ClairPin) -> (any ClairTab)?
  ) -> [FolderPopoverRow] {
    rows(of: folder.items, highlighted: highlighted, tab: tab)
  }

  private static func rows(
    of items: [any ClairPinnedItem], highlighted: TabID, tab: (any ClairPin) -> (any ClairTab)?
  ) -> [FolderPopoverRow] {
    items.flatMap { item -> [FolderPopoverRow] in
      if let pin = item.pin { return [row(of: pin, highlighted: highlighted, tab: tab)] }
      if let split = item.split { return row(of: split, highlighted: highlighted, tab: tab).map { [$0] } ?? [] }
      return item.folder.map { rows(of: $0.items, highlighted: highlighted, tab: tab) } ?? []
    }
  }

  private static func row(
    of pin: any ClairPin, highlighted: TabID, tab: (any ClairPin) -> (any ClairTab)?
  ) -> FolderPopoverRow {
    let button = PinsLogic.rowButton(isSelected: pin.tabID != ClairTabIDNone && pin.tabID == highlighted)
    let page = tab(pin)
    return FolderPopoverRow(
      pins: [pin], icons: [icon(of: pin, tab: page)], titles: [PinsLogic.title(of: pin, tab: page)],
      searchTexts: searchTexts(of: pin, tab: page), button: button,
      buttonAction: button == .closeKeepingPin ? .closeKeepingPin(pin.pinID) : .removePin(pin.pinID),
      choice: .openPin(pin.pinID))
  }

  /// A split's row, whose button is the split's own, for both its pages
  /// (split-view).
  private static func row(
    of split: any ClairPinnedSplit, highlighted: TabID, tab: (any ClairPin) -> (any ClairTab)?
  ) -> FolderPopoverRow? {
    let pins = split.pins
    guard let first = pins.first else { return nil }
    let openTab = pins.first { $0.tabID != ClairTabIDNone }?.tabID
    let isActive = PinsLogic.isSelected(split, highlighted: highlighted)
    let name = split.name.flatMap { $0.isEmpty ? nil : $0 }
    return FolderPopoverRow(
      pins: pins, icons: pins.map { icon(of: $0, tab: tab($0)) },
      titles: name.map { [$0] } ?? pins.map { PinsLogic.title(of: $0, tab: tab($0)) },
      searchTexts: (name.map { [$0] } ?? []) + pins.flatMap { searchTexts(of: $0, tab: tab($0)) },
      button: PinsLogic.rowButton(isSelected: isActive),
      buttonAction: isActive ? openTab.map { .closeSplit($0) } ?? .removePin(first.pinID) : .removePin(first.pinID),
      choice: openTab.map { .showSplit($0) } ?? .openSplitPage(first.pinID))
  }

  private static func icon(of pin: any ClairPin, tab: (any ClairTab)?) -> FolderPopoverRow.Icon {
    FolderPopoverRow.Icon(image: PinsLogic.icon(of: pin, tab: tab), isLoading: tab?.isLoading == true)
  }

  private static func searchTexts(of pin: any ClairPin, tab: (any ClairTab)?) -> [String] {
    var texts = [PinsLogic.title(of: pin, tab: tab), pin.title, pin.url.absoluteString]
    if let name = pin.name, !name.isEmpty { texts.append(name) }
    if let tab {
      texts.append(tab.title)
      texts.append(tab.url?.absoluteString ?? tab.urlText)
    }
    return texts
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
