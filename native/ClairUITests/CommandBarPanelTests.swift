// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// What each key does in the command bar's field (migrate-window-to-appkit
/// D13, `brief-command-bar-find.md` 4.2).
@MainActor
struct CommandBarKeyTests {
  private func action(
    _ selector: Selector, arrow: Int? = nil, _ modifiers: NSEvent.ModifierFlags = [], isRepeat: Bool = false,
    empty: Bool = false
  ) -> CommandBarKey {
    CommandBarKey.action(for: selector, arrow: arrow, modifiers: modifiers, isRepeat: isRepeat, fieldIsEmpty: empty)
  }

  @Test func arrowsMoveTheSelectionWhateverTheirModifiers() {
    #expect(action(#selector(NSResponder.moveUp(_:)), arrow: -1) == .moveSelection(-1))
    #expect(action(#selector(NSResponder.moveDown(_:)), arrow: 1) == .moveSelection(1))
    #expect(action(#selector(NSResponder.moveDownAndModifySelection(_:)), arrow: 1, .shift) == .moveSelection(1))
    #expect(action(#selector(NSResponder.moveToEndOfParagraph(_:)), arrow: 1, .option) == .moveSelection(1))
    #expect(action(#selector(NSResponder.moveToBeginningOfDocument(_:)), arrow: -1, .command) == .moveSelection(-1))
    // Repeats too, while the key is held.
    #expect(action(#selector(NSResponder.moveDown(_:)), arrow: 1, isRepeat: true) == .moveSelection(1))
  }

  /// Ctrl+N and Ctrl+P aren't arrows: the field editor has them.
  @Test func ctrlNAndPEditTheText() {
    #expect(action(#selector(NSResponder.moveDown(_:)), .control) == .pass)
    #expect(action(#selector(NSResponder.moveUp(_:)), .control) == .pass)
  }

  @Test func tabAcceptsTheKeywordAndShiftTabSelectsTheText() {
    #expect(action(#selector(NSResponder.insertTab(_:))) == .acceptKeyword)
    #expect(action(#selector(NSResponder.insertBacktab(_:)), .shift) == .selectAll)
  }

  @Test func everyReturnButCtrlReturnSubmits() {
    let newline = #selector(NSResponder.insertNewline(_:))
    #expect(action(newline) == .submit(newTab: false))
    #expect(action(newline, .shift) == .submit(newTab: true))
    #expect(action(newline, .command) == .submit(newTab: true))
    #expect(action(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), .option) == .submit(newTab: false))
    // Ctrl+Return does nothing.
    #expect(action(#selector(NSResponder.insertLineBreak(_:)), .control) == .nothing)
    // A held Return submits once.
    #expect(action(newline, isRepeat: true) == .nothing)
  }

  @Test func escCancels() {
    #expect(action(#selector(NSResponder.cancelOperation(_:))) == .cancel)
  }

  @Test func deleteInTheEmptyFieldLeavesKeywordMode() {
    let delete = #selector(NSResponder.deleteBackward(_:))
    #expect(action(delete, empty: true) == .leaveKeywordMode)
    #expect(action(delete, empty: false) == .pass)
    #expect(action(delete, isRepeat: true, empty: true) == .pass)
    #expect(action(delete, .option, empty: true) == .pass)
  }

  @Test func otherCommandsAreTheFieldEditors() {
    #expect(action(#selector(NSResponder.moveLeft(_:))) == .pass)
    #expect(action(#selector(NSResponder.deleteForward(_:))) == .pass)
    #expect(action(#selector(NSResponder.selectAll(_:))) == .pass)
  }

  @Test func twoKeyEquivalents() {
    #expect(CommandBarKey.keyEquivalent(keyCode: 51, modifiers: [.option, .command]) == .deleteSelected)
    #expect(CommandBarKey.keyEquivalent(keyCode: 36, modifiers: .command) == .submit(newTab: true))
    #expect(CommandBarKey.keyEquivalent(keyCode: 76, modifiers: [.command, .numericPad]) == .submit(newTab: true))
    #expect(CommandBarKey.keyEquivalent(keyCode: 51, modifiers: .option) == nil)
    #expect(CommandBarKey.keyEquivalent(keyCode: 51, modifiers: .command) == nil)
    #expect(CommandBarKey.keyEquivalent(keyCode: 36, modifiers: []) == nil)
    #expect(CommandBarKey.keyEquivalent(keyCode: 0, modifiers: [.option, .command]) == nil)
  }

