// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// Where a Return, by its modifier keys, or a click opens the selected row.
enum CommandBarTarget: Equatable {
  /// Return and a click: where the bar was opened to load a page.
  case usual
  /// Shift+Return: a new tab, in front.
  case newTab
  /// Command+Return: a new tab behind the page, the bar staying open.
  case backgroundTab
  /// Option+Return: a split beside the tab the window shows.
  case split
}

/// Whether Option+Return can split the page the window shows.
enum CommandBarSplitRoom {
  /// No page to split: no tab, or a new tab page. Option+Return is Return.
  case noPage
  case room
  /// The page is split already.
  case full
}

/// The icon before the command bar's text.
enum CommandBarFieldIcon: Equatable {
  case symbol(String)
  case image(NSImage)

  static let search = CommandBarFieldIcon.symbol("magnifyingglass")
  static let page = CommandBarFieldIcon.symbol("globe")
}

/// The command bar's state and keyboard handling, on one autocomplete session
/// of Chromium's per opening; and the developer bar's while its URL is edited
/// (`addressBar`), whose suggestions are Chromium's alone.
@Observable
final class CommandBarModel: NSObject, ClairAutocompleteDelegate {
  /// The most rows the bar lists, as Arc does: the empty query's open tabs
  /// and most visited sites together, and a query's results. The panel never
  /// scrolls.
  static let maxRows = 5

  /// Why it's open.
  let mode: CommandBarMode
  /// Whether the page chosen takes the place of the active tab's in its
  /// history: on a split's new pane, which Back would return to its new tab
  /// page. Asked as the page is chosen.
  @ObservationIgnored let replacesPage: () -> Bool
  /// What the user typed, or the bar opened with, without the keyword in
  /// keyword mode.
  private(set) var text: String
  /// What the bar opened with: the page's address for Cmd+L.
  @ObservationIgnored private let openingText: String
  /// The icon of the page the bar opened on for Cmd+L.
  @ObservationIgnored private let pageIcon: NSImage?
  /// The suggestions, best first.
  private(set) var suggestions: [any ClairSuggestion] = []
  /// The selected row, which Return opens. The first is selected whenever
  /// results change, but for a row the pointer picked that's still listed, and
  /// after a deletion.
  private(set) var selection = 0
  /// The row the arrow keys moved to, as its suggestion's ID, whose text and
  /// icon the field shows; nil on the first row, which stands for what was
  /// typed.
  private var arrowedID: Int?
  /// The search engine in keyword mode, as its name.
  private(set) var keywordName: String?
  /// The search engine's icon in keyword mode, once it has loaded, which
  /// gives its search a colour.
  private(set) var keywordIcon: NSImage?
  /// A search with that engine, which says what site it searches.
  private var keywordSearchURL: URL?
  /// Set once the bar closed; it does nothing more.
  private(set) var isClosed = false
  /// Set once the user typed, moved the selection or deleted a suggestion:
  /// a launch no longer closes the bar to show a tab restored after it.
  @ObservationIgnored private(set) var isTouched = false

  @ObservationIgnored private var keyword: String?
  /// What Tab took out of the field for the keyword, as the user typed it:
  /// "wiki" when that only starts "wikipedia.org".
  @ObservationIgnored private var typedKeyword = ""
  /// The row to select on the update after a deletion, instead of the first.
  @ObservationIgnored private var selectionAfterDeletion: Int?
  /// Whether the arrow keys moved through the list since the text last
  /// changed: the list then holds still, and only rows that are gone leave.
  @ObservationIgnored private var isHeld = false
  /// Whether the pointer picked the selected row.
  @ObservationIgnored private var isPickedByPointer = false
  @ObservationIgnored private var session: (any ClairAutocomplete)?
  /// Whether Option+Return can split the page. Asked as a row is chosen.
  @ObservationIgnored private let splitRoom: () -> CommandBarSplitRoom
  /// Option+Return closed the bar and opened nothing: the page is split
  /// already.
  @ObservationIgnored private let onSplitFull: () -> Void
  @ObservationIgnored private let onClose: (Bool) -> Void

  /// Opens a session on `browser`. `onClose` runs once when the bar closes,
  /// with whether something was opened.
  init(
    mode: CommandBarMode, text: String = "", pageIcon: NSImage? = nil,
    replacesPage: @escaping () -> Bool = { false }, splitRoom: @escaping () -> CommandBarSplitRoom = { .noPage },
    browser: any ClairBrowser,
    onSplitFull: @escaping () -> Void = {},
    onClose: @escaping (Bool) -> Void
  ) {
    self.mode = mode
    self.pageIcon = pageIcon
    self.replacesPage = replacesPage
    self.splitRoom = splitRoom
    self.text = text
    openingText = text
    self.onSplitFull = onSplitFull
    self.onClose = onClose
    super.init()
    session = browser.startAutocomplete(mode: mode, delegate: self)
    session?.query(text)
  }

  var selectedSuggestion: (any ClairSuggestion)? {
    suggestions.indices.contains(selection) ? suggestions[selection] : nil
  }

