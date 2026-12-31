// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Where the keyboard goes when a name field in the sidebar ends its edit
/// (sidebar spec, "The keyboard after a rename"): to the page, unless
/// something else has taken it.
@MainActor
@Suite(.serialized)
struct KeyboardAfterRenameTests {
  /// The tests' windows, kept: a field focuses itself in a task that may run
  /// after its test ends.
  private static var windows: [PinWindow] = []

  private let w = PinWindow(suite: "KeyboardAfterRenameTests")
  private let tab: FakeTab

  init() {
    tab = w.browser.addTab(title: "News")
    Self.windows.append(w)
  }

  private var window: NSWindow { w.browser.window }

  /// Lets the views follow the model and the fields take the keyboard, in
  /// tasks on the main actor.
  private func settle(for seconds: TimeInterval = 0.1) async throws {
    window.contentView?.layoutSubtreeIfNeeded()
    try await Task.sleep(for: .seconds(seconds))
    window.contentView?.layoutSubtreeIfNeeded()
  }

  /// Lays out and waits until `done` holds, for at most 5 seconds.
  private func settle(until done: () -> Bool) async throws {
    for _ in 0..<250 {
      window.contentView?.layoutSubtreeIfNeeded()
      if done() { return }
      try await Task.sleep(for: .milliseconds(20))
    }
  }

  private func find<View: NSView>(_ type: View.Type, _ identifier: String) -> View? {
    func find(in view: NSView) -> View? {
      if let match = view as? View, view.accessibilityIdentifier() == identifier { return match }
      return view.subviews.lazy.compactMap(find).first
    }
    return window.contentView.flatMap(find)
  }

  /// How many times the page was asked to take the keyboard.
  private var pageFocuses: Int { w.browser.commands.filter { $0 == "focusPage" }.count }

  /// The field `identifier` once it has the keyboard, which it takes in a
  /// task of its own, and its editor.
  private func editing<Field: NSTextField>(_ type: Field.Type, _ identifier: String) async throws -> (Field, NSTextView) {
    for _ in 0..<100 {
      if let field = find(type, identifier), let editor = field.currentEditor() as? NSTextView {
        #expect(window.firstResponder === editor)
        return (field, editor)
      }
      try await settle(for: 0.02)
    }
    Issue.record("\(identifier) didn't take the keyboard")
    throw CancellationError()
  }

  /// Starts renaming the tab, and returns its field, with the keyboard.
  private func renameTab() async throws -> (RenameField, NSTextView) {
    w.controller.beginRenaming(RowRename(row: .tab(tab.tabID)))
    return try await editing(RenameField.self, "clair.renameField")
  }

  private func renameSpace() async throws -> (NSTextField, NSTextView) {
    w.controller.beginRenamingSpace()
    return try await editing(NSTextField.self, "clair.spaceNameField")
  }

  private func command(_ selector: Selector, in field: NSTextField, _ editor: NSTextView) -> Bool {
    field.delegate?.control?(field, textView: editor, doCommandBy: selector) == true
  }