  @Test func theArrowKeys() {
    #expect(CommandBarKey.arrow(keyCode: 126) == -1)
    #expect(CommandBarKey.arrow(keyCode: 125) == 1)
    #expect(CommandBarKey.arrow(keyCode: 123) == nil)
  }
}

/// The command bar's panel in a window on the fake browser (D13).
@MainActor
@Suite(.serialized)
struct CommandBarPanelTests {
  private let browser = FakeBrowser()
  private let controller: BrowserWindowController

  private let suggestions = [
    FakeSuggestion(id: 1, kind: .URL, contents: "example.com", destination: "https://example.com/"),
    FakeSuggestion(
      id: 2, kind: .history, contents: "Example Domain", destination: "https://example.org/", canDelete: true),
    FakeSuggestion(
      id: 3, kind: .search, contents: "wiki", destination: "https://search.example/?q=wiki", keyword: "wiki",
      keywordName: "Wikipedia"),
    FakeSuggestion(
      id: 4, kind: .openTab, contents: "Open", destination: "https://open.example/", hasTabMatch: true),
  ]

  init() {
    browser.addTab(title: "Tab", url: "https://a.example/", at: 0, activate: true)
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces,
      preferences: SidebarPreferences(defaults: UserDefaults(suiteName: "CommandBarPanelTests")!))
    browser.clairWindow = controller
    browser.window.setFrame(NSRect(x: 0, y: 0, width: 1200, height: 900), display: false)
  }

  /// Lets the window's tasks run, such as the one that shows the panel once
  /// the model has a command bar, and lays the window out.
  private func settle() async throws {
    try await Task.sleep(for: .milliseconds(150))
    controller.rootViewController.view.layoutSubtreeIfNeeded()
  }

  private func open(_ mode: CommandBarMode = .newTab) async throws -> CommandBarPanelView {
    controller.showCommandBar(mode: mode)
    try await settle()
    return try #require(controller.overlays.commandBarView)
  }

  private var model: CommandBarModel? { controller.model.commandBar }
  private var session: FakeAutocomplete? { browser.autocomplete }

  private func editor(_ panel: CommandBarPanelView) throws -> NSTextView {
    try #require(panel.field.currentEditor() as? NSTextView)
  }

  private func mouse(_ type: NSEvent.EventType, in view: NSView, at point: NSPoint? = nil) throws -> NSEvent {
    let local = point ?? NSPoint(x: view.bounds.midX, y: view.bounds.midY)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: view.convert(local, to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: browser.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
  }

  private func key(
    _ code: UInt16, _ characters: String, _ modifiers: NSEvent.ModifierFlags, isARepeat: Bool = false
  ) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
        windowNumber: browser.window.windowNumber, context: nil, characters: characters,
        charactersIgnoringModifiers: characters, isARepeat: isARepeat, keyCode: code))
  }

  // MARK: Opening

  /// The field has the keyboard as the panel shows, with the tab's address
  /// all selected, so typing replaces it.
  @Test func theFieldTakesTheKeyboardWithItsTextSelected() async throws {
    let panel = try await open(.currentTab)
    let editor = try editor(panel)
    #expect(browser.window.firstResponder === editor)
    #expect(editor.string == "https://a.example/")
    #expect(editor.selectedRange == NSRange(location: 0, length: (editor.string as NSString).length))
    #expect(panel.field.accessibilityIdentifier() == "clair.commandBarField")
  }

  /// The panel is 64 pt with no rows, then 77 + 50 for each, and keeps its
  /// top as rows come and go (design D18).
  @Test func theHeightFollowsTheRows() async throws {
    let panel = try await open()
    #expect(panel.frame.height == 64)
    let top = panel.frame.minY
    session?.post(suggestions)
    try await settle()
    #expect(panel.frame.height == 277)
    #expect(panel.frame.minY == top)
    session?.post(Array(suggestions.prefix(1)))
    try await settle()
    #expect(panel.frame.height == 127)
    #expect(panel.frame.minY == top)
    #expect(panel.rows.filter { !$0.isHidden }.count == 1)
  }

  // MARK: Keys

  /// Tab writes the rest of the text into the field before it returns, so
  /// what's typed next lands after it; Delete in the empty field puts the
  /// keyword back at once.
  @Test func tabAndDeleteWriteTheFieldAtOnce() async throws {
    let panel = try await open()
    let editor = try editor(panel)
    editor.insertText("wiki Arc", replacementRange: editor.selectedRange)
    session?.post(suggestions)
    try await settle()
    model?.moveSelection(by: 2)
    #expect(panel.control(panel.field, textView: editor, doCommandBy: #selector(NSResponder.insertTab(_:))))
    #expect(editor.string == "Arc")
    #expect(panel.field.text == "Arc")
    #expect(model?.keywordName == "Wikipedia")
    editor.selectAll(nil)
    editor.delete(nil)
    #expect(model?.text == "")
    #expect(panel.control(panel.field, textView: editor, doCommandBy: #selector(NSResponder.deleteBackward(_:))))
    #expect(model?.keywordName == nil)
    #expect(editor.string == "wiki")
    #expect(editor.selectedRange == NSRange(location: 4, length: 0))
  }

  /// Tab with no keyword offered does nothing, and keeps the keyboard.
  @Test func tabWithNoKeywordDoesNothing() async throws {
    let panel = try await open()
    let editor = try editor(panel)
    editor.insertText("exa", replacementRange: editor.selectedRange)
    #expect(panel.control(panel.field, textView: editor, doCommandBy: #selector(NSResponder.insertTab(_:))))
    #expect(editor.string == "exa")
    #expect(browser.window.firstResponder === editor)
  }

  @Test func returnOpensAndEscCloses() async throws {
    let panel = try await open(.currentTab)
    session?.post(suggestions)
    let editor = try editor(panel)
    #expect(panel.control(panel.field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    #expect(session?.opened.first?.suggestionID == 1)
    #expect(session?.opened.first?.disposition == .currentTab)
    #expect(model == nil)
    let again = try await open()
    let esc = #selector(NSResponder.cancelOperation(_:))
    #expect(again.control(again.field, textView: try self.editor(again), doCommandBy: esc))
    #expect(model == nil)
    #expect(browser.commands.last == "focusPage")
  }

  /// Option+Command+Delete deletes the selected row, and is taken even when
  /// the row can't go, so the text is never edited; Command+Return opens in a
  /// new tab; Option+Delete is the field's.
  @Test func theKeyEquivalents() async throws {
    let panel = try await open(.currentTab)
    session?.post(suggestions)
    #expect(panel.performKeyEquivalent(with: try key(51, "\u{7F}", [.option, .command])))
    #expect(session?.deleted == [])
    model?.moveSelection(by: 1)
    #expect(panel.performKeyEquivalent(with: try key(51, "\u{7F}", [.option, .command])))
    #expect(session?.deleted == [2])
    #expect(!panel.performKeyEquivalent(with: try key(51, "\u{7F}", .option)))
    #expect(!panel.performKeyEquivalent(with: try key(0, "a", .command)))
    #expect(panel.performKeyEquivalent(with: try key(36, "\r", .command)))
    #expect(session?.opened.last?.disposition == .newForegroundTab)
    #expect(model == nil)
  }

  /// While an input method composes in the field, both key equivalents are
  /// its, and the text it composes isn't the model's yet.
  @Test func markedTextKeepsTheKeys() async throws {
    let panel = try await open(.currentTab)
    session?.post(suggestions)
    let editor = try editor(panel)
    editor.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange)
    #expect(panel.field.hasMarkedText)
    #expect(!panel.performKeyEquivalent(with: try key(51, "\u{7F}", [.option, .command])))
    #expect(!panel.performKeyEquivalent(with: try key(36, "\r", .command)))
    // A command the input method sends while it composes is its own.
    #expect(!panel.control(panel.field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    #expect(!panel.control(panel.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
    #expect(session?.deleted == [])
    #expect(model != nil)
    #expect(model?.text == "https://a.example/")
    editor.unmarkText()
    #expect(model?.text == "か")
  }

  // MARK: Rows

  @Test func eachRowReadsAsOneElement() async throws {
    let panel = try await open()
    session?.post(suggestions)
    try await settle()
    let rows = panel.rows
    #expect(rows.prefix(4).allSatisfy { $0.accessibilityIdentifier() == "clair.suggestion" })
    #expect(rows[0].accessibilityLabel() == "example.com")
    #expect(rows[1].accessibilityLabel() == "Example Domain, example.org")
    #expect(rows[3].accessibilityLabel() == "Open, open.example, Switch to Tab")
    #expect(rows[0].isAccessibilitySelected())
    #expect(!rows[1].isAccessibilitySelected())
    #expect(rows[0].accessibilityChildren()?.isEmpty == true)
    #expect(rows[0].accessibilityCustomActions() == nil)
    #expect(rows[1].accessibilityCustomActions()?.map(\.name) == ["Delete Suggestion"])
    // The full 50 pt, from the rows' leading edge.
    #expect(panel.convert(rows[1].bounds, from: rows[1]) == CGRect(x: 10, y: 119, width: 744, height: 50))
    model?.moveSelection(by: 1)
    try await settle()
    #expect(rows[1].isAccessibilitySelected())
    #expect(!rows[0].isAccessibilitySelected())
    // VoiceOver's action deletes without opening.
    let action = rows[1].accessibilityCustomActions()?.first
    #expect(action?.handler?() == true)
    #expect(session?.deleted == [2])
    #expect(model != nil)
    // An action got before the row showed another suggestion deletes nothing.
    session?.post(suggestions.map {
      FakeSuggestion(
        id: $0.suggestionID + 10, kind: $0.kind, contents: $0.contents, destination: $0.destination?.absoluteString,
        canDelete: $0.canDelete)
    })
    try await settle()
    #expect(action?.handler?() == false)
    #expect(session?.deleted == [2])
    // Nor one got for a row the results then leave out.
    let held = rows[1].accessibilityCustomActions()?.first
    session?.post(Array(session?.suggestions.prefix(1) ?? []))
    try await settle()
    #expect(rows[1].isHidden)
    #expect(held?.handler?() == false)
    #expect(session?.deleted == [2])
  }

  @Test func aClickOpensItsRow() async throws {
    let panel = try await open(.currentTab)
    session?.post(suggestions)
    try await settle()
    let row = panel.rows[1]
    row.mouseDown(with: try mouse(.leftMouseDown, in: row))
    row.mouseUp(with: try mouse(.leftMouseUp, in: row))
    #expect(session?.opened.first?.suggestionID == 2)
    // A click opens in the current tab whatever its modifiers.
    #expect(session?.opened.first?.disposition == .currentTab)
    #expect(model == nil)
  }

  /// A press whose row shows another suggestion by its release opens
  /// nothing: results changed under the pointer.
  @Test func aPressOnARowThatChangedOpensNothing() async throws {
    let panel = try await open()
    session?.post(suggestions)
    try await settle()
    let row = panel.rows[1]
    row.mouseDown(with: try mouse(.leftMouseDown, in: row))
    session?.post(suggestions.map {
      FakeSuggestion(id: $0.suggestionID + 10, kind: $0.kind, contents: $0.contents)
    })
    try await settle()
    row.mouseUp(with: try mouse(.leftMouseUp, in: row))
    #expect(session?.opened.isEmpty == true)
    #expect(model != nil)
  }

  /// Hover tints a row and leaves the selection; the × shows only on a
  /// hovered row that can be deleted, and deletes without opening.
  @Test func hoverAndTheDeleteButton() async throws {
    let panel = try await open()
    session?.post(suggestions)
    try await settle()
    let deletable = panel.rows[1], other = panel.rows[0]
    for row in [deletable, other] {
      #expect(row.deleteButton.isHidden)
    }
    other.hover.mouseEntered(with: try enterExit(.mouseEntered))
    #expect(other.hover.isHovered)
    #expect(other.deleteButton.isHidden)
    deletable.hover.mouseEntered(with: try enterExit(.mouseEntered))
    deletable.layoutSubtreeIfNeeded()
    #expect(!deletable.deleteButton.isHidden)
    #expect(model?.selection == 0)
    // Its 24 pt, 15 pt inside the row's end.
    let button = deletable.deleteButton
    #expect(deletable.convert(button.bounds, from: button) == CGRect(x: 744 - 15 - 24, y: 13, width: 24, height: 24))
    #expect(!button.isAccessibilityElement())
    // A view's hit test takes a point in its superview's coordinates: the
    // rows' column's.
    let column = try #require(deletable.superview)
    let centre = column.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), from: button)
    #expect(deletable.hitTest(centre) === button)
    button.mouseDown(with: try mouse(.leftMouseDown, in: button))
    button.mouseUp(with: try mouse(.leftMouseUp, in: button))
    #expect(session?.deleted == [2])
    #expect(session?.opened.isEmpty == true)
    #expect(model != nil)
  }

  /// A press on the × whose row shows another deletable suggestion by its
  /// release deletes nothing, as a row's click opens nothing then.
  @Test func aPressOnAnXWhoseRowChangedDeletesNothing() async throws {
    let panel = try await open()
    session?.post(suggestions)
    try await settle()
    let row = panel.rows[1]
    row.hover.mouseEntered(with: try enterExit(.mouseEntered))
    row.layoutSubtreeIfNeeded()
    let button = row.deleteButton
    #expect(!button.isHidden)
    button.mouseDown(with: try mouse(.leftMouseDown, in: button))
    session?.post(suggestions.map {
      FakeSuggestion(
        id: $0.suggestionID + 10, kind: $0.kind, contents: $0.contents, destination: $0.destination?.absoluteString,
        canDelete: $0.canDelete)
    })
    try await settle()
    button.mouseUp(with: try mouse(.leftMouseUp, in: button))
    #expect(session?.deleted == [])
    // The same suggestion, its icon come since, still goes.
    button.mouseDown(with: try mouse(.leftMouseDown, in: button))
    let withIcon = FakeSuggestion(
      id: 12, kind: .history, contents: "Example Domain", destination: "https://example.org/", canDelete: true)
    withIcon.icon = NSImage(size: NSSize(width: 16, height: 16))
    let others = session?.suggestions ?? []
    session?.post([others[0], withIcon] + Array(others.dropFirst(2)))
    try await settle()
    button.mouseUp(with: try mouse(.leftMouseUp, in: button))
    #expect(session?.deleted == [12])
  }

  private func enterExit(_ type: NSEvent.EventType) throws -> NSEvent {
    try #require(
      NSEvent.enterExitEvent(
        with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: browser.window.windowNumber,
        context: nil, eventNumber: 0, trackingNumber: 0, userData: nil))
  }

  @Test func keywordModeShowsTheChipAndTheHintOffersIt() async throws {
    let panel = try await open()
    let editor = try editor(panel)
    editor.insertText("wiki", replacementRange: editor.selectedRange)
    session?.post(suggestions)
    model?.moveSelection(by: 2)
    try await settle()
    let hint = try #require(panel.subviewsOfType(NSView.self).first { $0.accessibilityValue() as? String == "Search Wikipedia, Tab" })
    #expect(!hint.isHidden)
    // The hint 20 pt from the end, the field's frame 2 pt into the 12 before
    // it.
    let frame = { (view: NSView) in panel.convert(view.bounds, from: view) }
    #expect(frame(hint).maxX == 744)
    #expect(frame(panel.field).maxX == frame(hint).minX - 12 + 2)
    _ = panel.control(panel.field, textView: editor, doCommandBy: #selector(NSResponder.insertTab(_:)))
    try await settle()
    #expect(hint.isHidden)
    let chip = try #require(panel.subviewsOfType(NSView.self).first { $0.accessibilityIdentifier() == "clair.commandBarKeyword" })
    #expect(!chip.isHidden)
    #expect(chip.accessibilityValue() as? String == "Wikipedia")
    // After the 18 pt icon, 20 pt from the start, and 12 pt before the field.
    #expect(frame(chip).minX == 50)
    #expect(frame(panel.field).minX == frame(chip).maxX + 12 - 2)
    #expect(panel.field.placeholderString == "Search…")
  }
}
