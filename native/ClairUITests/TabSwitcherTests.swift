// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

// MARK: Recent tabs (tab-switcher, "Recent tabs")

/// A window's recents, read through its controller as Chromium drives it.
@MainActor
struct RecentTabsTests {
  let window = PinWindow()

  private var recents: [String] {
    let tabs = window.controller.switcherTabs
    return window.controller.recentTabIDs.map { tabs[$0]?.title ?? "?\($0)" }
  }

  @Test func theyGoAcrossSpaces() {
    let home = window.browser.shownSpaceID
    let work = window.host.addSpaces("Work")[0]
    window.browser.addTab(title: "Recipes")
    window.browser.showSpace(work)
    window.browser.addTab(title: "Mail")
    // Home shows the tab last shown there.
    window.browser.showSpace(home)
    #expect(recents.prefix(2) == ["Recipes", "Mail"])
  }

  /// tab-switcher, "Another profile" and "Back to a profile": the recents are
  /// the shown Space's profile's, its favorites included, and each profile's
  /// order is kept while the window shows another.
  @Test func theyStayInTheShownProfile() throws {
    let home = window.browser.shownSpaceID
    let work = window.host.addSpaces("Work")[0]
    let studio = window.host.addSpaces("Studio")[0]
    window.host.setProfile(window.host.addProfile("Office"), forSpace: studio)
    let office = try #require(window.model.spaces.space(studio)?.profileID)
    window.browser.addTab(title: "Recipes")
    window.browser.openPin(window.host.addPin(url: "https://calendar.example/", title: "Calendar", inSpace: nil))
    window.browser.showSpace(work)
    window.browser.addTab(title: "Mail")
    let own = recents
    #expect(own == ["Mail", "Calendar", "Recipes"])

    window.browser.showSpace(studio)
    window.browser.addTab(title: "Invoices")
    window.browser.openPin(
      window.host.addPin(url: "https://chat.example/", title: "Chat", inSpace: nil, profile: office))
    #expect(recents.prefix(2) == ["Chat", "Invoices"])
    #expect(Set(recents).isDisjoint(with: ["Mail", "Calendar", "Recipes"]))

    window.browser.showSpace(home)
    #expect(Set(recents) == Set(own))
    #expect(recents.dropFirst().first == "Mail")
  }

  @Test func aPinnedTabLeavesWhenItsPageCloses() throws {
    window.browser.addTab(title: "News")
    let pinID = window.host.addPin(url: "https://mail.example/", title: "Mail")
    window.browser.openPin(pinID)
    window.browser.addTab(title: "Docs")
    #expect(recents == ["Docs", "Mail", "News"])
    window.controller.closeKeepingPin(pinID)
    #expect(recents == ["Docs", "News"])
  }

  /// A tab and its Peek are one entry (peek spec, "Ctrl+Tab across a Peek").
  @Test func aPeekCountsAsItsParent() throws {
    window.browser.addTab(title: "Docs")
    let mail = window.browser.addTab(title: "Mail")
    let peek = try #require(window.browser.openPeek(of: mail.tabID, title: "Peek"))
    window.browser.activate(tab: peek.tabID)
    #expect(recents == ["Mail", "Docs"])
    #expect(window.controller.recents.ids.first == mail.tabID)
  }

  /// A split is one entry, through its leading pane (split-view spec).
  @Test func aSplitCountsOnce() {
    let docs = window.browser.addTab(title: "Docs")
    let news = window.browser.addTab(title: "News")
    let mail = window.browser.addTab(title: "Mail")
    window.browser.split(tab: news.tabID, with: docs.tabID, side: .trailing)
    window.browser.activate(tab: news.tabID)
    window.browser.activate(tab: mail.tabID)
    window.browser.activate(tab: docs.tabID)
    #expect(window.controller.recentTabIDs == [news.tabID, mail.tabID])
  }

  @Test func aClosedTabLeaves() {
    let mail = window.browser.addTab(title: "Mail")
    window.browser.addTab(title: "Docs")
    window.browser.closeTabNow(mail.tabID)
    #expect(recents == ["Docs"])
  }

  /// tab-switcher, "Tabs opened in the background", "Two links": a tab opened in the background
  /// was missing from the recents until the window showed it.
  @Test func aBackgroundTabComesAfterTheShownOne() {
    window.browser.addTab(title: "Mail")
    window.browser.addTab(title: "Docs")
    window.browser.addTab(title: "News", activate: false)
    let recipes = window.browser.addTab(title: "Recipes", activate: false)
    #expect(recents == ["Docs", "Recipes", "News", "Mail"])
    window.browser.activate(tab: recipes.tabID)
    #expect(recents == ["Recipes", "Docs", "News", "Mail"])
  }

  /// tab-switcher, "Opened in another window".
  @Test func aTabOpenedInAnotherWindowStaysOut() {
    let w = SharedWindows()
    w.b.addTab(title: "News", activate: false)
    #expect(w.controllerA.recentTabIDs == [w.docs.tabID, w.notes.tabID])
  }

  /// Opening a tab isn't showing it: a page dragged onto itself is split with
  /// the tab shown before, never with one opened in the background since.
  @Test func openedTabsAreNotTheShownOnes() {
    let tabs: [TabID: any ClairTab] = [
      1: FakeTab(id: 1, title: "Mail"), 2: FakeTab(id: 2, title: "Docs"), 3: FakeTab(id: 3, title: "News"),
    ]
    var recents = RecentTabs([2, 1])
    recents.open(3, in: tabs)
    #expect(recents.ids == [2, 3, 1])
    #expect(recents.shownIDs == [2, 1])
    // One that's listed keeps its place.
    recents.open(1, in: tabs)
    #expect(recents.ids == [2, 3, 1])
    // Joined to a split with a tab the window showed, its row was shown.
    let split: [TabID: any ClairTab] = [
      1: FakeTab(id: 1, title: "Mail", splitPartnerID: 3), 2: FakeTab(id: 2, title: "Docs"),
      3: FakeTab(id: 3, title: "News", splitPartnerID: 1, isLeadingPane: true),
    ]
    var joined = recents
    joined.prune(in: split)
    #expect(joined.ids == [2, 3])
    #expect(joined.shownIDs == [2, 3])
    recents.show(3, in: tabs)
    #expect(recents.shownIDs == [3, 2, 1])
  }

  /// The still's placeholder is in no Space, and never enters the list.
  @Test func theStillsPlaceholderNeverEnters() {
    let w = SharedWindows()
    w.a.activate(tab: w.notes.tabID)
    w.a.activate(tab: w.docs.tabID)
    w.b.activate(tab: w.docs.tabID)
    #expect(w.controllerA.model.isShowingStill)
    #expect(w.controllerA.recentTabIDs == [w.docs.tabID, w.notes.tabID])
  }

