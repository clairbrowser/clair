// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation
import Testing

@testable import ClairUI

/// The URL field's display rules (sidebar spec, "URL field").
@MainActor
struct URLDisplayTests {
  @Test func webPageShowsItsHost() {
    let tab = FakeTab(id: 1, url: "https://news.ycombinator.com/item?id=1")
    #expect(URLDisplay.text(for: tab) == "news.ycombinator.com")
  }

  @Test func hostLosesItsWWW() {
    #expect(URLDisplay.withoutWWW("www.apple.com") == "apple.com")
    #expect(URLDisplay.withoutWWW("WWW.Apple.com") == "Apple.com")
    #expect(URLDisplay.withoutWWW("www2.apple.com") == "www2.apple.com")
    #expect(URLDisplay.withoutWWW("www.com") == "www.com")
    #expect(URLDisplay.text(url: URL(string: "https://www.apple.com/mac/"), urlText: "", displayHost: "www.apple.com")
      == "apple.com")
  }

  @Test func chromePageShowsItsFullURL() {
    let tab = FakeTab(id: 1, url: "chrome://settings/")
    #expect(URLDisplay.text(for: tab) == "chrome://settings/")
  }

  @Test func theFullURLIsSplitAroundItsHost() {
    func address(_ url: String, _ host: String) -> URLDisplay.Address {
      URLDisplay.fullAddress(urlText: url, host: host)
    }
    #expect(address("https://www.example.com/docs?page=2#top", "example.com")
      == .init(lead: "https://www.", host: "example.com", tail: "/docs?page=2#top"))
    #expect(address("http://localhost:3000/", "localhost") == .init(lead: "http://", host: "localhost", tail: ":3000/"))
    // Its scheme holds the host's text too.
    #expect(address("https://https.example/https.example", "https.example")
      == .init(lead: "https://", host: "https.example", tail: "/https.example"))
    // An @ after the host is the path's; the user name could pass for a site.
    #expect(address("https://example.com/@user", "example.com")
      == .init(lead: "https://", host: "example.com", tail: "/@user"))
    #expect(address("https://bank.example:pw@evil.example/", "evil.example")
      == .init(lead: "https://", host: "evil.example", tail: "/"))
  }

  @Test func onlyAWebPageHasMoreThanItsHost() {
    let page = FakeTab(id: 1, url: "https://example.com/a")
    #expect(URLDisplay.address(for: page, full: true)?.text == "https://example.com/a")
    #expect(URLDisplay.address(for: page, full: false) == .init(host: "example.com"))
    let settings = FakeTab(id: 1, url: "chrome://settings/")
    #expect(URLDisplay.address(for: settings, full: true) == .init(host: "chrome://settings/"))
    #expect(URLDisplay.address(for: FakeTab(id: 1, url: "chrome://newtab/"), full: true) == nil)
  }

  @Test func newTabPageShowsThePlaceholder() {
    let tab = FakeTab(id: 1, url: "chrome://newtab/")
    #expect(URLDisplay.text(for: tab) == nil)
    #expect(URLDisplay.editingText(for: tab) == "")
  }
}

/// Where Chromium's bubbles attach.
@MainActor
struct AnchorResolverTests {
  let siteControls = CGRect(x: 20, y: 700, width: 24, height: 24)
  let screen = CGRect(x: 160, y: 700, width: 20, height: 20)
  let pinned = CGRect(x: 40, y: 640, width: 28, height: 28)
  let card = CGRect(x: 228, y: 10, width: 962, height: 780)

  func resolver(inPlace: Bool) -> AnchorResolver {
    AnchorResolver(
      sidebarInPlace: inPlace,
      controls: [
        .siteControls: siteControls,
        .indicator(TabIndicators.screenCapture.rawValue): screen,
        .extensionAction("pinned"): pinned,
      ],
      card: card)
  }

  @Test func sidebarShownAnchorsToControls() {
    let resolver = resolver(inPlace: true)
    let site = resolver.anchor(for: .siteControls, indicator: [], extensionID: nil)
    #expect(site.rect == siteControls)
    #expect(site.edge == .trailing)
    #expect(resolver.anchor(for: .indicator, indicator: .screenCapture, extensionID: nil).rect == screen)
    #expect(resolver.anchor(for: .extensionAction, indicator: [], extensionID: "pinned").rect == pinned)
  }

