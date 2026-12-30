// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Editing the URL in the developer bar, in the panel over it (developer-mode
/// spec, "Editing the URL in the developer bar"), in a window
/// on the fake browser. What each key does is `CommandBarKeyTests`'.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
final class DeveloperAddressTests {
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

  isolated deinit {
    browser.closeWindow()
    browser.window.close()
  }

  private var model: BrowserWindowModel { controller.model }
  private var panel: DeveloperAddressPanelView? { controller.overlays.addressPanel }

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
    return (try #require(panel?.field), try #require(browser.autocomplete))
  }

  private func press(_ selector: Selector, in field: DeveloperAddressField) throws {
    let editor = try #require(field.currentEditor() as? NSTextView)
    #expect(field.control(field, textView: editor, doCommandBy: selector))
    settle()
  }

  private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: controller.rootViewController.view) }

  /// "Clicking the URL" and "The panel's look": a panel over the bar with the
  /// URL where it was, all selected and with the keyboard, and no command bar;
  /// and the suggestions under it, for which the panel grows.
  @Test func aClickEditsTheURLInTheBar() throws {
    let header = controller.toolbar
    let url = frame(header.host.label)
    let info = frame(header.siteInfo)
    let (field, session) = try edit()
    #expect(model.commandBar == nil && controller.overlays.commandBarView == nil)
    let editor = try #require(field.currentEditor() as? NSTextView)
    #expect(browser.window.firstResponder === editor)
    #expect(editor.string == Self.address && editor.selectedRange.length == (Self.address as NSString).length)
    #expect(session.mode == .addressBar && session.queries == [Self.address])
    let panel = try #require(self.panel)
    #expect(frame(panel) == frame(header))
    #expect(abs(frame(field).minX - url.minX) <= 0.5 && abs(frame(field).midY - url.midY) <= 1)
    #expect(abs(frame(panel.siteInfo).midX - info.midX) <= 0.5)
    session.post(suggestions)
    settle()
    #expect(panel.rows.filter { !$0.isHidden }.count == 3)
    #expect(frame(panel).minX == frame(header).minX && frame(panel).width == frame(header).width)
    // The field stays put as the panel drops.
    #expect(abs(frame(field).midY - url.midY) <= 1)
    // Arc's five rows make 303.5 pt, 50 pt apart. A display at 1x rounds it.
    #expect(abs(panel.frame.height - 203.5) <= 0.5)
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
    #expect(model.addressEdit == nil && panel == nil)
  }

  @Test func escPutsTheURLBackAndGivesThePageTheKeyboard() throws {
    let (field, session) = try edit()
    session.post(suggestions)
    try press(#selector(NSResponder.cancelOperation(_:)), in: field)
    #expect(model.addressEdit == nil && panel == nil && session.isStopped)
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
    let row = try #require(panel?.rows[1])
    controller.overlays.addressPressBegan(try press(row))
    #expect(model.addressEdit != nil)
    row.onClick(1, 2, [])
    #expect(session.opened.map(\.suggestionID) == [2] && model.addressEdit == nil)
    settle()
    _ = try edit()
    controller.overlays.addressPressBegan(try press(controller.sidebar.view))
    #expect(model.addressEdit == nil)
  }

  /// What takes the keyboard from the field ends the edit, and keeps it:
  /// another view, or another window, which leaves the field first responder.
  @Test(arguments: ["view", "window"])
  func losingTheKeyboardEndsTheEdit(to taker: String) throws {
    browser.window.takeKeyboard()
    _ = try edit()
    let count = browser.commands.count
    if taker == "view" {
      browser.window.makeFirstResponder(nil)
    } else {
      let other = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: true)
      other.isReleasedWhenClosed = false
      browser.window.addChildWindow(other, ordered: .above)
      defer {
        browser.window.removeChildWindow(other)
        other.close()
      }
      other.takeKeyboard()
    }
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
    #expect(panel?.field.currentEditor() != nil)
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
    #expect(model.addressEdit == nil && panel == nil && session.isStopped)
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
    let panel = try #require(self.panel)
    let bar = frame(controller.toolbar)
    #expect(frame(panel).minX == bar.minX && frame(panel).maxX == bar.maxX)
  }

  /// Alone from half a split in the smallest window up, and over its bar
  /// there, which has no room for "i".
  @Test func thePanelIsSound() throws {
    let docs = try #require(model.activeTab)
    let (_, session) = try edit()
    session.post(suggestions)
    let bar = try #require(model.addressEdit?.bar)
    // As tall as it likes, as over the page.
    let room = NSView()
    let alone = DeveloperAddressPanelView(model: bar)
    room.addSubview(constrained: alone)
    NSLayoutConstraint.activate([
      alone.topAnchor.constraint(equalTo: room.topAnchor), alone.leadingAnchor.constraint(equalTo: room.leadingAnchor),
      alone.trailingAnchor.constraint(equalTo: room.trailingAnchor),
    ])
    expectSoundLayout(of: room, sizes: [130, 1400].map { NSSize(width: $0, height: 300) })
    bar.cancel()
    let admin = browser.addTab(title: "Admin", url: "http://localhost:4000/")
    browser.split(tab: docs.tabID, with: admin.tabID, side: .trailing)
    settle()
    try edit(controller.toolbar).session.post(suggestions)
    browser.window.setFrame(NSRect(x: 0, y: 0, width: 500, height: 300), display: false)
    settle()
    let panel = try #require(self.panel)
    #expect(frame(panel).minX == frame(controller.toolbar).minX && frame(panel).maxX == frame(controller.toolbar).maxX)
    let ambiguous = LayoutCheck.ambiguousViews(in: panel).map(LayoutCheck.name(of:))
    #expect(!panel.hasAmbiguousLayout && ambiguous.isEmpty, "\(ambiguous)")
  }
}