  /// The incoming window of a profile swap takes the outgoing one's list.
  @Test func theIncomingWindowTakesTheList() {
    let mail = window.browser.addTab(title: "Mail")
    let docs = window.browser.addTab(title: "Docs")
    let other = FakeBrowser(host: window.host)
    let incoming = BrowserWindowController(browser: other, spaces: other.spaces)
    other.clairWindow = incoming
    incoming.shownSpaceDidChange(
      window.browser.shownSpaceID, from: window.browser.shownSpaceID, swappedInFor: window.browser.browserID)
    #expect(incoming.recentTabIDs.prefix(2) == [docs.tabID, mail.tabID])
  }

  /// A window restored at launch, first shown by a profile swap, keeps its
  /// active tab, so the engine reports none: that tab was missing from the
  /// recents, and Ctrl+Tab did nothing from the next tab opened.
  @Test func aSwappedInWindowsOwnTabEntersTheList() throws {
    window.browser.addTab(title: "Mail")
    let office = window.host.addProfile("Office")
    let studio = try #require(window.host.createSpace(named: "Studio", icon: nil, profile: office))
    let member = FakeBrowser(host: window.host)
    member.showSpace(studio)
    let invoices = member.addTab(title: "Invoices")
    let incoming = BrowserWindowController(browser: member, spaces: member.spaces)
    member.clairWindow = incoming
    incoming.shownSpaceDidChange(
      studio, from: window.browser.shownSpaceID, swappedInFor: window.browser.browserID)
    #expect(incoming.recentTabIDs == [invoices.tabID])
    let clients = member.addTab(title: "Clients")
    #expect(incoming.recentTabIDs == [clients.tabID, invoices.tabID])
  }

  @Test func rowsResolveFromThePeekAndTheTrailingPane() {
    let parent = FakeTab(id: 1, title: "Parent", peekID: 2)
    let peek = FakeTab(id: 2, title: "Peek", peekParentID: 1)
    let lead = FakeTab(id: 3, title: "Lead", splitPartnerID: 4, isLeadingPane: true)
    let trail = FakeTab(id: 4, title: "Trail", splitPartnerID: 3)
    let tabs: [TabID: any ClairTab] = [1: parent, 2: peek, 3: lead, 4: trail]
    #expect(RecentTabs.row(of: 2, in: tabs) == 1)
    #expect(RecentTabs.row(of: 4, in: tabs) == 3)
    #expect(RecentTabs.row(of: 3, in: tabs) == 3)
    #expect(RecentTabs.row(of: 9, in: tabs) == nil)
    var recents = RecentTabs([4, 1, 3, 9])
    recents.prune(in: tabs)
    #expect(recents.ids == [3, 1])
    let unknown = recents.show(9, in: tabs)
    #expect(!unknown)
    let fromPeek = recents.show(2, in: tabs)
    #expect(fromPeek)
    #expect(recents.ids == [1, 3])
  }
}

/// "Closing a tab from the switcher", with the window as the engine drives it.
@MainActor
struct SwitcherClosingTests {
  let window = PinWindow()

  private var recents: [TabID] { window.controller.recentTabIDs }

  /// A Today tab, a pinned one, whose pin stays, and a split, both of whose
  /// tabs close; the shown one's place in the recents goes to the tab the
  /// window shows next.
  @Test func theTabClosesAsItsRowDoes() throws {
    let mail = window.browser.addTab(title: "Mail")
    let news = window.browser.addTab(title: "News")
    let docs = window.browser.addTab(title: "Docs")
    let pinID = window.host.addPin(url: "https://calendar.example/", title: "Calendar")
    window.browser.openPin(pinID)
    let calendar = window.controller.model.activeTabID
    #expect(window.controller.shownRow == calendar)
    window.controller.closeFromSwitcher(calendar)
    #expect(window.model.spaces.pin(pinID)?.tabID == ClairTabIDNone)
    #expect(!recents.contains(calendar) && window.controller.shownRow == recents.first)
    window.browser.makeSplit(news.tabID, with: docs.tabID)
    let split = try #require(recents.first { [news.tabID, docs.tabID].contains($0) })
    window.controller.closeFromSwitcher(split)
    #expect(recents == [mail.tabID])
  }
}

// MARK: The switcher's state

struct SwitcherStateTests {
  let t0 = ContinuousClock.now
  let recents: [TabID] = [1, 2, 3, 4, 5, 6, 7]

  /// tab-switcher, "Seven recent tabs".
  @Test func ctrlTabOpensOnTheFirstFiveWithTheSecondSelected() {
    var state = SwitcherState()
    let r1 = state.open(recents: recents, forward: true, at: t0)
    #expect(r1)
    #expect(state.entries == [1, 2, 3, 4, 5])
    #expect(state.selectedTab == 2)
  }

  /// "Backwards".
  @Test func ctrlShiftTabSelectsTheLast() {
    var state = SwitcherState()
    state.open(recents: recents, forward: false, at: t0)
    #expect(state.selectedTab == 5)
  }

  /// "One tab", either way round and stepping, and none.
  @Test func itNeedsOneRecentTab() {
    var state = SwitcherState()
    for forward in [true, false] {
      let opened = state.open(recents: [1], forward: forward, at: t0)
      #expect(opened && state.entries == [1] && state.selectedTab == 1)
      state.step(forward: forward)
      #expect(state.selectedTab == 1)
      state.cancel()
    }
    let r3 = state.open(recents: [], forward: true, at: t0)
    #expect(!r3)
    #expect(!state.isOpen)
  }

  /// "Pointing at a card": the highlight follows the pointer, and the next key
  /// goes on from the keys' own card.
  @Test func theKeysKeepTheirPlaceUnderThePointer() {
    var state = SwitcherState()
    state.open(recents: recents, forward: true, at: t0)
    // Not before the panel shows.
    state.point(at: 3)
    #expect(state.selectedTab == 2)
    state.update(at: t0.advanced(by: .milliseconds(100)))
    state.point(at: 3)
    #expect(state.selectedTab == 4)
    state.step(forward: true)
    #expect(state.selectedTab == 3)
    state.point(at: 4)
    let chosen = state.commit(shown: 1)
    #expect(chosen == 5)
  }

  /// "The switcher stays open as a card's tab closes": the highlight stays in
  /// its place, or moves to the new last card, and the switcher closes with no
  /// card left. The cards that show another tab slide, not those before the
  /// closed one.
  @Test func theHighlightStaysAsACardCloses() {
    var state = SwitcherState()
    state.open(recents: recents, forward: true, at: t0)
    var changed = state.replaceEntries(with: [1, 3, 4, 5, 6, 7])
    #expect(state.entries == [1, 3, 4, 5, 6] && state.selectedTab == 3)
    #expect(changed == IndexSet(1...4))
    changed = state.replaceEntries(with: [1])
    #expect(state.selectedTab == 1 && changed.isEmpty)
    state.replaceEntries(with: [])
    #expect(!state.isOpen)
  }