  @Test func missingControlsFallBackToTheirNeighbours() {
    let resolver = resolver(inPlace: true)
    // The camera, the microphone and location have no indicator to show.
    for indicator in [TabIndicators.camera, .microphone, .location] {
      #expect(resolver.anchor(for: .indicator, indicator: indicator, extensionID: nil).rect == siteControls)
    }
    #expect(resolver.anchor(for: .extensionAction, indicator: [], extensionID: "unpinned").rect == siteControls)
  }

  @Test(arguments: [AnchorKind.siteControls, .indicator, .extensionAction, .downloads])
  func sidebarHiddenAnchorsToTheCardCorner(kind: AnchorKind) {
    let anchor = resolver(inPlace: false).anchor(for: kind, indicator: .screenCapture, extensionID: "pinned")
    #expect(anchor.edge == .bottom)
    #expect(anchor.rect.origin == CGPoint(x: card.minX + AnchorResolver.fallbackInset, y: card.maxY))
  }

  @Test func unknownDownloadsButtonFallsBack() {
    let anchor = resolver(inPlace: true).anchor(for: .downloads, indicator: [], extensionID: nil)
    #expect(anchor.edge == .bottom)
  }
}

/// The tab list's ordering, insertion and Close Tabs Below.
@MainActor
struct TabListTests {
  @Test func dragDownLandsAboveTheDropRow() {
    #expect(TabListLogic.moveTarget(from: 0, to: 3, count: 5) == 2)
  }

  @Test func dragUpLandsAtTheDropRow() {
    #expect(TabListLogic.moveTarget(from: 2, to: 0, count: 5) == 0)
  }

  @Test func droppingInPlaceDoesNothing() {
    #expect(TabListLogic.moveTarget(from: 2, to: 2, count: 5) == nil)
    #expect(TabListLogic.moveTarget(from: 2, to: 3, count: 5) == nil)
    #expect(TabListLogic.moveTarget(from: 7, to: 0, count: 5) == nil)
  }

  @Test func closeTabsBelowClosesEveryLaterTab() {
    let browser = FakeBrowser()
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: UserDefaults(suiteName: #function)!))
    browser.clairWindow = controller
    for index in 0..<5 {
      browser.addTab(title: "\(index)", at: index, activate: index == 0)
    }
    let second = browser.tabs[1].tabID
    #expect(TabListLogic.tabsBelow(second, in: controller.model.tabs).count == 3)
    controller.closeTabs(below: second)
    #expect(controller.model.tabs.map(\.title) == ["0", "1"])
  }
}

/// The command bar's keys and modes.
@MainActor
struct CommandBarTests {
  let suggestions = [
    FakeSuggestion(id: 1, kind: .URL, contents: "example.com", destination: "https://example.com/"),
    FakeSuggestion(id: 2, kind: .history, contents: "Example Domain", destination: "https://example.org/"),
    FakeSuggestion(
      id: 3, kind: .search, contents: "wiki", destination: "https://search.example/?q=wiki", keyword: "wiki",
      keywordName: "Wikipedia"),
  ]
  /// A list whose first row offers Wikipedia's search, for "wiki".
  let offer = FakeSuggestion(
    id: 1, kind: .search, contents: "wiki", keyword: "wiki", keywordName: "Wikipedia",
    keywordSearch: "https://en.wikipedia.org/w/index.php?search=x")

  func open(
    _ mode: CommandBarMode, text: String = "", pageIcon: NSImage? = nil, splitRoom: CommandBarSplitRoom = .noPage
  ) -> (FakeBrowser, CommandBarModel, Box) {
    let browser = FakeBrowser()
    let closed = Box()
    let model = CommandBarModel(
      mode: mode, text: text, pageIcon: pageIcon, splitRoom: { splitRoom }, browser: browser,
      onSplitFull: { closed.splitWasFull = true }
    ) { closed.value = $0 }
    return (browser, model, closed)
  }

  final class Box {
    var value: Bool?
    var splitWasFull = false
  }

