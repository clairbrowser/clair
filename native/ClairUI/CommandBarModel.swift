// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// The command bar's state and keyboard handling, on one autocomplete session
/// of Chromium's per opening.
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
  /// What's in the field, without the keyword in keyword mode.
  private(set) var text: String
  /// The suggestions, best first.
  private(set) var suggestions: [any ClairSuggestion] = []
  /// The selected row; the first is selected whenever results change, except
  /// after a deletion.
  private(set) var selection = 0
  /// The search engine in keyword mode, as its name.
  private(set) var keywordName: String?
  /// The search engine's icon in keyword mode, once it has loaded.
  private(set) var keywordIcon: NSImage?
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
  @ObservationIgnored private var session: (any ClairAutocomplete)?
  @ObservationIgnored private let onClose: (Bool) -> Void

  /// Opens a session on `browser`. `onClose` runs once when the bar closes,
  /// with whether something was opened.
  init(
    mode: CommandBarMode, text: String = "", replacesPage: @escaping () -> Bool = { false },
    browser: any ClairBrowser,
    onClose: @escaping (Bool) -> Void
  ) {
    self.mode = mode
    self.replacesPage = replacesPage
    self.text = text
    self.onClose = onClose
    super.init()
    session = browser.startAutocomplete(mode: mode, delegate: self)
    session?.query(text)
  }

  var selectedSuggestion: (any ClairSuggestion)? {
    suggestions.indices.contains(selection) ? suggestions[selection] : nil
  }

  /// The icon that replaces the field's magnifier, as in Arc: the engine's,
  /// in keyword mode or while the selected suggestion offers its search.
  var fieldIcon: NSImage? {
    if keyword != nil {
      return keywordIcon
    }
    guard let suggestion = selectedSuggestion, suggestion.keyword != nil else {
      return nil
    }
    return suggestion.keywordIcon
  }

  /// Whether the selected suggestion offers "Search <engine>" with Tab.
  var offeredKeywordName: String? {
    guard keyword == nil, let suggestion = selectedSuggestion, suggestion.keyword != nil else {
      return nil
    }
    return suggestion.keywordName ?? suggestion.keyword
  }

  // MARK: Typing and keys

  func setText(_ newText: String) {
    guard !isClosed, newText != text else { return }
    isTouched = true
    text = newText
    selectionAfterDeletion = nil
    session?.query(newText)
  }

  /// Up and Down.
  func moveSelection(by delta: Int) {
    guard !suggestions.isEmpty else { return }
    isTouched = true
    selection = min(max(selection + delta, 0), suggestions.count - 1)
  }

  /// Picks a row with the pointer.
  func select(_ index: Int) {
    if suggestions.indices.contains(index) {
      isTouched = true
      selection = index
    }
  }

  /// Return, Shift+Return or Cmd+Return. Returns whether something opened.
  @discardableResult
  func submit(newTab: Bool = false) -> Bool {
    guard !isClosed, let suggestion = selectedSuggestion else {
      return false
    }
    let disposition = Self.disposition(mode: mode, newTab: newTab, replacesPage: replacesPage())
    session?.open(suggestion: suggestion.suggestionID, disposition: disposition)
    close(opened: true)
    return true
  }

  /// Where the page chosen opens, with `newTab` for Shift+Return and
  /// Cmd+Return.
  static func disposition(mode: CommandBarMode, newTab: Bool, replacesPage: Bool) -> OpenDisposition {
    guard mode == .currentTab, !newTab else { return .newForegroundTab }
    return replacesPage ? .replacingCurrentPage : .currentTab
  }

  /// Tab: enters keyword mode for the selected suggestion's engine. Returns
  /// whether it did, so Tab otherwise does what it normally does.
  @discardableResult
  func acceptKeyword() -> Bool {
    guard !isClosed, keyword == nil, let suggestion = selectedSuggestion,
      let offered = suggestion.keyword
    else {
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
    text = rest
    selectionAfterDeletion = nil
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
    // Set first: Chromium sends the shorter list during the call.
    selectionAfterDeletion = index < selection ? selection - 1 : selection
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
    isTouched = true
    keyword = nil
    keywordName = nil
    keywordIcon = nil
    text = typedKeyword
    selectionAfterDeletion = nil
    session?.clearKeyword(text: typedKeyword)
    return true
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
    let suggestions = Array(suggestions.prefix(Self.maxRows))
    if keyword != nil, let icon = session.keywordIcon {
      keywordIcon = icon
    }
    // The same rows with their favicons: the selection stays where it is.
    let onlyIcons = suggestions.map(\.suggestionID) == self.suggestions.map(\.suggestionID)
    self.suggestions = suggestions
    if onlyIcons, selectionAfterDeletion == nil {
      return
    }
    selection = min(selectionAfterDeletion ?? 0, max(suggestions.count - 1, 0))
    selectionAfterDeletion = nil
  }
}