  /// "Moving the selection": "Stepping" and "Wrapping".
  @Test func tabStepsAndWraps() {
    var state = SwitcherState()
    state.open(recents: recents, forward: true, at: t0)
    state.step(forward: true)
    #expect(state.selectedTab == 3)
    state.step(forward: true)
    state.step(forward: true)
    #expect(state.selectedTab == 5)
    state.step(forward: true)
    #expect(state.selectedTab == 1)
    state.step(forward: false)
    #expect(state.selectedTab == 5)
  }

  /// "Choosing a tab": the selected tab, and nothing for the shown one.
  @Test func releasingCtrlChoosesTheSelectedTab() {
    var state = SwitcherState()
    state.open(recents: recents, forward: true, at: t0)
    state.step(forward: true)
    let r4 = state.commit(shown: 1)
    #expect(r4 == 3)
    #expect(!state.isOpen)
    state.open(recents: recents, forward: true, at: t0)
    state.step(forward: false)
    let r5 = state.commit(shown: 1)
    #expect(r5 == nil)
    let r6 = state.commit(shown: 1)
    #expect(r6 == nil)
    // The first card isn't the shown tab when the window shows none.
    state.open(recents: [1], forward: true, at: t0)
    let r7 = state.commit(shown: nil)
    #expect(r7 == 1)
  }

  /// "A quick Ctrl+Tab shows no panel", "Holding Ctrl" and "Two quick Tabs".
  @Test func thePanelWaitsAHundredMilliseconds() {
    var state = SwitcherState()
    state.open(recents: recents, forward: true, at: t0)
    #expect(!state.isPanelShown)
    #expect(state.panelDeadline == t0.advanced(by: .milliseconds(100)))
    state.update(at: t0.advanced(by: .milliseconds(99)))
    #expect(!state.isPanelShown)
    state.update(at: t0.advanced(by: .milliseconds(100)))
    #expect(state.isPanelShown)
    #expect(state.panelDeadline == nil)
    // A quick tap: released before the panel is due.
    state.open(recents: recents, forward: true, at: t0)
    let r8 = state.commit(shown: 1)
    #expect(r8 == 2)
    #expect(!state.isPanelShown)
    // A second Tab within the delay shows it at once, on the third card.
    state.open(recents: recents, forward: true, at: t0)
    state.step(forward: true)
    #expect(state.isPanelShown && state.selectedTab == 3)
  }
}

// MARK: The keys and the pointer

/// A window the switcher sits over, standing in for the controller.
@MainActor
final class StubSwitcherHost: TabSwitcherHost {
  let switcherWindow = NSWindow(
    contentRect: CGRect(x: 100, y: 100, width: 1000, height: 700), styleMask: [.titled], backing: .buffered,
    defer: true)
  var switcherMayAct = true
  var recentTabIDs: [TabID] = [1, 2, 3, 4]
  var shownRow: TabID? = 1
  /// The tabs whose pages use the camera or the microphone.
  var recording: Set<TabID> = []
  private(set) var shown: [TabID] = []
  private(set) var closed: [TabID] = []
  /// When set, a tab the switcher closes stays open, as one whose page takes
  /// its time.
  var keepsClosedTabs = false
  private(set) var previewRequests: [TabID] = []
  /// When set, previews wait here instead of arriving at once.
  var holdsPreviews = false
  var heldPreviews: [(TabID, (NSImage?) -> Void)] = []
  /// How many times the switcher said it was about to open.
  private(set) var willOpen = 0

  init() {
    switcherWindow.isReleasedWhenClosed = false
  }

  func switcherWillOpen() { willOpen += 1 }

  func switcherCards(for entries: [TabID]) -> [SwitcherCard] {
    entries.map {
      SwitcherCard(
        id: $0, paneIDs: [$0], title: "Tab \($0)", favicons: [nil], label: "Tab \($0)",
        indicators: recording.contains($0) ? .camera : [])
    }
  }

  func requestSwitcherPreview(of tabID: TabID, size: NSSize, completion: @escaping (NSImage?) -> Void) {
    previewRequests.append(tabID)
    if holdsPreviews {
      heldPreviews.append((tabID, completion))
    } else {
      completion(NSImage(size: size))
    }
  }

  func showFromSwitcher(_ tabID: TabID) {
    shown.append(tabID)
  }

  func closeFromSwitcher(_ tabID: TabID) {
    closed.append(tabID)
    if !keepsClosedTabs { recentTabIDs.removeAll { $0 == tabID } }
  }
}

@MainActor
struct TabSwitcherKeyTests {
  let host = StubSwitcherHost()
  let switcher: TabSwitcher

  init() {
    switcher = TabSwitcher(host: host)
    // The panel's delay never ends on its own here; a second Tab shows it.
    switcher.wait = { _ in try? await Task.sleep(for: .seconds(3600)) }
    switcher.panel.movePointer(to: .zero)
    switcher.reducesMotion = { true }
  }

  private func key(
    _ code: UInt16, _ flags: NSEvent.ModifierFlags = [], type: NSEvent.EventType = .keyDown, repeat: Bool = false
  ) -> NSEvent {
    let characters = code == 48 ? "\t" : (code == 53 ? "\u{1b}" : "a")
    return NSEvent.keyEvent(
      with: type, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
      characters: characters, charactersIgnoringModifiers: characters, isARepeat: `repeat`, keyCode: code)!
  }

  private func flags(_ flags: NSEvent.ModifierFlags) -> NSEvent {
    NSEvent.keyEvent(
      with: .flagsChanged, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
      characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 59)!
  }

  @Test func ctrlTabIsTakenAndOtherKeysPassWhileClosed() {
    #expect(!switcher.handle(key(48)))
    #expect(!switcher.handle(key(0, .control)))
    #expect(!switcher.handle(key(48, [.control, .command])))
    #expect(!switcher.state.isOpen)
    #expect(switcher.handle(key(48, .control)))
    #expect(switcher.state.isOpen)
    // Its key-up goes no further either.
    #expect(switcher.handle(key(48, .control, type: .keyUp)))
    #expect(switcher.state.entries == [1, 2, 3, 4])
    #expect(host.previewRequests == [1, 2, 3, 4])
    switcher.cancel()
  }

  @Test func aPreviewFromAnEarlierOpeningIsDropped() {
    host.holdsPreviews = true
    switcher.handle(key(48, .control))
    let earlier = host.heldPreviews
    switcher.handle(key(53, .control))
    switcher.handle(flags([]))
    switcher.handle(key(48, .control))
    for (_, completion) in earlier {
      completion(NSImage(size: NSSize(width: 1, height: 1)))
    }
    #expect(switcher.panelModel.previews.isEmpty)
    let current = host.heldPreviews.dropFirst(earlier.count)
    for (_, completion) in current {
      completion(NSImage(size: NSSize(width: 2, height: 2)))
    }
    #expect(switcher.panelModel.previews.count == 4)
    #expect(switcher.panelModel.previews.values.allSatisfy { $0.size.width == 2 })
    switcher.cancel()
  }