  @Test func opensASessionOnTheText() {
    let (browser, _, _) = open(.currentTab, text: "https://example.com/")
    #expect(browser.autocomplete?.mode == .currentTab)
    #expect(browser.autocomplete?.queries == ["https://example.com/"])
  }

  /// Suggestions arriving and a pointer that crosses the bar leave it
  /// untouched; typing or moving the selection with the keys touches it, and a
  /// launch then leaves it open.
  @Test func typingOrMovingTouchesTheBar() {
    let (browser, model, _) = open(.currentTab)
    browser.autocomplete?.post(suggestions)
    #expect(!model.isTouched)
    model.setText("e")
    #expect(model.isTouched)

    let (other, moved, _) = open(.newTab)
    other.autocomplete?.post(suggestions)
    moved.hover(1)
    #expect(!moved.isTouched)
    moved.moveSelection(by: 1)
    #expect(moved.isTouched)
  }

  /// The arrow keys go round the list, and the field shows the address or the
  /// query of the row they're on, and what was typed on the first.
  @Test func arrowsGoRoundAndTheFieldFollows() {
    let (browser, model, _) = open(.newTab)
    model.setText("exa")
    browser.autocomplete?.post(suggestions)
    #expect(model.selection == 0)
    model.moveSelection(by: -1)
    #expect(model.selection == 2)
    #expect(model.fieldText == "wiki")
    model.moveSelection(by: -1)
    #expect(model.selection == 1)
    #expect(model.fieldText == "https://example.org")
    model.moveSelection(by: -1)
    #expect(model.fieldText == "exa")
    model.moveSelection(by: 3)
    #expect(model.selection == 0)
    // Typing back what was typed, from a row's address, starts afresh.
    model.moveSelection(by: 1)
    model.setText("exa")
    #expect(model.fieldText == "exa")
    #expect(browser.autocomplete?.queries == ["", "exa", "exa"])
    browser.autocomplete?.post(suggestions)
    #expect(model.selection == 0)
  }

  /// The pointer selects a row and leaves the field alone; the row stays
  /// selected in a later list that has it.
  @Test func thePointerSelectsARow() {
    let (browser, model, _) = open(.newTab)
    model.setText("exa")
    browser.autocomplete?.post(suggestions)
    model.hover(1)
    #expect(model.selection == 1)
    #expect(model.fieldText == "exa")
    let later = [FakeSuggestion(id: 11, contents: "Other")] + suggestions.map {
      FakeSuggestion(
        id: $0.suggestionID + 11, kind: $0.kind, contents: $0.contents, destination: $0.destination?.absoluteString)
    }
    browser.autocomplete?.post(later)
    #expect(model.selectedSuggestion?.contents == "Example Domain")
    browser.autocomplete?.post([FakeSuggestion(id: 20, contents: "Other"), FakeSuggestion(id: 21, contents: "More")])
    #expect(model.selection == 0)
  }

  /// A favicon that arrives later doesn't move the selection (command-bar
  /// spec, "Suggestions from Chromium's autocomplete").
  @Test func lateFaviconsKeepTheSelection() {
    let (browser, model, _) = open(.newTab)
    browser.autocomplete?.post(suggestions)
    model.moveSelection(by: 1)
    let withIcons = suggestions.map { suggestion in
      let copy = FakeSuggestion(
        id: suggestion.suggestionID, kind: suggestion.kind, contents: suggestion.contents,
        destination: suggestion.destination?.absoluteString)
      copy.icon = NSImage(size: NSSize(width: 16, height: 16))
      return copy
    }
    browser.autocomplete?.post(withIcons)
    #expect(model.selection == 1)
    #expect(model.selectedSuggestion?.icon != nil)
  }

  /// At most five rows, with the selection kept among them (command-bar
  /// spec, "Results with an empty query").
  @Test func listsAtMostFiveRows() {
    let (browser, model, _) = open(.newTab)
    browser.autocomplete?.post((1...8).map { FakeSuggestion(id: $0, kind: .openTab, contents: "Tab \($0)") })
    #expect(model.suggestions.map(\.suggestionID) == [1, 2, 3, 4, 5])
    model.moveSelection(by: -1)
    #expect(model.selection == 4)
  }

