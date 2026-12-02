// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Observation

/// A rule as ClairUI hands it to `-[ClairHost replaceLinkRules:]`: an immutable
/// copy of a row (add-link-rules design D4). The engine copies its
/// properties in turn.
final class LinkRuleValue: NSObject, ClairLinkRule {
  let match: LinkRuleMatch
  let text: String
  let spaceID: SpaceID

  init(match: LinkRuleMatch, text: String, spaceID: SpaceID) {
    self.match = match
    self.text = text
    self.spaceID = spaceID
  }
}

extension LinkRuleMatch {
  /// The match popup's items, in Dia 1.58.2's order (import-link-rules D7).
  static let menuOrder: [LinkRuleMatch] = [.contains, .prefix, .domain]

  /// The popup's title for it, as Dia's.
  var title: String {
    switch self {
    case .prefix:
      String(
        localized: "URLs starting with", bundle: #bundle,
        comment:
          "Settings › Link Rules, an item of a rule's match menu: the rule matches addresses that start with its text.")
    case .domain:
      String(
        localized: "domains matching", bundle: #bundle,
        comment: "Settings › Link Rules, an item of a rule's match menu: the rule matches a website's domain.")
    default:
      String(
        localized: "URLs containing", bundle: #bundle,
        comment:
          "Settings › Link Rules, an item of a rule's match menu: the rule matches addresses that contain its text.")
    }
  }

  /// The row's field placeholder for it, as Dia's: none for "URLs
  /// containing".
  var placeholder: String? {
    switch self {
    case .prefix: "https://example.com/path"
    case .domain: "example.com"
    default: nil
    }
  }
}

/// The Link Rules dialog's rows and what Done and Cancel do with them
/// (add-link-rules design D5, import-link-rules D7). Edits stay here until
/// Done saves them all. A row's text is rewritten as its option keeps it
/// (`-[ClairHost linkRuleText:forMatch:]`) on choosing an option, on leaving
/// its field and on Done.
@MainActor
@Observable
final class LinkRulesState {
  /// One rule as the dialog shows it, which may still be empty or invalid.
  struct Row: Identifiable, Equatable {
    let id: UUID
    var match: LinkRuleMatch
    var text: String
    var spaceID: SpaceID?
  }

  /// What a row saves as, for telling whether anything changed.
  private struct Saved: Equatable {
    var match: LinkRuleMatch
    var text: String
    var spaceID: SpaceID?
  }