  @Test func releasingCtrlShowsTheSelectedTab() {
    #expect(switcher.handle(key(48, .control)))
    #expect(!switcher.state.isPanelShown)
    #expect(!switcher.handle(flags([])))
    #expect(host.shown == [2])
    #expect(!switcher.state.isOpen)
  }

  @Test func tabStepsAndEscCancels() {
    switcher.handle(key(48, .control))
    #expect(switcher.handle(key(48, .control)))
    #expect(switcher.state.isPanelShown && switcher.state.selectedTab == 3)
    #expect(switcher.handle(key(48, [.control, .shift])))
    #expect(switcher.state.selectedTab == 2)
    // Any other key is swallowed while it's open.
    #expect(switcher.handle(key(0, .control)))
    #expect(switcher.handle(key(53, .control)))
    #expect(!switcher.state.isOpen)
    switcher.handle(flags([]))
    #expect(host.shown.isEmpty)
  }

  /// "Moving the selection", "Arrows and `".
  @Test(arguments: [(124, false, 3), (123, false, 1), (50, false, 1), (10, false, 1), (50, true, 3)])
  func arrowsAndGraveStep(code: UInt16, shift: Bool, selected: TabID) {
    switcher.handle(key(48, .control))
    #expect(switcher.handle(key(code, shift ? [.control, .shift] : .control)))
    #expect(switcher.state.isPanelShown && switcher.state.selectedTab == selected)
    switcher.cancel()
  }

  /// "Choosing a tab", "Return": one that repeats from before the switcher
  /// opened chooses nothing.
  @Test(arguments: [36, 76]) func returnShowsTheSelectedTab(code: UInt16) {
    switcher.handle(key(48, .control))
    #expect(switcher.handle(key(code, .control, repeat: true)))
    #expect(switcher.state.isOpen)
    #expect(switcher.handle(key(code, .control)))
    #expect(!switcher.state.isOpen)
    switcher.handle(flags([]))
    #expect(host.shown == [2])
  }

  /// "Closing a tab from the switcher": with Ctrl or Cmd, once however long
  /// the key is held, and the panel stays; the tab that fills the row gets a
  /// preview, and the others keep theirs.
  @Test(arguments: [NSEvent.ModifierFlags.control.rawValue, NSEvent.ModifierFlags([.control, .command]).rawValue])
  func wClosesTheHighlightedCardsTab(modifiers: UInt) {
    let modifiers = NSEvent.ModifierFlags(rawValue: modifiers)
    host.recentTabIDs = [1, 2, 3, 4, 5, 6]
    switcher.handle(key(48, .control))
    switcher.handle(key(48, .control))
    #expect(switcher.handle(key(13, modifiers)))
    #expect(switcher.handle(key(13, modifiers, repeat: true)))
    #expect(switcher.handle(key(13, modifiers.union(.shift))))
    #expect(host.closed == [3])
    #expect(switcher.state.isPanelShown && switcher.state.selectedTab == 4)
    #expect(switcher.panelModel.cards.map(\.id) == [1, 2, 4, 5, 6])
    #expect(host.previewRequests == [1, 2, 3, 4, 5, 6])
    switcher.handle(flags([]))
    #expect(host.shown == [4])
  }

  /// The first card's tab, the shown one, closes with the switcher open; one
  /// that takes its time to close, and says so later, has no card meanwhile.
  @Test func closingTheShownTabKeepsTheSwitcher() {
    host.keepsClosedTabs = true
    switcher.handle(key(48, .control))
    switcher.handle(key(123, .control))
    switcher.handle(key(13, .control))
    #expect(switcher.panelModel.cards.map(\.id) == [2, 3, 4])
    switcher.tabsDidChange(open: [2, 3, 4])
    #expect(switcher.state.isOpen)
    // The page asks before it closes, and the user stays on it.
    switcher.cancel()
    switcher.handle(key(48, .control))
    #expect(switcher.panelModel.cards.map(\.id) == [1, 2, 3, 4])
    switcher.cancel()
  }

  @Test func closingTheLastCardClosesTheSwitcher() {
    host.recentTabIDs = [1]
    switcher.handle(key(48, .control))
    switcher.handle(key(48, .control))
    #expect(switcher.handle(key(13, .control)))
    #expect(!switcher.state.isOpen && !switcher.panel.isVisible)
    switcher.handle(flags([]))
    #expect(host.shown.isEmpty)
  }

  /// "The cards slide as one closes", "Reduce Motion", and what slides
  /// without it: the later cards' contents, never the highlight.
  @Test(arguments: [false, true]) func theLaterCardsSlide(reducesMotion: Bool) {
    switcher.reducesMotion = { reducesMotion }
    switcher.handle(key(48, .control))
    switcher.handle(key(48, [.control, .shift]))
    switcher.handle(key(48, .control))
    switcher.handle(key(13, .control))
    let cards = switcher.panel.content.cardViews
    #expect(cards.map { $0.preview.layer?.animationKeys()?.isEmpty == false } == [false, !reducesMotion, !reducesMotion])
    #expect(cards.allSatisfy { $0.layer?.animationKeys() == nil })
    switcher.cancel()
  }