  /// Once an arrow key moved, the session holds the list, and only a row that's
  /// gone leaves: another's leaves the selection on its row, and the selected
  /// row's gives it, and the field, to the row in its place. No row comes in.
  @Test func anArrowKeyHoldsTheList() {
    let (browser, model, _) = open(.newTab)
    let tabs = (1...7).map {
      FakeSuggestion(id: $0, kind: .openTab, contents: "Tab \($0)", destination: "https://\($0).example/", hasTabMatch: true)
    }
    browser.autocomplete?.post(tabs)
    #expect(browser.autocomplete?.isHeld == false)
    model.moveSelection(by: 2)
    #expect(browser.autocomplete?.isHeld == true)
    browser.autocomplete?.post(tabs.filter { $0.suggestionID != 1 })
    #expect(model.suggestions.map(\.suggestionID) == [2, 3, 4, 5])
    #expect(model.selectedSuggestion?.suggestionID == 3)
    browser.autocomplete?.post(tabs.filter { ![1, 3].contains($0.suggestionID) })
    #expect(model.selectedSuggestion?.suggestionID == 4)
    #expect(model.fieldText == "https://4.example")
    // It becomes the first row, which stands for what was typed.
    browser.autocomplete?.post(Array(tabs.suffix(4)))
    #expect(model.selectedSuggestion?.suggestionID == 4)
    #expect(model.fieldText == "")
    model.setText("t")
    #expect(browser.autocomplete?.isHeld == false)
    browser.autocomplete?.post(tabs)
    #expect(model.suggestions.count == 5)
    #expect(model.selection == 0)
  }

  @Test func returnInNewTabModeOpensANewTab() {
    let (browser, model, closed) = open(.newTab)
    browser.autocomplete?.post(suggestions)
    model.moveSelection(by: 1)
    #expect(model.submit())
    #expect(browser.autocomplete?.opened.first?.suggestionID == 2)
    #expect(browser.autocomplete?.opened.first?.disposition == .newForegroundTab)
    #expect(browser.autocomplete?.isStopped == true)
    #expect(closed.value == true)
  }

  @Test func returnInCurrentTabModeNavigatesTheTab() {
    let (browser, model, _) = open(.currentTab, text: "https://example.com/")
    browser.autocomplete?.post(suggestions)
    model.submit()
    #expect(browser.autocomplete?.opened.first?.disposition == .currentTab)
  }

  /// Command+Return opens rows behind the page, one after another, and the bar
  /// stays as it is; Shift+Return then opens one in front.
  @Test func commandReturnKeepsTheBarOpen() {
    let (browser, model, closed) = open(.currentTab, text: "https://example.com/")
    model.setText("exa")
    browser.autocomplete?.post(suggestions)
    #expect(model.submit(.backgroundTab))
    model.moveSelection(by: 1)
    #expect(model.submit(.backgroundTab))
    #expect(closed.value == nil)
    #expect(browser.autocomplete?.isStopped == false)
    #expect(model.text == "exa")
    #expect(model.submit(.newTab))
    #expect(browser.autocomplete?.opened.map(\.suggestionID) == [1, 2, 2])
    #expect(
      browser.autocomplete?.opened.map(\.disposition) == [.newBackgroundTab, .newBackgroundTab, .newForegroundTab])
    #expect(closed.value == true)
  }

  /// Option+Return makes a split of the page and the row; with no page to split
  /// it's Return, and on a split page it closes the bar and says why.
  @Test func optionReturnMakesASplit() {
    let (browser, model, closed) = open(.currentTab, text: "https://example.com/", splitRoom: .room)
    browser.autocomplete?.post(suggestions)
    #expect(model.submit(.split))
    #expect(browser.autocomplete?.opened.first?.disposition == .split)
    #expect(closed.value == true)

    let (noPage, plain, _) = open(.newTab, splitRoom: .noPage)
    noPage.autocomplete?.post(suggestions)
    #expect(plain.submit(.split))
    #expect(noPage.autocomplete?.opened.first?.disposition == .newForegroundTab)

    let (split, full, fullClosed) = open(.newTab, splitRoom: .full)
    split.autocomplete?.post(suggestions)
    #expect(!full.submit(.split))
    #expect(split.autocomplete?.opened.isEmpty == true)
    #expect(fullClosed.value == false)
    #expect(fullClosed.splitWasFull)
  }

