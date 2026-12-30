// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Editing the URL in the developer bar, with its suggestions under it
/// (developer-mode spec, "Editing the URL in the developer bar"), in a window
/// on the fake browser. What each key does is `CommandBarKeyTests`'.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct DeveloperAddressTests {
  private let browser = FakeBrowser()
  private let controller: BrowserWindowController
  private static let address = "http://localhost:3000/docs?page=2"

  private let suggestions = [
    FakeSuggestion(id: 1, kind: .URL, contents: "localhost:3000/docs", destination: "http://localhost:3000/docs"),
    FakeSuggestion(id: 2, kind: .history, contents: "Admin", destination: "http://localhost:4000/", canDelete: true),
    FakeSuggestion(id: 3, kind: .search, contents: "localhost", destination: "https://search.example/?q=localhost"),
  ]

  init() {
    let defaults = UserDefaults(suiteName: "ClairUITests.DeveloperAddress.\(UUID().uuidString)")!
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, developerMode: .fake(defaults),
      preferences: SidebarPreferences(defaults: defaults), toolbarPreference: ToolbarPreference(defaults: defaults))
    browser.clairWindow = controller
    browser.addTab(title: "Docs", url: Self.address)
    browser.window.setFrame(NSRect(x: 0, y: 0, width: 1200, height: 900), display: false)
    settle()
  }

  private var model: BrowserWindowModel { controller.model }
  private var dropdown: DeveloperSuggestionsView? { controller.overlays.suggestionsView }

  private func settle() {
    for _ in 0..<2 {
      runLoopTurn()
      controller.rootViewController.view.layoutSubtreeIfNeeded()
    }
  }

  /// Clicks the URL, and gives the field and the session behind it.
  private func edit(_ header: PageHeaderView? = nil) throws -> (field: DeveloperAddressField, session: FakeAutocomplete) {
    let header = header ?? controller.toolbar
    header.host.onClick()
    settle()
    return (try #require(header.addressField), try #require(browser.autocomplete))
  }

  private func press(_ selector: Selector, in field: DeveloperAddressField) throws {
    let editor = try #require(field.currentEditor() as? NSTextView)
    #expect(field.control(field, textView: editor, doCommandBy: selector))
    settle()
  }

  private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: controller.rootViewController.view) }

  /// "Clicking the URL": a field in the URL's place, with all of it selected
  /// and the keyboard, and no command bar; and the suggestions under it.
  @Test func aClickEditsTheURLInTheBar() throws {
    let header = controller.toolbar
    let start = frame(header.host).minX
    let (field, session) = try edit()
    #expect(model.commandBar == nil && controller.overlays.commandBarView == nil)
    let editor = try #require(field.currentEditor() as? NSTextView)
    #expect(browser.window.firstResponder === editor)
    #expect(editor.string == Self.address && editor.selectedRange.length == (Self.address as NSString).length)
    #expect(session.mode == .addressBar && session.queries == [Self.address])
    #expect(dropdown?.isHidden == true)
    session.post(suggestions)
    settle()
    let dropdown = try #require(self.dropdown)
    #expect(!dropdown.isHidden && dropdown.rows.filter { !$0.isHidden }.count == 3)
    // The field from the URL to the controls after it, and the dropdown right
    // under the bar, its icons under "i" and its text under the URL.
    #expect(frame(header.host).minX == start)
    #expect(frame(header.developerLink).minX - frame(header.host).maxX <= 1)
    #expect(frame(dropdown).minX == frame(header.siteInfo).minX)
    #expect(abs(frame(dropdown).maxX - frame(header.host).maxX) <= 1)
    let gap = min(abs(frame(dropdown).minY - frame(header).maxY), abs(frame(dropdown).maxY - frame(header).minY))
    #expect(gap <= 0.5)
    #expect(abs(frame(dropdown.rows[0].title).minX - frame(field).minX) <= 1)
    // VoiceOver finds the field in the URL's place.
    let children = header.accessibilityChildren() ?? []
    #expect(children.contains { ($0 as? NSCell)?.controlView === field } && !children.contains { $0 as? NSView === header.host })
  }

  /// Typing asks Chromium again; an arrow key writes its row's address; Return
  /// loads the selected row in the tab, and the URL shows again.
  @Test func typingArrowsAndReturn() throws {
    let (field, session) = try edit()
    let editor = try #require(field.currentEditor() as? NSTextView)
    editor.insertText("localhost", replacementRange: editor.selectedRange)
    #expect(session.queries.last == "localhost")
    session.post(suggestions)
    settle()
    field.perform(.moveSelection(1), in: editor)
    #expect(field.text == suggestions[1].fieldText)
    try press(#selector(NSResponder.insertTab(_:)), in: field)
    #expect(browser.window.firstResponder === editor)
    try press(#selector(NSResponder.insertNewline(_:)), in: field)
    #expect(session.opened.map(\.suggestionID) == [2] && session.opened[0].disposition == .currentTab)
    #expect(model.addressEdit == nil && controller.toolbar.addressField == nil && dropdown == nil)
    #expect(controller.toolbar.host.label.alphaValue == 1)
  }

  @Test func escPutsTheURLBackAndGivesThePageTheKeyboard() throws {
    let (field, session) = try edit()
    session.post(suggestions)
    try press(#selector(NSResponder.cancelOperation(_:)), in: field)
    #expect(model.addressEdit == nil && dropdown == nil && session.isStopped)
    #expect(browser.commands.last == "focusPage")
  }

  /// A click on a row opens it, and the press doesn't end the edit first, as
  /// one anywhere else does.
  @Test func aPressOnARowOpensItAndOneElsewhereEndsTheEdit() throws {
    // An event finds its window by its number.
    browser.window.showOffScreen()
    defer { browser.window.orderOut(nil) }
    let (_, session) = try edit()
    session.post(suggestions)
    settle()
    func press(_ view: NSView) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: .leftMouseDown, location: view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil),
          modifierFlags: [], timestamp: 0, windowNumber: browser.window.windowNumber, context: nil, eventNumber: 0,
          clickCount: 1, pressure: 1))
    }
    let row = try #require(dropdown?.rows[1])
    controller.overlays.addressPressBegan(try press(row))
    #expect(model.addressEdit != nil)
    row.onClick(1, 2, [])
    #expect(session.opened.map(\.suggestionID) == [2] && model.addressEdit == nil)
    settle()
    _ = try edit()
    controller.overlays.addressPressBegan(try press(controller.toolbar.split))
    #expect(model.addressEdit == nil)
  }

  /// What takes the keyboard from the field ends the edit, and keeps it.
  @Test func losingTheKeyboardEndsTheEdit() throws {
    _ = try edit()
    let count = browser.commands.count
    browser.window.makeFirstResponder(nil)
    settle()
    #expect(model.addressEdit == nil && !browser.commands.dropFirst(count).contains("focusPage"))
  }

  /// "Cmd+L": it edits the URL in the bar, and again ends the edit. On another
  /// website, and over a Peek, whose toolbar isn't a developer bar, it opens the
  /// command bar.
  @Test func cmdLEditsInTheBar() throws {
    controller.showCommandBar(mode: .currentTab)
    settle()
    #expect(model.addressEdit?.slot == .pane(0) && model.commandBar == nil)
    #expect(controller.toolbar.addressField?.currentEditor() != nil)
    controller.showCommandBar(mode: .currentTab)
    settle()
    #expect(model.addressEdit == nil && model.commandBar == nil)
    let docs = try #require(model.activeTab)
    try #require(browser.openPeek(of: docs.tabID, title: "Peek", url: "http://localhost:4000/") != nil)
    settle()
    controller.showCommandBar(mode: .currentTab)
    #expect(model.addressEdit == nil && model.commandBar?.mode == .currentTab)
    browser.closePeek(of: docs.tabID)
    settle()
    browser.addTab(title: "Page", url: "https://example.org/")
    settle()
    controller.showCommandBar(mode: .currentTab)
    #expect(model.addressEdit == nil && model.commandBar?.mode == .currentTab)
  }

  /// The edit ends with the bar, with the tab, and as the command bar opens.
  @Test(arguments: ["developer mode off", "another site", "another tab", "command bar"])
  func theEditEndsWithItsBar(how: String) throws {
    let (_, session) = try edit()
    let tab = try #require(model.activeTab as? FakeTab)
    switch how {
    case "developer mode off": model.developerMode.setOn(false, for: tab.url)
    case "another site": browser.change(tab.with(url: "https://example.org/"))
    case "another tab": browser.addTab(title: "Other", url: "http://localhost:4000/")
    default: controller.showCommandBar(mode: .newTab)
    }
    settle()
    #expect(model.addressEdit == nil && dropdown == nil && session.isStopped)
    #expect((model.commandBar != nil) == (how == "command bar"))
  }

  /// In a split, a click in the other pane's bar focuses it and edits its URL.
  @Test func theOtherPanesURL() throws {
    let docs = try #require(model.activeTab)
    let admin = browser.addTab(title: "Admin", url: "http://localhost:4000/")
    browser.split(tab: docs.tabID, with: admin.tabID, side: .trailing)
    settle()
    let (field, session) = try edit(controller.toolbar)
    #expect(browser.commands.contains("activate \(docs.tabID)"))
    #expect(field.text == Self.address && model.addressEdit?.slot == .pane(0))
    session.post(suggestions)
    settle()
    let dropdown = try #require(self.dropdown)
    #expect(frame(dropdown).maxX <= frame(controller.toolbar).maxX && frame(dropdown).minX >= frame(controller.toolbar).minX)
  }

  @Test func theDropdownIsSound() throws {
    let (_, session) = try edit()
    session.post(suggestions)
    let bar = try #require(model.addressEdit?.bar)
    let view = DeveloperSuggestionsView(model: bar)
    let height = CGFloat(suggestions.count) * DeveloperSuggestionsView.rowHeight + DeveloperSuggestionsView.bottomInset
    expectSoundLayout(
      of: view,
      sizes: [WindowOverlaysView.suggestionsWidth, 1400].map {
        NSSize(width: $0, height: height)
      })
    // And in the bar, in the smallest window.
    browser.window.setFrame(NSRect(x: 0, y: 0, width: 500, height: 300), display: false)
    settle()
    var pending: [NSView] = [controller.toolbar] + (dropdown.map { [$0] } ?? [])
    while let view = pending.popLast() {
      #expect(!view.hasAmbiguousLayout, "\(type(of: view)) is ambiguous")
      pending += view.subviews.filter { !$0.translatesAutoresizingMaskIntoConstraints }
    }
  }
}