  private func middle(of card: Int) -> NSPoint {
    let view = switcher.panel.content.cardViews[card]
    return view.convert(NSPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
  }

  /// "Pointing at a card": a pointer that rests where the panel opens, or
  /// where a card closes, highlights nothing until it moves.
  @Test func thePointerHighlightsTheCardItMovesOnto() {
    switcher.handle(key(48, .control))
    switcher.handle(key(48, .control))
    switcher.pointerMoved(to: middle(of: 3))
    #expect(switcher.state.selectedTab == 3)
    switcher.panel.movePointer(to: NSPoint(x: 1, y: 0))
    switcher.pointerMoved(to: middle(of: 3))
    #expect(switcher.state.selectedTab == 4 && switcher.panelModel.selection == 3)
    // Between the cards and the panel's edge, the highlight stays.
    switcher.pointerMoved(to: NSPoint(x: 5, y: 100))
    #expect(switcher.state.selectedTab == 4)
    switcher.handle(key(13, .control))
    switcher.pointerMoved(to: middle(of: 0))
    #expect(switcher.state.selectedTab == 3)
    switcher.panel.movePointer(to: NSPoint(x: 2, y: 0))
    switcher.pointerMoved(to: middle(of: 1))
    switcher.handle(flags([]))
    #expect(host.shown == [2])
  }

  /// "Cancelling the switcher", "A click outside": also before the panel
  /// shows, and the click isn't taken; one on the panel beside the cards
  /// changes nothing.
  @Test func aClickOutsideCloses() {
    for type in [NSEvent.EventType.leftMouseDown, .rightMouseDown] {
      switcher.handle(key(48, .control))
      #expect(!switcher.press(type, at: NSPoint(x: 5, y: 5), in: host.switcherWindow))
      #expect(!switcher.state.isOpen)
    }
    switcher.handle(key(48, .control))
    switcher.handle(key(48, .control))
    #expect(!switcher.press(.leftMouseDown, at: NSPoint(x: 5, y: 5), in: switcher.panel))
    #expect(!switcher.press(.rightMouseDown, at: middle(of: 1), in: switcher.panel))
    #expect(switcher.state.isOpen)
    #expect(switcher.press(.leftMouseDown, at: middle(of: 1), in: switcher.panel))
    #expect(host.shown == [2])
  }

  @Test func clickingACardShowsItsTab() throws {
    switcher.handle(key(48, .control))
    switcher.handle(key(48, .control))
    let card = try #require(switcher.panel.content.cardViews.last)
    // In the panel's window, from its bottom left.
    let middle = card.convert(NSPoint(x: card.bounds.midX, y: card.bounds.midY), to: nil)
    #expect(switcher.click(at: middle))
    #expect(host.shown == [4])
    // Releasing Ctrl then changes nothing.
    switcher.handle(flags([]))
    #expect(host.shown == [4])
    #expect(!switcher.click(at: CGPoint(x: middle.x, y: 5)))
  }

  /// tab-switcher, "Clicking the dot": the card under it is chosen, also
  /// where the dot reaches past the preview.
  @Test func clickingACardsDotShowsItsTab() throws {
    host.recording = [3]
    switcher.handle(key(48, .control))
    switcher.handle(key(48, .control))
    let card = switcher.panel.content.cardViews[2]
    let dot = card.recordingDot
    #expect(!dot.isHidden)
    let edge = dot.convert(NSPoint(x: 2, y: dot.bounds.midY), to: nil)
    #expect(!card.preview.bounds.contains(card.preview.convert(edge, from: nil)))
    #expect(switcher.click(at: edge))
    #expect(host.shown == [3])
    #expect(!switcher.state.isOpen)
  }

  /// tab-switcher, "Recording stops while the panel shows": a card keeps what
  /// it had as the switcher opened, and the next opening reads it again.
  @Test func theDotIsSetAsTheSwitcherOpens() {
    host.recording = [2]
    switcher.handle(key(48, .control))
    switcher.handle(key(48, .control))
    #expect(switcher.panelModel.cards.map(\.isRecording) == [false, true, false, false])
    host.recording = []
    switcher.handle(key(48, .control))
    #expect(switcher.panelModel.cards.map(\.isRecording) == [false, true, false, false])
    switcher.handle(key(53, .control))
    switcher.handle(flags([]))
    switcher.handle(key(48, .control))
    #expect(switcher.panelModel.cards.map(\.isRecording) == [false, false, false, false])
    switcher.cancel()
  }

  /// A key held down before the switcher opened keeps its release: the
  /// switcher swallows its repeats, but its key-up goes on to the page.
  @Test func aKeyPressedBeforeKeepsItsRelease() {
    switcher.handle(key(48, .control))
    #expect(switcher.handle(key(125, .control, repeat: true)))
    switcher.handle(key(53, .control))
    #expect(!switcher.handle(key(125, type: .keyUp)))
    // Esc, pressed inside the switcher, has its release taken.
    #expect(switcher.handle(key(53, type: .keyUp)))
    // A key with Cmd, as Cmd+W, gets no release: a later press keeps its own.
    switcher.handle(key(48, .control))
    switcher.handle(key(0, [.control, .command]))
    switcher.handle(key(53, .control))
    #expect(!switcher.handle(key(0)))
    #expect(!switcher.handle(key(0, type: .keyUp)))
  }

  @Test func nothingHappensWhileADialogIsUp() {
    host.switcherMayAct = false
    #expect(!switcher.handle(key(48, .control)))
    #expect(!switcher.state.isOpen)
  }

  @Test func noRecentTabOpensNothingButCtrlTabIsStillTaken() {
    host.recentTabIDs = []
    #expect(switcher.handle(key(48, .control)))
    #expect(!switcher.state.isOpen)
  }

  /// Ctrl+Tab tells the window before the switcher opens, so that a folder's
  /// popover holding its keyboard goes first (a review finding).
  @Test func theWindowHearsBeforeItOpens() {
    switcher.handle(key(48, .control))
    #expect(host.willOpen == 1)
    #expect(switcher.state.isOpen)
  }

  @Test func theShownTabClosingCancels() {
    switcher.handle(key(48, .control))
    switcher.tabsDidChange(open: [2, 3, 4])
    #expect(!switcher.state.isOpen)
  }
}

// MARK: The panel's place

struct SwitcherLayoutTests {
  /// tab-switcher, "Five cards".
  static let fiveCards = CGSize(width: 940, height: 190)

  /// Kept on screen: a five-card panel over a narrow window at the screen's
  /// edge moves inside the visible frame, 40 from its sides, as Arc's does.
  @Test func itStaysOnScreen() {
    let visible = CGRect(x: 0, y: 0, width: 1920, height: 1050)
    let five = Self.fiveCards
    // Arc's probe window: 40 from the left, so about 29 right of centre.
    let left = SwitcherLayout.panelFrame(size: five, window: CGRect(x: 0, y: 30, width: 963, height: 976), visible: visible)
    #expect(left.minX == 40)
    #expect(left.midY == 518)
    // Centred while it stays 40 from the edge.
    let near = SwitcherLayout.panelFrame(size: five, window: CGRect(x: 30, y: 30, width: 964, height: 976), visible: visible)
    #expect(near.midX == 512)
    let right = SwitcherLayout.panelFrame(
      size: five, window: CGRect(x: 1500, y: 0, width: 420, height: 300), visible: visible)
    #expect(right.maxX == 1880)
    #expect(right.midY == 150)
    let low = SwitcherLayout.panelFrame(
      size: CGSize(width: 394, height: 190), window: CGRect(x: 0, y: -50, width: 600, height: 100), visible: visible)
    #expect(low.minY == 0)
    // Wider than the screen: its leading edge stays on it.
    let narrow = SwitcherLayout.panelFrame(
      size: five, window: CGRect(x: 0, y: 0, width: 800, height: 600), visible: CGRect(x: 0, y: 0, width: 800, height: 600))
    #expect(narrow.minX == 40)
  }
}

// MARK: Cards (tab-switcher, "Cards")

struct SwitcherCardTests {
  @Test func aRenamedTabReadsItsName() {
    let mail = FakeTab(id: 1, title: "Mail", name: "Inbox")
    let card = SwitcherCard.make(1, in: [1: mail])
    #expect(card?.title == "Inbox")
  }

