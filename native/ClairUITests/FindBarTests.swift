// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// What each key does in the find field (migrate-window-to-appkit D13, as
/// measured on `main`).
@MainActor
struct FindKeyTests {
  @Test func returnFindsAndEscCloses() {
    let newline = #selector(NSResponder.insertNewline(_:))
    #expect(FindKey.action(for: newline, modifiers: [], isRepeat: false) == .find(forward: true))
    #expect(FindKey.action(for: newline, modifiers: .shift, isRepeat: false) == .find(forward: false))
    #expect(FindKey.action(for: newline, modifiers: [], isRepeat: true) == .nothing)
    #expect(FindKey.action(for: #selector(NSResponder.cancelOperation(_:)), modifiers: [], isRepeat: false) == .close)
  }

  @Test func tabAndShiftTabSelectTheText() {
    #expect(FindKey.action(for: #selector(NSResponder.insertTab(_:)), modifiers: [], isRepeat: false) == .selectAll)
    #expect(
      FindKey.action(for: #selector(NSResponder.insertBacktab(_:)), modifiers: .shift, isRepeat: false) == .selectAll)
    #expect(FindKey.action(for: #selector(NSResponder.moveLeft(_:)), modifiers: [], isRepeat: false) == .pass)
  }
}

/// The find field's view (D13, D14).
@MainActor
@Suite(.serialized)
struct FindBarTests {
  private let model = BrowserWindowModel(profileKind: .regular, sidebar: SidebarState(), browserID: 1)
  private let log = OverlayActionLog()
  private let window: NSWindow = {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 800, height: 200), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    return window
  }()
  /// Stands in for the page, which had the keyboard.
  private let page = PageStandIn(frame: NSRect(x: 0, y: 100, width: 100, height: 50))

  private func open(_ text: String = "") throws -> FindBarView {
    model.find = FindState(text: text)
    let bar = FindBarView(text: text, model: model, actions: log)
    let size = bar.size(maxWidth: 780)
    bar.frame = CGRect(origin: CGPoint(x: 10, y: 10), size: size)
    window.contentView?.addSubview(page)
    window.contentView?.addSubview(bar)
    bar.layoutSubtreeIfNeeded()
    return bar
  }

  private func editor(_ bar: FindBarView) throws -> NSTextView {
    try #require(bar.field.currentEditor() as? NSTextView)
  }

  /// SwiftUI's bar on `main`: its padding, its symbols' rooms, the 180 pt
  /// field and the result's 44 pt, 6 pt apart: 10 + 15.5 + 6 + 180 + 6 + 44 +
  /// 6 + 14.5 + 6 + 14.5 + 6 + 13.5 + 10 = 332 on macOS 27.2, as measured
  /// from its accessibility frames. The symbols' rooms vary between macOS
  /// versions, as the hosted runners' show.
  @Test func itsWidthGrowsWithALongResult() {
    let symbols = ["magnifyingglass", "chevron.up", "chevron.down", "xmark"].map(FindBarView.symbolWidth)
    let fixed: CGFloat = 10 + 6 + 180 + 6 + 44 + 6 * 3 + 10
    let base = fixed + symbols.reduce(0, +)
    #expect(FindBarView.size(resultText: "", maxWidth: 1000) == CGSize(width: base, height: 36))
    #expect(FindBarView.size(resultText: "1 of 3", maxWidth: 1000).width == base)
    let long = FindBarView.size(resultText: "123 of 4567", maxWidth: 1000).width
    #expect(long > base)
    #expect(long == base - 44 + TextSize.of("123 of 4567", font: FindBarView.Metrics.resultFont).width)
    #expect(FindBarView.size(resultText: "", maxWidth: 200).width == 200)
  }

  @Test func theFieldGivesUpItsWidthInANarrowPane() throws {
    let bar = try open()
    let full = bar.frame.width
    bar.frame.size.width = full - 32
    bar.layoutSubtreeIfNeeded()
    // 32 pt too narrow: the field is 148 pt, its frame 2 pt wider each side.
    #expect(bar.field.frame.width == 152)
    #expect(bar.closeButton.frame.maxX == full - 32 - 10)
  }