  static let title = String(
    localized: "Link Rules", bundle: #bundle,
    comment: "Title of the Link Rules dialog, which sends links to chosen Spaces.")
  static let addRule = String(
    localized: "Add Rule", bundle: #bundle, comment: "Button in the Link Rules dialog. Adds a rule.")
  static let discardChanges = String(
    localized: "Discard Changes", bundle: #bundle,
    comment: "Button in the Link Rules dialog. Closes it, dropping its changes.")
  static let noRules = String(
    localized: "No link rules yet", bundle: #bundle,
    comment: "What the Link Rules dialog's list shows while it's empty.")
  static let needsTwoSpaces = String(
    localized: "Link rules work with more than one Space. Add another Space to get started.", bundle: #bundle,
    comment: "What the Link Rules dialog shows when there's only one Space.")
  static let invalidText = String(
    localized: "Enter a valid domain or URL.", bundle: #bundle,
    comment: "Error under a link rule whose text isn't a domain or address.")
  static let duplicate = String(
    localized: "Each domain or URL and matching option can only appear once.", bundle: #bundle,
    comment: "Error under a link rule that repeats another.")
  static let noSpace = String(
    localized: "Choose a Space for each rule.", bundle: #bundle, comment: "Error under a link rule without a Space.")
  static let removeLabel = String(
    localized: "Remove Link Rule", bundle: #bundle,
    comment: "Tooltip and VoiceOver label of the button that removes a link rule.")
  static let chooseSpace = String(
    localized: "Choose a Space", bundle: #bundle,
    comment: "What a link rule's Space menu shows before a Space is chosen.")

  @ObservationIgnored private let host: any ClairHost
  /// The Spaces and profiles, kept up to date by the host while the dialog
  /// is open.
  let spaces: SpacesModel
  private(set) var rows: [Row]
  /// The first failing check's message, shown under the list until the next
  /// edit.
  private(set) var error: String?
  /// The row whose field Add Rule focused.
  var focusedRow: Row.ID?
  /// Whether Cancel was pressed with unsaved edits, turning it into Discard
  /// Changes.
  private(set) var isDiscardArmed = false
  /// Return in a row's field: the dialog presses Done.
  @ObservationIgnored var onSubmit: (@MainActor () -> Void)?
  @ObservationIgnored private let original: [Saved]

  init(host: any ClairHost, spaces: SpacesModel) {
    self.host = host
    self.spaces = spaces
    let rows = host.linkRules.map { Row(id: UUID(), match: $0.match, text: $0.text, spaceID: $0.spaceID) }
    self.rows = rows
    original = rows.map { Self.saved($0, host: host) }
  }

  // MARK: Showing

  /// Add Rule needs another Space to send links to.
  var canAddRule: Bool { spaces.spaces.count > 1 }

  /// What the list area shows with no rows.
  var emptyMessage: String? {
    guard rows.isEmpty else { return nil }
    return canAddRule ? Self.noRules : Self.needsTwoSpaces
  }

  /// The row's Space, unless it was deleted while the dialog is open.
  func space(of row: Row) -> (any ClairSpace)? {
    row.spaceID.flatMap { spaces.space($0) }
  }

  /// The Space popup's sections: one per profile, under its name, when
  /// there's more than one profile; otherwise one without a title. Profiles
  /// without Spaces are left out.
  var spaceSections: [(title: String?, spaces: [any ClairSpace])] {
    let profiles = spaces.profiles
    guard profiles.count > 1 else { return [(nil, spaces.spaces)] }
    return profiles.compactMap { profile in
      let own = spaces.spaces.filter { $0.profileID == profile.profileID }
      return own.isEmpty ? nil : (profile.name, own)
    }
  }

  // MARK: Editing

  /// Appends a row matching "URLs containing", with an empty field and the
  /// first Space, and focuses its field.
  func addRule() {
    guard canAddRule, let first = spaces.spaces.first else { return }
    let row = Row(id: UUID(), match: .contains, text: "", spaceID: first.spaceID)
    rows.append(row)
    focusedRow = row.id
    edited()
  }

  func remove(_ id: Row.ID) {
    rows.removeAll { $0.id == id }
    edited()
  }

  /// Choosing an option rewrites the text as that option keeps it. An empty
  /// field stays empty.
  func setMatch(_ match: LinkRuleMatch, of id: Row.ID) {
    change(id) { row in
      row.match = match
      row.text = kept(row.text, match)
    }
  }

  /// Typing: the text as typed, rewritten only once the field is left.
  func setText(_ text: String, of id: Row.ID) {
    change(id) { $0.text = text }
  }

  /// Leaving a row's field (Tab, a click elsewhere, Return) rewrites its text
  /// as its option keeps it.
  func finishEditing(_ id: Row.ID) {
    change(id) { $0.text = kept($0.text, $0.match) }
  }

  /// Every row's text as its option keeps it: a rewrite counts as an edit
  /// only when it changes a text.
  func finishEditing() {
    for row in rows {
      finishEditing(row.id)
    }
  }

  /// `text` as `match` keeps it. An empty or blank field stays as it is.
  private func kept(_ text: String, _ match: LinkRuleMatch) -> String {
    Self.trimmed(text).isEmpty ? text : host.linkRuleText(text, for: match)
  }

  func setSpace(_ spaceID: SpaceID, of id: Row.ID) {
    change(id) { $0.spaceID = spaceID }
  }

  private func change(_ id: Row.ID, _ body: (inout Row) -> Void) {
    guard let index = rows.firstIndex(where: { $0.id == id }) else { return }
    var row = rows[index]
    body(&row)
    guard row != rows[index] else { return }
    rows[index] = row
    edited()
  }

  /// Any edit clears the error line, and Discard Changes turns back into
  /// Cancel once the rows are as they were.
  private func edited() {
    error = nil
    if !hasUnsavedEdits {
      isDiscardArmed = false
    }
  }

  // MARK: Cancel and Done

  /// Whether the rows differ from the rules read when the dialog opened, in
  /// match, text as its option keeps it, Space or order.
  var hasUnsavedEdits: Bool {
    rows.map { Self.saved($0, host: host) } != original
  }

  /// Whether the cancelling button shows as a red "Discard Changes".
  var showsDiscard: Bool {
    isDiscardArmed && hasUnsavedEdits
  }

  /// Cancel or Esc. Returns whether the dialog closes: at once without
  /// edits, otherwise on the second press, the first turning Cancel into
  /// Discard Changes.
  func cancel() -> Bool {
    guard hasUnsavedEdits, !isDiscardArmed else { return true }
    isDiscardArmed = true
    return false
  }

  /// Done's checks, in order, once every row's text is rewritten as its
  /// option keeps it, so a row still being edited saves as it would show:
  /// rows with an empty field are dropped, then every text must be valid for
  /// its option, every row's Space must exist, and no two rows may share a
  /// match and text. Returns the rules to save, in order, or nil with `error`
  /// set to the first failing check's message.
  func validatedRules() -> [LinkRuleValue]? {
    finishEditing()
    let filled = rows.filter { !Self.trimmed($0.text).isEmpty }
    if filled.contains(where: { !host.isValidLinkRuleText(Self.trimmed($0.text), for: $0.match) }) {
      return fail(Self.invalidText)
    }
    if filled.contains(where: { space(of: $0) == nil }) {
      return fail(Self.noSpace)
    }
    var seen = Set<String>()
    for row in filled {
      if !seen.insert("\(row.match.rawValue) \(Self.trimmed(row.text))").inserted {
        return fail(Self.duplicate)
      }
    }
    error = nil
    return filled.compactMap { row in
      row.spaceID.map { LinkRuleValue(match: row.match, text: Self.trimmed(row.text), spaceID: $0) }
    }
  }

  /// Done: saves the rules and returns true, or shows the error and returns
  /// false.
  func save() -> Bool {
    guard let rules = validatedRules() else { return false }
    host.replaceLinkRules(rules)
    return true
  }

  private func fail(_ message: String) -> [LinkRuleValue]? {
    error = message
    return nil
  }

  private static func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func saved(_ row: Row, host: any ClairHost) -> Saved {
    Saved(match: row.match, text: host.linkRuleText(row.text, for: row.match), spaceID: row.spaceID)
  }
}