  /// "A split's thumbnails": each as wide as its pane's share, whichever pane
  /// the row is; those of equal panes are equal.
  @Test func aSplitsThumbnailsFollowItsRatio() {
    func widths(_ ratio: Double, row: TabID = 1) -> [CGFloat]? {
      let news = FakeTab(id: 1, title: "News", splitPartnerID: 2, isLeadingPane: true, splitRatio: ratio)
      let docs = FakeTab(id: 2, title: "Docs", splitPartnerID: 1, splitRatio: ratio)
      return SwitcherCard.make(row, in: [1: news, 2: docs])?.pageSizes.map(\.width)
    }
    #expect(widths(0.5) == [73, 73])
    #expect(widths(0.7) == [102, 43.5])
    #expect(widths(0.7, row: 2) == [102, 43.5])
  }

  @Test func aSplitShowsBothPagesInPaneOrderWithNoTitle() {
    let news = FakeTab(id: 1, title: "News", splitPartnerID: 2, isLeadingPane: true)
    let docs = FakeTab(id: 2, title: "Docs", splitPartnerID: 1)
    let card = SwitcherCard.make(1, in: [1: news, 2: docs])
    #expect(card?.paneIDs == [1, 2])
    #expect(card?.title == "")
    #expect(card?.favicons.count == 2)
    #expect(card?.label == "News, Docs")
  }

  /// tab-switcher, "Recording dot on a card": the camera, the microphone or
  /// both, or a tab that's shared; not screen capture or location alone.
  @Test func theCameraOrTheMicrophoneRecords() {
    let cases: [(TabIndicators, Bool)] = [
      ([], false), (.camera, true), (.microphone, true), ([.camera, .microphone], true), (.screenCapture, false),
      (.location, false), ([.screenCapture, .microphone], true), (.shared, true),
    ]
    for (indicators, expected) in cases {
      let tab = FakeTab(id: 1, title: "Meeting", indicators: indicators)
      #expect(SwitcherCard.make(1, in: [1: tab])?.isRecording == expected, "\(indicators.rawValue)")
    }
  }

  /// A Peek's capture isn't its parent's, as on the tab's row.
  @Test func aRecordingPeekDoesntCount() {
    let mail = FakeTab(id: 1, title: "Mail", peekID: 2)
    let peek = FakeTab(id: 2, title: "Peek", indicators: .camera, peekParentID: 1)
    #expect(SwitcherCard.make(1, in: [1: mail, 2: peek])?.isRecording == false)
  }

  /// "Recording dot on a split's card": whichever pane records, or both.
  @Test func aSplitRecordsWhenEitherPageDoes() {
    for (leading, trailing) in [(false, false), (true, false), (false, true), (true, true)] {
      let news = FakeTab(
        id: 1, title: "News", indicators: leading ? .microphone : [], splitPartnerID: 2, isLeadingPane: true)
      let docs = FakeTab(id: 2, title: "Docs", indicators: trailing ? .camera : [], splitPartnerID: 1)
      let card = SwitcherCard.make(1, in: [1: news, 2: docs])
      #expect(card?.isRecording == (leading || trailing), "\(leading) \(trailing)")
    }
  }
}

// MARK: A favicon's drawing

struct FaviconDrawingTests {
  /// A 16 pt favicon of one colour, `inset` from its edges.
  private func icon(_ color: NSColor, inset: CGFloat = 4) -> NSImage {
    NSImage(size: NSSize(width: 16, height: 16), flipped: false) { place in
      color.setFill()
      place.insetBy(dx: inset, dy: inset).fill()
      return true
    }
  }

  /// "A favicon on a card": only a glyph of one near-black or near-white
  /// colour on nothing has a tone; not a coloured one, nor a filled square,
  /// which shows on any background.
  @Test func onlyAOneColourGlyphHasATone() {
    #expect(IconColor.glyphTone(of: icon(NSColor(white: 0.1, alpha: 1))) == .black)
    #expect(IconColor.glyphTone(of: icon(NSColor(white: 0.95, alpha: 1))) == .white)
    #expect(IconColor.glyphTone(of: icon(NSColor(white: 0.5, alpha: 1))) == nil)
    #expect(IconColor.glyphTone(of: icon(NSColor(srgbRed: 0.4, green: 0, blue: 0, alpha: 1))) == nil)
    #expect(IconColor.glyphTone(of: icon(NSColor(white: 0.1, alpha: 1), inset: 0)) == nil)
    #expect(IconColor.glyphTone(of: icon(.clear)) == nil)
  }

  /// A glyph takes the ink only where its own colour would be lost, and a
  /// filled square loses its corners and keeps its colour.
  @Test func onlyALostGlyphTakesTheInk() throws {
    func pixel(_ favicon: NSImage, onDark: Bool, x: Int = 8, y: Int = 8) throws -> NSColor {
      let bitmap = try #require(
        NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: 16, pixelsHigh: 16, bitsPerSample: 8, samplesPerPixel: 4,
          hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
      NSGraphicsContext.saveGraphicsState()
      defer { NSGraphicsContext.restoreGraphicsState() }
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
      FaviconDrawing.draw(
        favicon, in: NSRect(x: 0, y: 0, width: 16, height: 16), onDark: onDark,
        ink: NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1))
      return try #require(bitmap.colorAt(x: x, y: y))
    }
    let black = icon(NSColor(deviceWhite: 0, alpha: 1)), white = icon(NSColor(deviceWhite: 1, alpha: 1))
    #expect(try pixel(black, onDark: true).blueComponent > 0.9)
    #expect(try pixel(black, onDark: false).blueComponent < 0.1)
    #expect(try pixel(white, onDark: false).redComponent < 0.1)
    #expect(try pixel(white, onDark: true).redComponent > 0.9)
    let square = icon(NSColor(deviceWhite: 0, alpha: 1), inset: 0)
    #expect(try pixel(square, onDark: true).blueComponent < 0.1)
    #expect(try pixel(square, onDark: true, x: 0, y: 0).alphaComponent < 0.5)
  }
}

// MARK: The panel's content

/// The cards the panel draws from `TabSwitcherPanelModel`.
@MainActor
@Suite(.readsTheLayoutLogAfterEachTest)
struct TabSwitcherContentTests {
  let model = TabSwitcherPanelModel()
  let panel: TabSwitcherPanel

  init() {
    panel = TabSwitcherPanel(model: model)
  }

  private var content: TabSwitcherContentView { panel.content }