  @Test func escapeOpensNothing() {
    let (browser, model, closed) = open(.newTab)
    browser.autocomplete?.post(suggestions)
    model.cancel()
    #expect(browser.autocomplete?.opened.isEmpty == true)
    #expect(browser.autocomplete?.isStopped == true)
    #expect(closed.value == false)
    #expect(!model.submit())
  }

  @Test func returnWithoutSuggestionsDoesNothing() {
    let (_, model, closed) = open(.newTab)
    #expect(!model.submit())
    #expect(closed.value == nil)
  }

  @Test func tabEntersKeywordModeAndDeleteLeavesIt() {
    let (browser, model, _) = open(.newTab)
    model.setText("wiki")
    browser.autocomplete?.post([offer] + suggestions.dropFirst())
    #expect(model.offeredKeywordName == "Wikipedia")
    // Not while the arrow keys are on another row, even one with an engine.
    model.moveSelection(by: 2)
    #expect(model.offeredKeywordName == nil)
    #expect(!model.acceptKeyword())
    model.moveSelection(by: -2)
    #expect(model.offeredKeywordName == "Wikipedia")
    #expect(model.acceptKeyword())
    #expect(model.keywordName == "Wikipedia")
    #expect(model.text == "")
    #expect(browser.autocomplete?.keyword == "wiki")
    model.setText("Arc")
    #expect(browser.autocomplete?.queries.last == "Arc")
    model.setText("")
    #expect(model.deleteBackwardInEmptyField())
    #expect(model.keywordName == nil)
    #expect(model.text == "wiki")
  }

  /// Tab searches what follows the keyword, and Delete puts back what was typed
  /// for it: part of the keyword, or all of it, in the case it was typed
  /// (command-bar spec, "Site search from the start of a keyword").
  @Test(arguments: [("You", "", "You"), ("YouTube.com otters", "otters", "YouTube.com")])
  func deletePutsBackWhatWasTypedForTheKeyword(typed: String, searched: String, back: String) {
    let (browser, model, _) = open(.newTab)
    model.setText(typed)
    browser.autocomplete?.post([
      FakeSuggestion(id: 1, kind: .search, contents: typed, keyword: "youtube.com", keywordName: "YouTube")
    ])
    #expect(model.acceptKeyword())
    #expect(model.text == searched)
    #expect(browser.autocomplete?.queries.last == searched)
    model.setText("")
    #expect(model.deleteBackwardInEmptyField())
    #expect(model.text == back)
    #expect(browser.autocomplete?.queries.last == back)
  }

  /// Esc in a site search goes back to how the bar opened, and the next one
  /// closes it.
  @Test func escapeLeavesTheSiteSearchFirst() {
    let (browser, model, closed) = open(.currentTab, text: "https://example.com/")
    model.setText("wiki")
    browser.autocomplete?.post([offer])
    #expect(!model.escapeKeywordMode())
    #expect(model.acceptKeyword())
    model.setText("Arc")
    #expect(model.escapeKeywordMode())
    #expect(model.keywordName == nil)
    #expect(model.text == "https://example.com/")
    #expect(browser.autocomplete?.queries.last == "https://example.com/")
    #expect(closed.value == nil)
    #expect(!model.escapeKeywordMode())
  }

  /// The icon before the field says what Return opens (command-bar spec, "The
  /// icon before the field").
  @Test func theFieldsIconFollowsTheRow() {
    let icons = (0..<2).map { _ in NSImage(size: NSSize(width: 16, height: 16)) }
    let (browser, model, _) = open(.currentTab, text: "https://example.com/", pageIcon: icons[0])
    #expect(model.fieldIcon == .image(icons[0]))
    // Cleared, Return no longer opens the page.
    model.setText("")
    browser.autocomplete?.post([suggestions[1]])
    #expect(model.fieldIcon == .page)
    model.setText("exa")
    suggestions[1].icon = icons[1]
    browser.autocomplete?.post(suggestions)
    #expect(model.fieldIcon == .page)
    model.moveSelection(by: 1)
    #expect(model.fieldIcon == .image(icons[1]))
    model.moveSelection(by: 1)
    #expect(model.fieldIcon == .search)
    model.moveSelection(by: 1)
    #expect(model.fieldIcon == .page)
    // The pointer's row leaves it alone.
    model.hover(1)
    #expect(model.fieldIcon == .page)
    // An engine's own icon never shows there.
    model.setText("wiki")
    offer.keywordIcon = icons[1]
    browser.autocomplete?.post([offer])
    #expect(model.acceptKeyword())
    #expect(model.fieldIcon == .search)

    #expect(open(.currentTab, text: "https://example.com/").1.fieldIcon == .page)
    #expect(open(.newTab, pageIcon: icons[0]).1.fieldIcon == .search)
  }