  private var arrowedSuggestion: (any ClairSuggestion)? {
    arrowedID.flatMap { id in suggestions.first { $0.suggestionID == id } }
  }

  /// What the field shows: the address or the query of the row the arrow keys
  /// are on, or what was typed.
  var fieldText: String { arrowedSuggestion?.fieldText ?? text }

  /// The icon before the field, which says what Return opens: the icon of the
  /// row the arrow keys are on, else the first row's, or a globe for an address
  /// without one and a magnifier for a search. While the text is what the bar
  /// opened with, Cmd+L shows the page's own.
  var fieldIcon: CommandBarFieldIcon {
    if keyword != nil { return .search }
    if arrowedID == nil, text == openingText {
      guard mode == .currentTab, !openingText.isEmpty else { return .search }
      return pageIcon.map { .image($0) } ?? .page
    }
    guard let row = arrowedSuggestion ?? suggestions.first, row.kind != .search else { return .search }
    return row.icon.map { .image($0) } ?? .page
  }

  /// The row whose engine Tab searches: the first, unless the arrow keys are
  /// on another.
  private var offeringSuggestion: (any ClairSuggestion)? {
    guard keyword == nil, arrowedID == nil, let suggestion = suggestions.first, suggestion.keyword != nil else {
      return nil
    }
    return suggestion
  }

  /// The engine "Search <engine>" offers with Tab, if any.
  var offeredKeywordName: String? {
    offeringSuggestion.flatMap { $0.keywordName ?? $0.keyword }
  }

  /// The colour of the site search under way.
  var siteSearchColor: NSColor? {
    keywordName == nil ? nil : SiteSearchColor.color(searchURL: keywordSearchURL, icon: keywordIcon)
  }

  // MARK: Typing and keys

  func setText(_ newText: String) {
    guard !isClosed, newText != text || arrowedID != nil else { return }
    isTouched = true
    startAfresh(with: newText)
    session?.query(newText)
  }

  /// New text, whose results are listed as they come, the first selected.
  private func startAfresh(with newText: String) {
    text = newText
    selection = 0
    arrowedID = nil
    isHeld = false
    isPickedByPointer = false
    selectionAfterDeletion = nil
  }

  /// Up and Down, from either end of the list to the other.
  func moveSelection(by delta: Int) {
    guard !isClosed, !suggestions.isEmpty else { return }
    isTouched = true
    isPickedByPointer = false
    if !isHeld {
      isHeld = true
      session?.holdSuggestions()
    }
    let count = suggestions.count
    selection = ((selection + delta) % count + count) % count
    arrowedID = selection == 0 ? nil : suggestions[selection].suggestionID
  }

  /// Selects the row the pointer moved over. The field keeps what it shows. The
  /// bar isn't touched by it: a pointer that crosses the bar a launch opened
  /// mustn't keep the last tab from showing.
  func hover(_ index: Int) {
    guard !isClosed, suggestions.indices.contains(index), index != selection else { return }
    isPickedByPointer = true
    selection = index
  }

  /// Picks a row with a click.
  func select(_ index: Int) {
    if suggestions.indices.contains(index) {
      isTouched = true
      selection = index
    }
  }

  /// Return, with or without modifier keys. The bar closes, but for a
  /// background tab. Returns whether something opened.
  @discardableResult
  func submit(_ target: CommandBarTarget = .usual) -> Bool {
    guard !isClosed, let suggestion = selectedSuggestion else {
      return false
    }
    let room = target == .split ? splitRoom() : .noPage
    if room == .full {
      close(opened: false)
      onSplitFull()
      return false
    }
    let disposition = Self.disposition(mode: mode, target: target, replacesPage: replacesPage(), splitRoom: room)
    isTouched = true
    session?.open(suggestion: suggestion.suggestionID, disposition: disposition)
    if disposition != .newBackgroundTab { close(opened: true) }
    return true
  }

  /// Where the page chosen opens.
  static func disposition(
    mode: CommandBarMode, target: CommandBarTarget, replacesPage: Bool, splitRoom: CommandBarSplitRoom = .noPage
  ) -> OpenDisposition {
    switch target {
    case .newTab: return .newForegroundTab
    case .backgroundTab: return .newBackgroundTab
    case .split where splitRoom == .room: return .split
    case .usual, .split:
      guard mode != .newTab else { return .newForegroundTab }
      return replacesPage ? .replacingCurrentPage : .currentTab
    }
  }

  /// Tab: enters keyword mode for the engine offered. Returns whether it did,
  /// so Tab otherwise does what it normally does.
  @discardableResult
  func acceptKeyword() -> Bool {
    guard !isClosed, let suggestion = offeringSuggestion, let offered = suggestion.keyword else {
      return false
    }
    // The rest of the query, after the keyword, searches that engine. Text
    // that only starts the keyword leaves nothing to search.
    var rest = text
    typedKeyword = offered
    if text.lowercased().hasPrefix(offered.lowercased()) {
      typedKeyword = String(text.prefix(offered.count))
      rest = String(text.dropFirst(offered.count))
    } else if !text.isEmpty, offered.lowercased().hasPrefix(text.lowercased()) {
      typedKeyword = text
      rest = ""
    }
    rest = rest.trimmingCharacters(in: .whitespaces)
    isTouched = true
    keyword = offered
    keywordName = suggestion.keywordName ?? offered
    keywordIcon = suggestion.keywordIcon
    keywordSearchURL = suggestion.keywordSearchURL
    startAfresh(with: rest)
    session?.acceptKeyword(ofSuggestion: suggestion.suggestionID, text: rest)
    return true
  }