  private func card(
    _ id: TabID, _ title: String, panes: [TabID]? = nil, isRecording: Bool = false
  ) -> SwitcherCard {
    let panes = panes ?? [id]
    return SwitcherCard(
      id: id, paneIDs: panes, title: title, favicons: panes.map { _ in nil }, label: title,
      indicators: isRecording ? .camera : [])
  }

  /// Shows `cards` with `selection`, as the switcher does, with the panel
  /// at the size its content asks for.
  @discardableResult
  private func show(_ cards: [SwitcherCard], selection: Int) -> TabSwitcherContentView {
    model.cards = cards
    model.selection = selection
    panel.setFrame(CGRect(origin: .zero, size: content.panelSize()), display: false)
    content.layoutSubtreeIfNeeded()
    return content
  }

  /// tab-switcher, "Switcher panel": previews 158 points wide with 24 between
  /// them and 27 of padding each side, 190 points high; "Five cards" is 940 by
  /// 190.
  @Test(arguments: [(1, 212), (5, 940)])
  func thePanelIsAsBigAsItsCards(cards: Int, width: Double) {
    let content = show((1...cards).map { card(TabID($0), "Tab \($0)") }, selection: 0)
    let size = content.panelSize()
    #expect(nearly(size.width, width, in: content) && nearly(size.height, 190, in: content), "\(size)")
    #expect(nearly(panel.frame.width, width, in: content))
  }

  /// Each card is its preview with the highlight's 12 pt around it and the
  /// label's room below, the cards side by side from 15 pt in, so the
  /// previews are 27 pt from the panel's edge and 24 pt apart.
  @Test func eachCardsHighlightIsTwelvePointsAroundItsPreview() {
    let content = show([card(1, "One"), card(2, "Two"), card(3, "Three")], selection: 1)
    let cards = content.cardViews
    for (index, view) in cards.enumerated() {
      let frame = content.convert(view.bounds, from: view)
      let preview = content.convert(view.preview.bounds, from: view.preview)
      #expect(nearly(frame.minX, 15 + CGFloat(index) * 182, in: content), "\(frame)")
      #expect(nearly(frame.minY, 16, in: content) && nearly(frame.height, 158, in: content), "\(frame)")
      #expect(nearly(preview.minX - frame.minX, 12, in: content) && nearly(frame.maxX - preview.maxX, 12, in: content))
      #expect(nearly(preview.minY - frame.minY, 12, in: content))
      #expect(nearly(preview.width, 158, in: content) && nearly(preview.height, 105, in: content))
    }
    #expect(content.card(at: content.convert(NSPoint(x: 20, y: 100), to: nil)) == 0)
    #expect(content.card(at: content.convert(NSPoint(x: 200, y: 100), to: nil)) == 1)
    #expect(content.card(at: content.convert(NSPoint(x: 5, y: 100), to: nil)) == nil)
    #expect(content.card(at: content.convert(NSPoint(x: 200, y: 180), to: nil)) == nil)
  }

  @Test func eachCardIsAButtonWithItsLabelAndSelection() {
    let content = show([card(1, "One"), card(2, "Two"), card(3, "Three")], selection: 1)
    #expect(content.accessibilityIdentifier() == "clair.tabSwitcher")
    #expect(content.accessibilityRole() == .group)
    #expect(content.cardViews.map { $0.accessibilityLabel() } == ["One", "Two", "Three"])
    #expect(content.cardViews.map { $0.isAccessibilitySelected() } == [false, true, false])
    for card in content.cardViews {
      #expect(card.accessibilityIdentifier() == "clair.tabSwitcherCard")
      #expect(card.accessibilityRole() == .button)
      // Its favicon isn't an element: `clair.tabFavicon` is the sidebar's.
      #expect(card.accessibilityChildren()?.isEmpty == true)
      #expect(card.title.isAccessibilityElement() == false)
    }
    #expect(content.cardViews[1].title.textColor == TabSwitcherCardView.selectedTitleColor)
    #expect(content.cardViews[0].title.textColor == TabSwitcherCardView.titleColor)
  }

  /// The favicon and the title start 2 pt in from the preview's leading edge,
  /// 8 pt apart, however long the title; a long one is cut short with an
  /// ellipsis inside the preview's width.
  @Test func theLabelStartsAtThePreviewsEdgeAndALongTitleIsCutShort() throws {
    let long = String(repeating: "A long title ", count: 8)
    let content = show([card(1, "One"), card(2, long)], selection: 0)
    for view in content.cardViews {
      let icon = try #require(view.icons.first)
      let iconFrame = view.convert(icon.bounds, from: icon)
      let text = view.convert(view.title.alignmentRect(forFrame: view.title.bounds), from: view.title)
      #expect(nearly(text.minX - iconFrame.maxX, 8, in: view), "\(iconFrame) \(text)")
      #expect(nearly(iconFrame.minX - view.preview.frame.minX, 2, in: view), "\(iconFrame)")
      #expect(text.maxX <= view.preview.frame.maxX + 0.5)
      // In the middle of the 41 pt below the preview: the row is placed on
      // the window's pixels, and the icon in it again, so at 1x the two
      // roundings can put it more than a pixel from the quarter point.
      let room = view.preview.frame.maxY + SwitcherLayout.labelHeight / 2
      #expect(abs(iconFrame.midY - room) <= 2 * onePixel(of: view) + 0.001, "\(iconFrame.midY) for \(room)")
    }
    #expect(content.cardViews[1].title.lineBreakMode == .byTruncatingTail)
  }

  /// A view laid out by constraints with one card to the most the switcher
  /// shows.
  @Test(arguments: [1, 5])
  func itsLayoutIsSound(cards: Int) {
    #expect(SwitcherState.maxCards == 5)
    let model = TabSwitcherPanelModel()
    model.cards = (1...cards).map { card(TabID($0), $0 == 2 ? "" : "Tab \($0)", panes: $0 == 2 ? [2, 3] : nil) }
    let content = TabSwitcherContentView(model: model)
    let size = content.panelSize()
    expectSoundLayout(of: content, sizes: [size])
    model.cards = model.cards.map { card($0.id, $0.title, panes: $0.paneIDs, isRecording: true) }
    expectSoundLayout(of: content, sizes: [size])
  }

  // MARK: The recording dot

  /// tab-switcher, "Recording dot on a card": its centre is 4 pt in from the
  /// preview's leading and top edges, over the preview and its border, on a
  /// split's card too; the other cards show none.
  @Test func theDotIsOnThePreviewsCorner() throws {
    let content = show(
      [card(1, "One"), card(2, "Two", isRecording: true), card(3, "", panes: [3, 4], isRecording: true)], selection: 1)
    #expect(content.cardViews.map { $0.recordingDot.isHidden } == [true, false, false])
    for view in content.cardViews.dropFirst() {
      let dot = view.recordingDot
      #expect(dot.style == .card)
      #expect(nearly(dot.frame.width, 20, in: view) && nearly(dot.frame.height, 20, in: view))
      #expect(nearly(dot.frame.midX - view.preview.frame.minX, 4, in: view), "\(dot.frame)")
      #expect(nearly(dot.frame.midY - view.preview.frame.minY, 4, in: view), "\(dot.frame)")
      #expect(view.bounds.contains(dot.frame))
      #expect(view.subviews.last === dot)
    }
  }

