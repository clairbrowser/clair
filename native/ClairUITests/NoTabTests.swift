// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// A window with no tab (spaces spec, "A window with no tab"): what ClairUI
/// shows and offers while the engine reports no active tab and no still.
@MainActor
@Suite(.serialized)
struct NoTabTests {
  let w = PinWindow()
  var model: BrowserWindowModel { w.model }
  var controller: BrowserWindowController { w.controller }

  /// Closes the window's only tab, and the command bar that opens.
  private func showNoTab() {
    let tab = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.browser.close(tab: tab.tabID)
    model.commandBar?.cancel()
  }

  @Test func theModelReportsNoTab() {
    #expect(model.showsNoTab)
    w.browser.addTab(title: "Docs", url: "https://docs.example/")
    #expect(!model.showsNoTab)
    w.browser.close(tab: w.browser.activeTabID)
    #expect(model.showsNoTab)
    #expect(model.highlightedTab == ClairTabIDNone)
    #expect(model.tabID(inPane: 0) == nil)
    #expect(model.commandBar?.mode == .newTab)
  }

  /// (sidebar spec, "The sidebar's controls with no tab")
  @Test func theURLFieldAndTheNavigationButtons() throws {
    w.browser.addTab(title: "Docs", url: "https://docs.example/")
    let field = URLFieldView(model: model, actions: controller)
    // What VoiceOver reads of it, which is the text it shows.
    func find(_ identifier: String, in view: NSView) -> NSView? {
      view.accessibilityIdentifier() == identifier
        ? view : view.subviews.lazy.compactMap { find(identifier, in: $0) }.first
    }
    let text = try #require(find("clair.urlField", in: field))
    func label() -> String? {
      field.updateConstraints()
      return text.accessibilityLabel()
    }
    #expect(label() == "docs.example")
    #expect(model.canReload)
    w.browser.close(tab: w.browser.activeTabID)
    #expect(label() == "Search or Enter URL…")
    // No copy button without text, no site controls without a tab.
    #expect(model.urlFieldText == nil && model.activeTab == nil)
    #expect(!model.canGoBack && !model.canGoForward && !model.canReload)
  }

  /// Cmd+L and a click on the URL field open a new tab's command bar, which
  /// the same again closes.
  @Test func openLocationBarOpensANewTab() {
    #expect(BrowserWindowController.commandBarMode(.currentTab, showsNoTab: true) == .newTab)
    #expect(BrowserWindowController.commandBarMode(.currentTab, showsNoTab: false) == .currentTab)
    showNoTab()
    controller.editURL()
    #expect(model.commandBar?.mode == .newTab)
    #expect(model.commandBar?.text == "")
    #expect(controller.commandBarIsOpen)
    controller.editURL()
    #expect(model.commandBar == nil)
    #expect(!controller.commandBarIsOpen)
  }

  /// Between two Spaces the window shows no tab in, no tab changes: the switch
  /// closes the command bar all the same, and the engine opens the other
  /// Space's (spaces spec, "Switching to another empty Space while the command
  /// bar shows").
  @Test func switchingBetweenEmptySpaces() throws {
    let spaces = w.host.addSpaces("Work", "Travel")
    controller.showSpace(spaces[0])
    let first = try #require(model.commandBar)
    controller.showSpace(spaces[1])
    #expect(first.isClosed)
    let second = try #require(model.commandBar)
    #expect(second !== first && second.mode == .newTab)
    #expect(model.tabs.isEmpty && model.showsNoTab)
  }

  /// A window the user opened never falls back to another window's tab, and its
  /// command bar stays closed in a Space that lists one (spaces spec, "A new
  /// window switching Spaces").
  @Test func aNewWindowInASpaceItNeverShowed() {
    let work = w.host.addSpaces("Work")[0]
    let other = FakeBrowser(host: w.host)
    other.showSpace(work)
    other.addTab(title: "Docs")
    w.browser.openedAtLaunch = false
    controller.showSpace(work)
    #expect(model.showsNoTab)
    #expect(model.tabs.map(\.title) == ["Docs"])
    #expect(model.commandBar == nil)
  }

  /// The card gains the logo and the shortcuts, and loses them with a tab.
  @Test func theCardShowsTheNewTabPage() async {
    let card = controller.pageArea.card
    showNoTab()
    await settle { card.newTabPageView != nil }
    #expect(card.newTabPageView != nil)
    #expect(controller.pageArea.secondCard.newTabPageView == nil)
    w.browser.addTab(title: "Docs", url: "https://docs.example/")
    await settle { card.newTabPageView == nil }
    #expect(card.newTabPageView == nil)
  }

  private func settle(until done: () -> Bool) async {
    for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
  }