  /// A known site's colour comes first, by the address searched, then the
  /// engine's icon's, which may load after Tab, then the accent.
  @Test func aSiteSearchHasItsSitesColour() throws {
    func color(_ search: String, _ icon: NSImage? = nil) -> NSColor {
      SiteSearchColor.color(searchURL: URL(string: search), icon: icon)
    }
    func icon(_ color: NSColor) -> NSImage {
      NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
        color.setFill()
        rect.fill()
        return true
      }
    }
    let red = color("https://www.youtube.com/results?search_query=x")
    #expect(red.redComponent == 1 && red.greenComponent == 0 && red.blueComponent == 0)
    #expect(color("https://de.wikipedia.org/w/index.php?search=x") == color("https://wikipedia.org/"))
    #expect(color("https://www.amazon.co.uk/s?k=x") == color("https://www.amazon.com/s?k=x"))
    #expect(color("https://www.google.com/maps/search/x") != .controlAccentColor)
    #expect(color("https://www.google.com/search?q=x") == .controlAccentColor)
    #expect(color("https://notx.com/?q=x") == .controlAccentColor)
    #expect(color("https://amazon.example.org/search?q=x") == .controlAccentColor)
    let own = "https://search.example/?q=x"
    #expect(color(own, icon(.black)) == .controlAccentColor)

    let (browser, model, _) = open(.newTab)
    model.setText("own")
    browser.autocomplete?.post([
      FakeSuggestion(id: 1, kind: .search, contents: "own", keyword: "own", keywordName: "Own", keywordSearch: own)
    ])
    #expect(model.siteSearchColor == nil)
    #expect(model.acceptKeyword())
    #expect(model.siteSearchColor == .controlAccentColor)
    browser.autocomplete?.keywordIcon = icon(NSColor(srgbRed: 0, green: 0.6, blue: 0.2, alpha: 1))
    browser.autocomplete?.post([])
    let green = try #require(model.siteSearchColor?.usingColorSpace(.sRGB))
    #expect(green.greenComponent > 0.5 && green.redComponent < 0.2)
  }

  @Test func tabWithoutAKeywordDoesNothing() {
    let (browser, model, _) = open(.newTab)
    browser.autocomplete?.post(suggestions)
    #expect(!model.acceptKeyword())
  }
}

/// Deleting suggestions with the × and Option+Command+Delete (command-bar
/// spec, "Deleting a suggestion").
@MainActor
struct CommandBarDeletionTests {
  let rows = [
    FakeSuggestion(id: 1, kind: .search, contents: "probe"),
    FakeSuggestion(id: 2, contents: "Probe One", canDelete: true),
    FakeSuggestion(id: 3, contents: "Probe Two", canDelete: true),
    FakeSuggestion(id: 4, contents: "Probe Three", canDelete: true),
  ]

  /// A command bar showing `rows`, whose fake session sends the list without
  /// the deleted row during the call, as Chromium does.
  func open() -> (FakeAutocomplete, CommandBarModel) {
    let browser = FakeBrowser()
    let model = CommandBarModel(mode: .newTab, browser: browser) { _ in }
    let session = browser.autocomplete!
    session.onDelete = { [unowned session] id in
      session.post(session.suggestions.filter { $0.suggestionID != id })
    }
    session.post(rows)
    return (session, model)
  }

  @Test func deletingReachesTheSession() {
    let (session, model) = open()
    #expect(model.delete(rows[2]))
    #expect(session.deleted == [3])
    #expect(model.suggestions.map(\.suggestionID) == [1, 2, 4])
  }