  /// The preview, the favicon, the title, the card and the panel keep their
  /// places with the dot.
  @Test func theDotMovesNothing() {
    func frames(isRecording: Bool) -> [NSRect] {
      let cards = [
        card(1, "One", isRecording: isRecording), card(2, "", panes: [2, 3], isRecording: isRecording),
      ]
      let content = show(cards, selection: 0)
      return [panel.frame] + content.cardViews.flatMap { view in
        [view.frame, view.preview.frame, view.convert(view.title.bounds, from: view.title)]
          + view.icons.map { view.convert($0.bounds, from: $0) }
      }
    }
    let without = frames(isRecording: false)
    #expect(frames(isRecording: true) == without)
    #expect(without.count == 10)
  }

  /// The dot follows the cards with nothing telling it, on a card view that's
  /// kept, and stays where it is as the preview arrives.
  @Test func theDotFollowsTheModel() {
    let content = show([card(1, "One"), card(2, "Two")], selection: 1)
    let view = content.cardViews[1]
    #expect(view.recordingDot.isHidden)
    model.cards = [card(1, "One"), card(2, "Two", isRecording: true)]
    content.layoutSubtreeIfNeeded()
    #expect(content.cardViews[1] === view)
    #expect(!view.recordingDot.isHidden && content.cardViews[0].recordingDot.isHidden)
    let place = view.recordingDot.frame
    model.previews[2] = NSImage(size: NSSize(width: 158, height: 105))
    content.layoutSubtreeIfNeeded()
    #expect(!view.recordingDot.isHidden && view.recordingDot.frame == place)
    model.cards = [card(1, "One"), card(2, "Two")]
    content.layoutSubtreeIfNeeded()
    #expect(content.cardViews[1] === view && view.recordingDot.isHidden)
  }

  /// "VoiceOver reads a card's recording dot": as the card's value, after its
  /// title, and not as an element of its own.
  @Test func voiceOverReadsTheDotAsTheCardsValue() {
    let content = show([card(1, "Docs"), card(2, "Meeting", isRecording: true)], selection: 1)
    #expect(content.cardViews.map { $0.accessibilityLabel() } == ["Docs", "Meeting"])
    #expect(content.cardViews[0].accessibilityValue() == nil)
    #expect(
      content.cardViews[1].accessibilityValue() as? String == "This tab is using your camera or microphone")
    #expect(content.cardViews[1].accessibilityChildren()?.isEmpty == true)
    model.cards = [card(1, "Docs"), card(2, "Meeting")]
    content.layoutSubtreeIfNeeded()
    #expect(content.cardViews[1].accessibilityValue() == nil)
  }

  /// The cards follow the model with nothing telling them, in the next
  /// layout pass.
  @Test func theCardsFollowTheModel() {
    let content = show([card(1, "One"), card(2, "Two")], selection: 1)
    let views = content.cardViews
    model.selection = 0
    content.layoutSubtreeIfNeeded()
    #expect(content.cardViews.map { $0.isAccessibilitySelected() } == [true, false])
    #expect(content.cardViews[0].title.textColor == TabSwitcherCardView.selectedTitleColor)
    // The cards are kept as the selection moves.
    #expect(zip(content.cardViews, views).allSatisfy { $0 === $1 })
    model.cards = [card(1, "One"), card(2, "Second"), card(3, "Three")]
    content.layoutSubtreeIfNeeded()
    #expect(content.cardViews.count == 3)
    #expect(content.cardViews[1].title.stringValue == "Second")
    #expect(content.cardViews[1] === views[1])
  }

  @Test func aPreviewReplacesThePlaceholderInPlace() throws {
    let content = show([card(1, "One"), card(2, "Two")], selection: 1)
    let page = try #require(content.cardViews[1].preview.pages.first)
    #expect(page.preview == nil)
    let image = NSImage(size: NSSize(width: 158, height: 105))
    model.previews[2] = image
    content.layoutSubtreeIfNeeded()
    #expect(content.cardViews[1].preview.pages.first === page)
    #expect(page.preview === image)
  }

  @Test func aSplitsCardShowsItsTwoPagesAndFavicons() throws {
    let content = show([card(1, "One"), card(2, "", panes: [2, 3])], selection: 1)
    let split = content.cardViews[1]
    #expect(split.preview.pages.count == 2)
    #expect(split.icons.count == 2)
    #expect(split.title.isHidden)
    // Two thumbnails in the frame, 4 pt in and about 4 apart, each over its
    // favicon.
    let first = try #require(split.preview.pages.first), second = try #require(split.preview.pages.last)
    #expect(nearly(first.frame.minX, 4, in: split) && nearly(second.frame.maxX, 154, in: split))
    #expect(nearly(first.frame.width, 73, in: split) && nearly(second.frame.width, 73, in: split))
    #expect(nearly(first.frame.minY, 4, in: split) && nearly(first.frame.maxY, 101, in: split))
    let tabIcon = try #require(content.cardViews[0].icons.first)
    let row = content.convert(tabIcon.bounds, from: tabIcon).midY
    for (icon, page) in zip(split.icons, split.preview.pages) {
      let iconFrame = split.convert(icon.bounds, from: icon), pageFrame = split.convert(page.bounds, from: page)
      #expect(nearly(iconFrame.midX, pageFrame.midX, in: split), "\(iconFrame) \(pageFrame)")
      #expect(nearly(content.convert(iconFrame, from: split).midY, row, in: content))
    }
    // The same view, for a single tab: its page fills the preview again.
    model.cards = [card(1, "One"), card(4, "Four")]
    content.layoutSubtreeIfNeeded()
    #expect(content.cardViews[1] === split && split.icons.count == 1 && !split.title.isHiddenOrHasHiddenAncestor)
    #expect(split.preview.pages.map(\.frame) == [split.preview.bounds])
  }

  /// "What a split's thumbnail shows": the page's top, filling the thumbnail;
  /// a taller page loses its bottom, and a wider one its two sides equally.
  @Test func aPageFillsItsThumbnailFromItsTop() {
    let room = CGRect(x: 0, y: 0, width: 72, height: 96)
    #expect(SwitcherPreviewView.imageFrame(aspect: 0.5, in: room) == CGRect(x: 0, y: 0, width: 72, height: 144))
    #expect(SwitcherPreviewView.imageFrame(aspect: 1.5, in: room) == CGRect(x: -36, y: 0, width: 144, height: 96))
  }
}
