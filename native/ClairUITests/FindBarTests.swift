// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// What each key does in the find field (migrate-window-to-appkit D13).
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

  /// The bar's room, which the window gives it at `.overlayFit`.
  private let room = NSLayoutGuide()

  /// The room's width.
  private var roomWidth: NSLayoutConstraint? {
    window.contentView?.constraints.first { $0.firstItem === room && $0.firstAttribute == .width }
  }

  /// Opens the bar at the top-trailing corner of a room as wide as the
  /// window less its margins, as the window places it in a pane.
  private func open(_ text: String = "", roomWidth width: CGFloat = 780) throws -> FindBarView {
    model.find = FindState(text: text)
    let bar = FindBarView(text: text, model: model, actions: log)
    let content = try #require(window.contentView)
    content.addSubview(page)
    content.addLayoutGuide(room)
    content.addSubview(constrained: bar)
    let roomWidth = room.widthAnchor.constraint(equalToConstant: width)
    let fits = bar.widthAnchor.constraint(lessThanOrEqualTo: room.widthAnchor)
    fits.priority = .overlayFit
    NSLayoutConstraint.activate([
      room.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -10), roomWidth,
      room.topAnchor.constraint(equalTo: content.topAnchor), room.heightAnchor.constraint(equalToConstant: 100),
      bar.trailingAnchor.constraint(equalTo: room.trailingAnchor),
      bar.topAnchor.constraint(equalTo: room.topAnchor, constant: 10), fits,
    ])
    layOut(bar)
    return bar
  }

  private func layOut(_ bar: FindBarView) {
    for _ in 0..<3 { window.contentView?.layoutSubtreeIfNeeded() }
  }

  /// `view`'s frame in the bar's coordinates.
  private func frame(of view: NSView, in bar: FindBarView) -> CGRect {
    bar.convert(view.bounds, from: view)
  }

  private func editor(_ bar: FindBarView) throws -> NSTextView {
    try #require(bar.field.currentEditor() as? NSTextView)
  }

  /// The bar is a row of its magnifier, the 180 pt field, the result's
  /// 44 pt and its three buttons, 6 pt apart and 10 pt from its ends, 36 pt
  /// high; a result longer than 44 pt widens it, the room the window gives it
  /// read from the model as it lays out.
  @Test func itsWidthGrowsWithALongResult() throws {
    let bar = try open()
    #expect(bar.frame.height == 36)
    let parts: [NSView] = [bar.field, bar.result, bar.previousButton, bar.nextButton, bar.closeButton]
    let frames = parts.map { frame(of: $0, in: bar) }
    #expect(nearly(frames[0].width, 180 + 2 * 2, in: bar), "The field's frame: \(frames[0])")
    #expect(nearly(frames[1].width, 44, in: bar))
    #expect(zip(frames, frames.dropFirst()).allSatisfy { $0.maxX <= $1.minX })
    #expect(nearly(frames[4].maxX, bar.bounds.width - 10, in: bar))
    #expect(frames.allSatisfy { $0.midY == 18 })
    let base = bar.frame.width
    model.find = FindState(text: "clair", result: FindResult(activeMatch: 123, matchCount: 4567, finished: true))
    layOut(bar)
    let long = try #require(model.find?.resultText)
    #expect(bar.result.text == long)
    #expect(bar.frame.width > base)
    let text = TextSize.of(long, font: FindBarView.Metrics.resultFont).width
    #expect(abs(bar.frame.width - (base - 44 + text)) <= 1, "\(bar.frame.width), from \(base)")
    expectSoundLayout(
      of: FindBarView(text: "clair", model: model, actions: nil),
      sizes: [NSSize(width: 200, height: 36), NSSize(width: 1200, height: 36)])
  }

  /// In a pane too narrow for the bar, the field gives up its width first,
  /// and the bar keeps to the pane's trailing edge; past the field's width
  /// it reaches beyond its room rather than squeeze a button.
  @Test func theFieldGivesUpItsWidthInANarrowPane() throws {
    let bar = try open()
    let full = bar.frame.width
    let trailing = bar.frame.maxX
    roomWidth?.constant = full - 32
    layOut(bar)
    #expect(nearly(bar.frame.width, full - 32, in: bar))
    #expect(bar.frame.maxX == trailing)
    // 32 pt too narrow: the field is 148 pt, its frame 2 pt wider each side.
    #expect(nearly(bar.field.frame.width, 152, in: bar))
    #expect(nearly(frame(of: bar.closeButton, in: bar).maxX, full - 32 - 10, in: bar))
    roomWidth?.constant = 60
    layOut(bar)
    #expect(bar.field.frame.width <= 2 * 2 + 0.5)
    #expect(bar.frame.maxX == trailing)
    #expect(bar.frame.width > 60)
    #expect(nearly(bar.closeButton.frame.width, bar.closeButton.intrinsicContentSize.width, in: bar))
  }

  /// Opening with a text searches it once, as the view appears; opening
  /// empty searches nothing.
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
    // Read as the bar lays out, with nothing telling it.
    model.find = FindState(text: "clair", result: FindResult(activeMatch: 2, matchCount: 3, finished: true))
    #expect(bar.needsLayout)
    for _ in 0..<50 where bar.result.text.isEmpty {
      try await Task.sleep(for: .milliseconds(10))
      layOut(bar)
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
    for _ in 0..<50 where controller.overlays.findView == nil {
      try await Task.sleep(for: .milliseconds(10))
    }
    return try #require(controller.overlays.findView)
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
    #expect(controller.overlays.findView == nil)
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
    #expect(controller.overlays.findView == nil)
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