  /// The menus' tab commands: pin, rename, copy URL, move and split.
  @Test func theTabCommandsAreOff() {
    w.host.addSpaces("Work")
    showNoTab()
    let tabs = TabsMenu()
    for command in [TabsMenu.Command.pinTab, .pinToFavorites, .splitWithTab, .moveToSpace] {
      #expect(!tabs.isEnabled(command, in: controller), "\(command)")
    }
    #expect(!controller.rootViewController.canCopyURL())
    let split = SplitMenu.Command.addSplitView
    #expect(!controller.canAddSplitView)
    #expect(!split.isEnabled(isSplit: false, showsTab: false))
    #expect(split.isEnabled(isSplit: true, showsTab: true))
    controller.addSplitView()
    #expect(!w.browser.commands.contains { $0.hasPrefix("splitWithNewTab") })
  }

  /// The toolbar's controls, which always show (page-toolbar spec, "The
  /// toolbar with no tab").
  @Test func theToolbar() {
    let toolbar = controller.toolbar
    toolbar.frame = NSRect(x: 0, y: 0, width: 900, height: 40)
    let controls = [toolbar.back, toolbar.forward, toolbar.reload, toolbar.siteControls, toolbar.split]
    w.browser.addTab(title: "Docs", url: "https://docs.example/")
    toolbar.layoutSubtreeIfNeeded()
    #expect(toolbar.siteControls.isEnabled && toolbar.split.isEnabled && !toolbar.link.isHidden)
    showNoTab()
    w.browser.close(tab: w.browser.activeTabID)
    #expect(model.showsNoTab)
    toolbar.needsLayout = true
    toolbar.layoutSubtreeIfNeeded()
    toolbar.updateConstraintsForSubtreeIfNeeded()
    #expect(controls.allSatisfy { !$0.isEnabled })
    // Dimmed, all alike: the header's fades once put reload and the split
    // button back to full opacity.
    #expect(controls.allSatisfy { $0.alphaValue == IconButton.disabledOpacity })
    #expect(toolbar.link.isHidden)
  }

  // MARK: A split's new pane (split-view spec, "Splitting with a new tab")

  @Test func theNewPaneGoesOnlyWithNothingChosen() {
    let page = FakeTab(id: 1, title: "New Tab", url: "chrome://newtab/")
    #expect(SplitLogic.closesNewPane(page, opened: false))
    #expect(!SplitLogic.closesNewPane(page, opened: true))
    #expect(!SplitLogic.closesNewPane(FakeTab(id: 1, url: "https://example.com/"), opened: false))
    #expect(!SplitLogic.closesNewPane(nil, opened: false))
  }

  /// A split the engine never made, as when its tab closed first, leaves the
  /// next new tab page alone: no command bar opens on it, and none closes it.
  @Test func onlyThePaneAskedForIsTheNewPane() throws {
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    controller.splitWithNewTab(9_999)
    #expect(model.shownSplit == nil)
    let page = w.browser.addTab(url: "chrome://newtab/")
    #expect(model.commandBar == nil)
    #expect(w.browser.tabs.contains { $0.tabID == page.tabID })
    #expect(!SplitLogic.isNewPane(page, of: news.tabID, known: [news.tabID]))
  }

  /// A page an extension loads in the new pane keeps its place in the history,
  /// and the pane stays.
  @Test func aPageLoadedInTheNewPaneStays() throws {
    w.browser.addTab(title: "News", url: "https://news.example/")
    controller.addSplitView()
    let bar = try #require(model.commandBar)
    let pane = try #require(w.browser.tabs.first { $0.tabID == model.activeTabID } as? FakeTab)
    w.browser.change(pane.with(title: "Example", url: "https://example.com/"))
    #expect(!bar.replacesPage())
    bar.cancel()
    #expect(model.shownSplit != nil)
  }

  @Test func aPagesPlaceInItsHistory() {
    #expect(CommandBarModel.disposition(mode: .currentTab, newTab: false, replacesPage: true) == .replacingCurrentPage)
    #expect(CommandBarModel.disposition(mode: .currentTab, newTab: false, replacesPage: false) == .currentTab)
    #expect(CommandBarModel.disposition(mode: .currentTab, newTab: true, replacesPage: true) == .newForegroundTab)
    #expect(CommandBarModel.disposition(mode: .newTab, newTab: false, replacesPage: false) == .newForegroundTab)
  }

  /// "Esc" and "Selecting another tab instead".
  @Test func theNewPaneClosesWithItsCommandBar() async throws {
    let mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    let news = w.browser.addTab(title: "News", url: "https://news.example/")
    controller.addSplitView()
    #expect(try #require(model.commandBar).replacesPage())
    model.commandBar?.cancel()
    #expect(model.shownSplit == nil)
    #expect(model.activeTabID == news.tabID)
    #expect(w.todayTitles == ["News", "Mail"])

    // Another tab becomes active under the command bar, which the engine tells
    // of while it can close no tab: the pane closes right after.
    controller.addSplitView()
    w.browser.activate(tab: mail.tabID)
    #expect(model.commandBar == nil)
    await settle { w.todayTitles == ["News", "Mail"] }
    #expect(w.todayTitles == ["News", "Mail"])
    #expect(model.activeTabID == mail.tabID)
  }
}