  @Test func aRowThatCantBeDeletedIsLeftAlone() {
    let (session, model) = open()
    #expect(!model.delete(rows[0]))
    #expect(!model.deleteSelected())
    #expect(session.deleted.isEmpty)
    #expect(model.suggestions.count == 4)
  }

  @Test func deletingTheSelectedRowSelectsTheOneInItsPlace() {
    let (_, model) = open()
    model.moveSelection(by: 2)
    #expect(model.deleteSelected())
    #expect(model.selection == 2)
    #expect(model.selectedSuggestion?.suggestionID == 4)
  }

  @Test func deletingTheLastRowSelectsTheNewLast() {
    let (_, model) = open()
    model.moveSelection(by: 3)
    #expect(model.deleteSelected())
    #expect(model.selection == 2)
    #expect(model.selectedSuggestion?.suggestionID == 3)
  }

  @Test func deletingAnotherRowKeepsTheSelection() {
    let (_, model) = open()
    model.moveSelection(by: 2)
    #expect(model.delete(rows[1]))
    #expect(model.selectedSuggestion?.suggestionID == 3)
    #expect(model.delete(rows[3]))
    #expect(model.selectedSuggestion?.suggestionID == 3)
  }

  @Test func typingAfterADeletionSelectsTheFirstRow() {
    let browser = FakeBrowser()
    let model = CommandBarModel(mode: .newTab, browser: browser) { _ in }
    let session = browser.autocomplete!
    session.post(rows)
    model.moveSelection(by: 2)
    // Chromium hasn't answered yet when the user types.
    #expect(model.deleteSelected())
    model.setText("probe t")
    session.post(Array(rows.prefix(3)))
    #expect(model.selection == 0)
  }
}

/// The lines at the tab list's edges show while rows are hidden past them.
struct TabListEdgesTests {
  @Test(arguments: [
    (0, 400, .bottom), (100, 500, [.top, .bottom]), (600, 1000, .top),
    // The slack below the last row hides none, and neither does a list pulled
    // past its ends.
    (608, 1008, .top), (-20, 380, .bottom), (0, 1000, []), (0, 1200, []),
    // Not laid out yet.
    (0, 0, []),
  ] as [(CGFloat, CGFloat, TabListEdges)])
  func rowsPastAnEdge(top: CGFloat, bottom: CGFloat, hidden: TabListEdges) {
    #expect(TabListTable.hiddenEdges(rowsHeight: 1000, visible: top...bottom) == hidden)
  }
}

/// The downloads button's ring follows the Dock's progress (sidebar spec,
/// "Download progress").
@MainActor
struct DownloadProgressTests {
  func ring(_ progress: DownloadProgress) -> Double? {
    let model = BrowserWindowModel(profileKind: .regular, sidebar: SidebarState())
    model.setDownloads([], progress: progress)
    return model.downloadProgress
  }

  @Test func noRingWithoutRunningDownloads() {
    #expect(ring(DownloadProgress(count: 0, isIndeterminate: false, fraction: 0)) == nil)
  }

  /// Those of unknown size are left out: an empty ring when that's all of them.
  @Test func unknownSizesAreLeftOut() {
    #expect(ring(DownloadProgress(count: 2, isIndeterminate: true, fraction: 0.4)) == 0.4)
    #expect(ring(DownloadProgress(count: 1, isIndeterminate: true, fraction: 0)) == 0)
  }

  @Test func unchangedProgressLeavesTheModelAlone() {
    let model = BrowserWindowModel(profileKind: .regular, sidebar: SidebarState())
    let progress = DownloadProgress(count: 1, isIndeterminate: false, fraction: 0.5)
    model.setDownloadProgress(progress)
    nonisolated(unsafe) var changed = false
    withObservationTracking {
      _ = model.downloadProgress
    } onChange: {
      changed = true
    }
    model.setDownloadProgress(progress)
    #expect(!changed)
    model.setDownloadProgress(DownloadProgress(count: 1, isIndeterminate: false, fraction: 0.6))
    #expect(changed)
  }

  @Test func ringShowsTheAppWideFraction() {
    #expect(ring(DownloadProgress(count: 2, isIndeterminate: false, fraction: 0.25)) == 0.25)
    #expect(ring(DownloadProgress(count: 1, isIndeterminate: false, fraction: 1.2)) == 1)
  }
}