  /// Opening with a text searches it once, as `main`'s did as it appeared;
  /// opening empty searches nothing.
  @Test func openingWithATextSearchesItOnce() throws {
    _ = try open("clair")
    #expect(log.calls == ["find clair true"])
    let empty = FindBarView(text: "", model: model, actions: log)
    window.contentView?.addSubview(empty)
    #expect(log.calls == ["find clair true"])
  }

  @Test func typingFindsAndReturnStepsAndEscCloses() throws {
    let bar = try open()
    bar.show(nil, takesKeyboard: true)
    let editor = try editor(bar)
    editor.insertText("cl", replacementRange: editor.selectedRange)
    editor.insertText("air", replacementRange: editor.selectedRange)
    #expect(log.calls == ["find cl true", "find clair true"])
    #expect(bar.control(bar.field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
    #expect(log.calls.last == "find clair true")
    #expect(bar.control(bar.field, textView: editor, doCommandBy: #selector(NSResponder.insertTab(_:))))
    #expect(editor.selectedRange == NSRange(location: 0, length: 5))
    #expect(bar.control(bar.field, textView: editor, doCommandBy: #selector(NSResponder.cancelOperation(_:))))
    #expect(log.calls.last == "closeFind")
  }

  /// While an input method composes, nothing is searched until it commits.
  @Test func markedTextIsntSearched() throws {
    let bar = try open()
    bar.show(nil, takesKeyboard: true)
    let editor = try editor(bar)
    editor.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange)
    #expect(log.calls.isEmpty)
    #expect(!bar.nextButton.isEnabled)
    editor.unmarkText()
    #expect(log.calls == ["find か true"])
    // The buttons search what's committed, and are enabled by it.
    editor.setMarkedText("な", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange)
    bar.nextButton.onClick()
    #expect(log.calls.last == "find か true")
    #expect(bar.nextButton.isEnabled)
  }

  @Test func theButtons() throws {
    let bar = try open()
    #expect(!bar.previousButton.isEnabled)
    #expect(!bar.nextButton.isEnabled)
    #expect(bar.closeButton.isEnabled)
    bar.show(nil, takesKeyboard: true)
    let editor = try editor(bar)
    editor.insertText("a", replacementRange: editor.selectedRange)
    #expect(bar.previousButton.isEnabled)
    #expect(bar.nextButton.isEnabled)
    bar.previousButton.onClick()
    #expect(log.calls.last == "find a false")
    bar.nextButton.onClick()
    #expect(log.calls.last == "find a true")
    bar.closeButton.onClick()
    #expect(log.calls.last == "closeFind")
    // Only the field takes the keyboard.
    #expect(!bar.previousButton.acceptsFirstResponder)
    #expect(
      [bar.previousButton, bar.nextButton, bar.closeButton].map { $0.accessibilityIdentifier() }
        == ["chevron.up", "chevron.down", "xmark"])
    #expect(
      [bar.previousButton, bar.nextButton, bar.closeButton].map { $0.accessibilityLabel() }
        == ["Previous match", "Next match", "Close"])
  }

  @Test func theResultReadsAsAStaticTextOnceItHasOne() async throws {
    let bar = try open()
    #expect(!bar.result.isAccessibilityElement())
    model.find = FindState(text: "clair", result: FindResult(activeMatch: 2, matchCount: 3, finished: true))
    for _ in 0..<50 where bar.result.text.isEmpty {
      try await Task.sleep(for: .milliseconds(10))
    }
    #expect(bar.result.text == "2 of 3")
    #expect(bar.result.isAccessibilityElement())
    #expect(bar.result.accessibilityIdentifier() == "clair.findResult")
    #expect(bar.result.accessibilityValue() as? String == "2 of 3")
  }

  /// A focus request, Cmd+F with the field open, makes the field first
  /// responder with all its text selected, from the page and while the field
  /// is being edited, and keeps what the user typed (D14).
  @Test func aFocusRequestSelectsAllTheText() throws {
    let bar = try open("clair")
    window.makeFirstResponder(page)
    bar.show(nil, takesKeyboard: true)
    var editor = try editor(bar)
    #expect(window.firstResponder === editor)
    #expect(editor.string == "clair")
    #expect(editor.selectedRange == NSRange(location: 0, length: 5))
    // Typed, with the caret in the middle.
    editor.insertText("arc", replacementRange: editor.selectedRange)
    editor.selectedRange = NSRange(location: 1, length: 0)
    bar.show(nil, takesKeyboard: true)
    editor = try self.editor(bar)
    #expect(window.firstResponder === editor)
    #expect(editor.string == "arc")
    #expect(editor.selectedRange == NSRange(location: 0, length: 3))
    // Back from the page.
    window.makeFirstResponder(page)
    bar.show(nil, takesKeyboard: true)
    editor = try self.editor(bar)
    #expect(editor.string == "arc")
    #expect(editor.selectedRange == NSRange(location: 0, length: 3))
  }

  /// Without a focus request, the keyboard stays where it is.
  @Test func showingWithoutTheKeyboardLeavesIt() throws {
    let bar = try open("clair")
    window.makeFirstResponder(page)
    bar.show(nil, takesKeyboard: false)
    #expect(window.firstResponder === page)
  }

  /// A text the engine gives an open field replaces its text, all selected,
  /// and isn't searched (D14): from the page, and while the field is edited.
  @Test func aTextFromTheEngineReplacesTheFieldsText() throws {
    let bar = try open("clair")
    log.calls.removeAll()
    window.makeFirstResponder(page)
    #expect(bar.show("Counter", takesKeyboard: false))
    #expect(window.firstResponder === page)
    #expect(bar.field.stringValue == "Counter")
    bar.show(nil, takesKeyboard: true)
    var editor = try editor(bar)
    #expect(editor.selectedRange == NSRange(location: 0, length: 7))
    editor.selectedRange = NSRange(location: 1, length: 0)
    #expect(bar.show("needle", takesKeyboard: false))
    editor = try self.editor(bar)
    #expect(window.firstResponder === editor)
    #expect(editor.string == "needle")
    #expect(editor.selectedRange == NSRange(location: 0, length: 6))
    #expect(log.calls.isEmpty)
    // The buttons search it.
    bar.nextButton.onClick()
    #expect(log.calls == ["find needle true"])
  }

  /// The same text changes nothing, not even the selection.
  @Test func theSameTextChangesNothing() throws {
    let bar = try open("clair")
    log.calls.removeAll()
    bar.show(nil, takesKeyboard: true)
    let editor = try editor(bar)
    editor.selectedRange = NSRange(location: 2, length: 0)
    #expect(bar.show("clair", takesKeyboard: false))
    #expect(editor.selectedRange == NSRange(location: 2, length: 0))
    #expect(log.calls.isEmpty)
  }

  /// What an input method is composing is left alone.
  @Test func aTextFromTheEngineLeavesMarkedTextAlone() throws {
    let bar = try open()
    bar.show(nil, takesKeyboard: true)
    let editor = try editor(bar)
    editor.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0), replacementRange: editor.selectedRange)
    #expect(!bar.show("clair", takesKeyboard: false))
    #expect(editor.string == "か")
    #expect(editor.hasMarkedText())
    #expect(log.calls.isEmpty)
  }

  /// Whether the field has the keyboard, which the engine asks as the tab is
  /// left (D14).
  @Test func itSaysWhetherTheFieldHasTheKeyboard() throws {
    let bar = try open("clair")
    window.makeFirstResponder(page)
    #expect(!bar.hasKeyboard)
    bar.show(nil, takesKeyboard: true)
    #expect(bar.hasKeyboard)
    window.makeFirstResponder(page)
    #expect(!bar.hasKeyboard)
  }
}