  /// The ×: deletes a suggestion wherever Chromium keeps it, such as history.
  /// The selected row stays selected, or, if it's the one deleted, the row
  /// that takes its place. Returns whether it asked to.
  @discardableResult
  func delete(_ suggestion: any ClairSuggestion) -> Bool {
    guard !isClosed, suggestion.canDelete,
      let index = suggestions.firstIndex(where: { $0.suggestionID == suggestion.suggestionID })
    else {
      return false
    }
    isTouched = true
    // Set first: Chromium sends the shorter list during the call. A list held
    // still keeps its rows' IDs, and needs no telling.
    if !isHeld { selectionAfterDeletion = index < selection ? selection - 1 : selection }
    session?.delete(suggestion: suggestion.suggestionID)
    return true
  }

  /// Option+Command+Delete: deletes the selected suggestion if it can be.
  @discardableResult
  func deleteSelected() -> Bool {
    guard let suggestion = selectedSuggestion else { return false }
    return delete(suggestion)
  }

  /// Delete with an empty field: leaves keyword mode, putting back what was
  /// typed for the keyword. Returns whether it did.
  @discardableResult
  func deleteBackwardInEmptyField() -> Bool {
    guard !isClosed, keyword != nil, text.isEmpty else {
      return false
    }
    leaveKeywordMode(with: typedKeyword)
    return true
  }

  /// Esc in keyword mode: leaves it, back to how the bar opened. Returns
  /// whether it did, so Esc otherwise closes the bar.
  @discardableResult
  func escapeKeywordMode() -> Bool {
    guard !isClosed, keyword != nil else { return false }
    leaveKeywordMode(with: openingText)
    return true
  }

  private func leaveKeywordMode(with newText: String) {
    isTouched = true
    keyword = nil
    keywordName = nil
    keywordIcon = nil
    keywordSearchURL = nil
    startAfresh(with: newText)
    session?.clearKeyword(text: newText)
  }

  /// Esc, or a click outside.
  func cancel() {
    close(opened: false)
  }

  private func close(opened: Bool) {
    guard !isClosed else { return }
    isClosed = true
    session?.stop()
    session = nil
    onClose(opened)
  }

  // MARK: ClairAutocompleteDelegate

  func autocomplete(_ session: any ClairAutocomplete, didUpdate suggestions: [any ClairSuggestion], finished: Bool) {
    guard !isClosed else { return }
    if keyword != nil, let icon = session.keywordIcon {
      keywordIcon = icon
    }
    if isHeld { return updateHeldRows(from: suggestions) }
    let suggestions = Array(suggestions.prefix(Self.maxRows))
    let picked = isPickedByPointer ? selectedSuggestion : nil
    // The same rows with their favicons: the selection stays where it is.
    let onlyIcons = suggestions.map(\.suggestionID) == self.suggestions.map(\.suggestionID)
    self.suggestions = suggestions
    if onlyIcons, selectionAfterDeletion == nil {
      return
    }
    let pickedRow = picked.flatMap { picked in suggestions.firstIndex { Self.isSameRow($0, picked) } }
    if selectionAfterDeletion == nil, pickedRow == nil { isPickedByPointer = false }
    selection = min(selectionAfterDeletion ?? pickedRow ?? 0, max(suggestions.count - 1, 0))
    selectionAfterDeletion = nil
  }

  /// Whether two suggestions of different updates, whose IDs differ, are the
  /// same row.
  private static func isSameRow(_ a: any ClairSuggestion, _ b: any ClairSuggestion) -> Bool {
    a.kind == b.kind && a.contents == b.contents && a.destination == b.destination
  }

  /// The rows the arrow keys hold still: each stays where it is, with its icon
  /// if one came, unless it's gone from `latest`. The selected row stays
  /// selected, or the one that takes its place is.
  private func updateHeldRows(from latest: [any ClairSuggestion]) {
    let byID = Dictionary(latest.map { ($0.suggestionID, $0) }, uniquingKeysWith: { first, _ in first })
    let rows = suggestions
    let selectedID = selectedSuggestion?.suggestionID
    let kept = rows.compactMap { byID[$0.suggestionID] }
    suggestions = kept
    let place = rows.prefix(selection).count { byID[$0.suggestionID] != nil }
    selection = min(place, max(kept.count - 1, 0))
    // The field follows the arrow keys' row, or the one in its place. The first
    // row stands for what was typed, however it got there.
    if let arrowedID, byID[arrowedID] == nil {
      self.arrowedID = arrowedID == selectedID && !kept.isEmpty ? kept[selection].suggestionID : nil
    }
    if arrowedID == kept.first?.suggestionID { arrowedID = nil }
  }
}