  @Test(arguments: [#selector(NSResponder.insertNewline(_:)), #selector(NSResponder.cancelOperation(_:))])
  func aTabsRenameEndedFromTheKeyboard(_ key: Selector) async throws {
    let (field, editor) = try await renameTab()
    let before = pageFocuses
    editor.insertText("Fruit", replacementRange: editor.selectedRange)
    #expect(command(key, in: field, editor))
    try await settle()
    #expect(pageFocuses == before + 1)
    #expect(w.model.renaming == nil)
  }

  /// A double-click put a caret where it clicked and selected nothing, where
  /// Rename… selected the name (tab-names spec, "Double-click").
  @Test func aDoubleClickSelectsTheWholeName() async throws {
    try await settle()
    let cell = try #require(find(TabListRowBox.self, "clair.tabRow")?.superview as? TabCell)
    cell.doubleClick(at: NSPoint(x: cell.box.frame.midX, y: cell.box.frame.midY), after: nil)
    let (_, editor) = try await editing(RenameField.self, "clair.renameField")
    #expect(editor.selectedRange == NSRange(location: 0, length: 4))
  }

  /// A click outside, which leaves the keyboard with the window.
  @Test func aTabsRenameEndedByAClickOutside() async throws {
    _ = try await renameTab()
    let before = pageFocuses
    window.makeFirstResponder(nil)
    try await settle()
    #expect(pageFocuses == before + 1)
    #expect(w.model.renaming == nil)
  }

  /// Another field takes the keyboard, as the command bar's does.
  @Test func aTabsRenameEndedByAnotherField() async throws {
    _ = try await renameTab()
    let other = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
    window.contentView?.addSubview(other)
    defer { other.removeFromSuperview() }
    let before = pageFocuses
    window.makeFirstResponder(other)
    try await settle()
    #expect(pageFocuses == before)
    #expect(w.model.renaming == nil)
    #expect((window.firstResponder as? NSTextView)?.delegate === other)
  }

  /// A folder's name, as New Folder gives it, is the same field.
  @Test func aFoldersName() async throws {
    w.controller.newFolder()
    let (field, editor) = try await editing(RenameField.self, "clair.renameField")
    let before = pageFocuses
    #expect(command(#selector(NSResponder.insertNewline(_:)), in: field, editor))
    try await settle()
    #expect(pageFocuses == before + 1)
  }

  @Test(arguments: [#selector(NSResponder.insertNewline(_:)), #selector(NSResponder.cancelOperation(_:))])
  func aSpacesRenameEndedFromTheKeyboard(_ key: Selector) async throws {
    let (field, editor) = try await renameSpace()
    let before = pageFocuses
    #expect(command(key, in: field, editor))
    try await settle()
    #expect(pageFocuses == before + 1)
    #expect(w.model.spaceHeaderEdit == nil)
  }

  @Test func aSpacesRenameEndedByDone() async throws {
    _ = try await renameSpace()
    let done = try #require(find(TextButton.self, "clair.spaceRenameDone"))
    let before = pageFocuses
    done.performClick(nil)
    try await settle()
    #expect(pageFocuses == before + 1)
    #expect(w.model.spaceHeaderEdit == nil)
  }

  /// Tab keeps the name and, with no control to go on to, gives the page the
  /// keyboard.
  @Test func tabFromASpacesName() async throws {
    let (field, editor) = try await renameSpace()
    let before = pageFocuses
    editor.insertText("Research", replacementRange: editor.selectedRange)
    #expect(command(#selector(NSResponder.insertTab(_:)), in: field, editor))
    try await settle()
    #expect(pageFocuses == before + 1)
    #expect(w.model.spaceHeaderEdit == nil)
    #expect(w.model.shownSpace?.name == "Research")
  }

  /// "A click elsewhere" (spaces spec) keeps the name and closes the field;
  /// Esc closes it, and the keyboard leaving it as it goes keeps nothing.
  @Test(arguments: [false, true])
  func aClickOutsideASpacesName(afterEsc: Bool) async throws {
    let (field, editor) = try await renameSpace()
    let name = w.model.shownSpace?.name
    let before = pageFocuses
    editor.insertText("Research", replacementRange: editor.selectedRange)
    if afterEsc { #expect(command(#selector(NSResponder.cancelOperation(_:)), in: field, editor)) }
    window.makeFirstResponder(nil)
    try await settle()
    #expect(pageFocuses == before + 1)
    #expect(w.model.spaceHeaderEdit == nil)
    #expect(w.model.shownSpace?.name == (afterEsc ? name : "Research"))
  }

  /// "Another Space during the edit" (spaces spec): the name goes to the
  /// Space it was typed for.
  @Test func anotherSpaceDuringASpacesRename() async throws {
    let work = try #require(w.host.addSpaces("Work").first)
    let home = w.model.shownSpaceID
    let (_, editor) = try await renameSpace()
    editor.insertText("House", replacementRange: editor.selectedRange)
    w.controller.showSpace(work)
    try await settle()
    #expect(w.model.shownSpaceID == work)
    #expect(w.model.spaces.space(home)?.name == "House")
    #expect(w.model.spaces.space(work)?.name == "Work")
  }

  /// Change Space Icon… during the edit keeps the name, and the end of the
  /// name's field doesn't close the picker.
  @Test func theIconPickerDuringASpacesRename() async throws {
    let (_, editor) = try await renameSpace()
    editor.insertText("Research", replacementRange: editor.selectedRange)
    try #require(find(IconPickerView.self, "clair.spaceIconField")).openPicker = {}
    w.controller.beginChangingSpaceIcon()
    try await settle()
    #expect(w.model.spaceHeaderEdit == .icon)
    #expect(w.model.shownSpace?.name == "Research")
    w.controller.endEditingSpaceHeader()
    try await settle()
  }

  /// tab-icons, "Changing a tab's icon" and "The place of an icon being
  /// chosen": the emoji goes to the tab it was chosen for, whose row keeps the
  /// picker as the list changes, and Return gives the page the keyboard.
  @Test func aTabsIconPicker() async throws {
    let before = pageFocuses
    w.controller.beginChangingIcon(of: .tab(tab.tabID))
    try await settle { window.firstResponder is NSTextView }
    let picker = try #require(find(IconPickerView.self, "clair.tabIconField"))
    let editor = try #require(window.firstResponder as? NSTextView)
    #expect(editor.delegate === picker.input)
    let other = w.browser.addTab(title: "Docs", activate: false)
    try await settle { w.model.tabs.contains { $0.tabID == other.tabID } }
    #expect(find(IconPickerView.self, "clair.tabIconField") === picker)
    #expect(window.firstResponder === editor)
    // Typing changes nothing, and the last emoji stands.
    for text in ["a", "🍎", "🍐"] { editor.insertText(text, replacementRange: editor.selectedRange) }
    try await settle { picker.icon == "🍐" && w.host.tab(tab.tabID)?.customIcon == "🍐" }
    #expect(w.host.tab(tab.tabID)?.customIcon == "🍐")
    #expect(w.host.tab(other.tabID)?.customIcon == nil)
    #expect(find(IconPickerView.self, "clair.tabIconField") === picker)
    #expect(picker.control(picker.input, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    try await settle { pageFocuses > before && find(IconPickerView.self, "clair.tabIconField") == nil }
    #expect(w.model.iconEdit == nil)
    #expect(find(IconPickerView.self, "clair.tabIconField") == nil)
    #expect(pageFocuses == before + 1)
  }

  /// A field outside the sidebar that has the keyboard as the New Space form
  /// is cancelled, as find's may, keeps it.
  @Test func aFieldOutsideTheSidebarKeepsTheKeyboard() async throws {
    w.controller.beginNewSpace()
    // The form's name field takes the keyboard first, in a task of its own.
    _ = try await editing(NSTextField.self, "clair.newSpaceName")
    let other = NSTextField(frame: NSRect(x: 0, y: 0, width: 100, height: 20))
    window.contentView?.addSubview(other)
    defer { other.removeFromSuperview() }
    window.makeFirstResponder(other)
    let before = pageFocuses
    w.controller.cancelNewSpace()
    try await settle()
    #expect(pageFocuses == before)
    #expect((window.firstResponder as? NSTextView)?.delegate === other)
  }

  /// The icon picker closing, and the New Space form cancelled, leave the
  /// keyboard with the window; a Space made opens the command bar instead.
  @Test func theIconPickerAndTheNewSpaceForm() async throws {
    var before = pageFocuses
    w.controller.beginChangingSpaceIcon()
    for _ in 0..<100 where !(window.firstResponder is NSTextView) {
      try await settle(for: 0.02)
    }
    // Esc in the picker's invisible field.
    let picker = try #require(find(IconPickerView.self, "clair.spaceIconField"))
    let editor = try #require(window.firstResponder as? NSTextView)
    let input = try #require(editor.delegate as? NSTextField)
    #expect(picker.control(input, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
    try await settle()
    #expect(pageFocuses == before + 1)
    #expect(w.model.spaceHeaderEdit == nil)
    window.makeFirstResponder(nil)
    before = pageFocuses
    w.controller.beginNewSpace()
    try await settle()
    w.controller.cancelNewSpace()
    try await settle()
    #expect(pageFocuses == before + 1)
    before = pageFocuses
    w.controller.beginNewSpace()
    try await settle()
    w.controller.createSpace(named: "Work", icon: nil, profile: nil)
    try await settle()
    #expect(pageFocuses == before)
  }
}