/// What the engine tells the window about find, through the controller
/// (migrate-window-to-appkit D14, browser-window spec).
@MainActor
@Suite(.serialized)
struct FindFromTheEngineTests {
  private let browser = FakeBrowser()
  private let controller: BrowserWindowController
  /// Stands in for the page, which had the keyboard.
  private let page = PageStandIn(frame: NSRect(x: 0, y: 0, width: 10, height: 10))

  init() {
    browser.addTab(title: "Tab", url: "https://a.example/", at: 0, activate: true)
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces,
      preferences: SidebarPreferences(defaults: UserDefaults(suiteName: "FindFromTheEngineTests")!))
    browser.clairWindow = controller
    browser.window.contentView?.addSubview(page)
    browser.window.makeFirstResponder(page)
  }

  private func editor(_ bar: FindBarView) throws -> NSTextView {
    try #require(bar.field.currentEditor() as? NSTextView)
  }

  /// Waits for updateOverlays to make the view.
  private func view() async throws -> FindBarView {
    for _ in 0..<50 where controller.rootView.findView == nil {
      try await Task.sleep(for: .milliseconds(10))
    }
    return try #require(controller.rootView.findView)
  }

  /// The finds sent since `start`, an index into the browser's commands.
  private func finds(since start: Int = 0) -> [String] {
    browser.commands[start...].filter { $0.hasPrefix("find ") }
  }

  /// Cmd+F, and Cmd+F again: the field takes the keyboard with its text
  /// selected, and keeps what the user typed, which the engine's text is too.
  @Test func cmdFTakesTheKeyboard() async throws {
    controller.showFind(text: "clair", focus: true)
    let bar = try await view()
    var editor = try self.editor(bar)
    #expect(browser.window.firstResponder === editor)
    #expect(editor.selectedRange == NSRange(location: 0, length: 5))
    #expect(finds() == ["find clair forward"])
    editor.insertText("arc", replacementRange: editor.selectedRange)
    browser.window.makeFirstResponder(page)
    controller.showFind(text: "arc", focus: true)
    editor = try self.editor(bar)
    #expect(browser.window.firstResponder === editor)
    #expect(editor.string == "arc")
    #expect(editor.selectedRange == NSRange(location: 0, length: 3))
    #expect(controller.findHasKeyboard)
  }

  /// A tab shown again with the keyboard left in its page: find opens and
  /// the keyboard stays in the page.
  @Test func withoutFocusTheKeyboardStays() async throws {
    controller.showFind(text: "clair", focus: false)
    let bar = try await view()
    #expect(browser.window.firstResponder === page)
    #expect(bar.field.stringValue == "clair")
    #expect(!controller.findHasKeyboard)
    // And on an open field.
    controller.showFind(text: "clair", focus: false)
    #expect(browser.window.firstResponder === page)
    controller.showFind(text: "clair", focus: true)
    #expect(controller.findHasKeyboard)
    #expect(browser.window.firstResponder === (try editor(bar)))
  }

  /// The page's selection on Cmd+F with find open: the field shows it, all
  /// selected, and nothing searches it again; the model's text follows.
  @Test func theEnginesTextReachesAnOpenField() async throws {
    controller.showFind(text: "clair", focus: true)
    let bar = try await view()
    let start = browser.commands.count
    controller.showFind(text: "clair", focus: true)
    controller.showFind(text: "Counter", focus: false)
    let editor = try self.editor(bar)
    #expect(editor.string == "Counter")
    #expect(editor.selectedRange == NSRange(location: 0, length: 7))
    #expect(controller.model.find?.text == "Counter")
    try await Task.sleep(for: .milliseconds(50))
    #expect(finds(since: start).isEmpty)
  }

  /// Cmd+F with find closed and text selected in the page: the engine opens
  /// find with the previous text, then gives it the selection before the
  /// view is made. The view opens with the selection, takes the keyboard,
  /// and searches nothing: the engine has searched it.
  @Test func aTextBeforeTheViewIsMadeIsntSearched() async throws {
    controller.showFind(text: "clair", focus: true)
    controller.showFind(text: "Counter", focus: false)
    #expect(controller.rootView.findView == nil)
    let bar = try await view()
    let editor = try self.editor(bar)
    #expect(browser.window.firstResponder === editor)
    #expect(editor.string == "Counter")
    #expect(editor.selectedRange == NSRange(location: 0, length: 7))
    try await Task.sleep(for: .milliseconds(50))
    #expect(finds().isEmpty)
    // A selection the same as the previous text isn't searched either.
    controller.closeFind()
    try await Task.sleep(for: .milliseconds(50))
    #expect(controller.rootView.findView == nil)
    let start = browser.commands.count
    controller.showFind(text: "Counter", focus: true)
    controller.showFind(text: "Counter", focus: false)
    _ = try await view()
    try await Task.sleep(for: .milliseconds(50))
    #expect(finds(since: start).isEmpty)
  }
}

/// A view that takes the keyboard, as the page does.
private final class PageStandIn: NSView {
  override var acceptsFirstResponder: Bool { true }
}
