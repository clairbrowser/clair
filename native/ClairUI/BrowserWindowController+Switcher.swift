// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The window's recent tabs and Ctrl+Tab's switcher.
extension BrowserWindowController: TabSwitcherHost {
  /// Every tab the window can show, by ID: every Space's tabs, pinned tabs
  /// and favorites, of every profile, as the recents are kept across Spaces
  /// and follow a profile swap; an incognito, guest or blank window's own.
  var switcherTabs: [TabID: any ClairTab] { switcherTabs(ofProfile: nil) }

  /// The tabs of `switcherTabs` of one profile, or of every one for nil.
  private func switcherTabs(ofProfile profileID: ProfileID?) -> [TabID: any ClairTab] {
    var tabs: [TabID: any ClairTab] = [:]
    let spaces = model.spaces
    if model.showsSpaces {
      for space in spaces.spaces where profileID == nil || space.profileID == profileID {
        for tab in spaces.tabs(inSpace: space.spaceID) { tabs[tab.tabID] = tab }
        for pin in spaces.pins(inSpace: space.spaceID) {
          for tab in pin.tabs { tabs[tab.tabID] = tab }
        }
      }
      for profile in spaces.profiles where profileID == nil || profile.profileID == profileID {
        for pin in spaces.favorites(ofProfile: profile.profileID) {
          for tab in pin.tabs { tabs[tab.tabID] = tab }
        }
      }
    }
    // The window's own, as last reported.
    for tab in model.allTabs { tabs[tab.tabID] = tab }
    return tabs
  }

  /// The window showed another tab; its row moves to the front, or waits for
  /// the list that adds it. The still's placeholder never comes.
  func noteShownTab() {
    let tabID = model.activeTabID
    guard tabID != ClairTabIDNone else { return }
    pendingRecent = recents.show(tabID, in: switcherTabs) ? ClairTabIDNone : tabID
  }

  /// A tab opened in the window, maybe in the background, where nothing else
  /// would bring it into the recents until the window shows it.
  func tabDidOpen(_ tabID: TabID) {
    recents.open(tabID, in: switcherTabs)
    model.openedTab = tabID
    model.pageColors.tabOpened(tabID)
  }

  /// Tabs or pins changed somewhere: closed pages leave the recents, and
  /// the switcher closes when the shown tab did. The player cards span every
  /// Space as the recents do, so they follow the same tabs.
  func recentTabsChanged() {
    let tabs = switcherTabs
    model.mediaPlayers.tabsChanged(Array(tabs.values))
    recents.prune(in: tabs)
    if pendingRecent != ClairTabIDNone, pendingRecent == model.activeTabID, recents.show(pendingRecent, in: tabs) {
      pendingRecent = ClairTabIDNone
    }
    tabSwitcher.tabsDidChange(open: Set(tabs.keys))
  }

  // MARK: TabSwitcherHost

  var switcherWindow: NSWindow { browserWindow }

  var switcherMayAct: Bool {
    // Also while a folder's popover has the keyboard for the window.
    browser != nil && browserWindow.isKeyForHover && dialogs.showing == nil && browserWindow.attachedSheet == nil
  }

  func switcherWillOpen() {
    // Before the switcher opens: the keyboard coming back to the window as
    // the popover goes would cancel it.
    folderPopover.dismiss()
  }

  /// The recents as the rows they are now: a tab that joined a split since
  /// counts as the split, which a tab's own update, not a list's, says. Only
  /// the shown Space's profile's, as in Arc: another profile's stay in
  /// `recents` for when the window shows it again.
  var recentTabIDs: [TabID] {
    recents.prune(in: switcherTabs)
    guard let profileID = model.profileID else { return recents.ids }
    let tabs = switcherTabs(ofProfile: profileID)
    return recents.ids.filter { tabs[$0] != nil }
  }

  /// Its Peek's and its split's other tab are the row's too.
  var shownRow: TabID? {
    RecentTabs.row(of: model.isShowingStill ? model.stillTabID : model.activeTabID, in: switcherTabs)
  }

  func switcherCards(for entries: [TabID]) -> [SwitcherCard] {
    let tabs = switcherTabs
    return entries.compactMap { SwitcherCard.make($0, in: tabs) }
  }

  func requestSwitcherPreview(of tabID: TabID, size: NSSize, completion: @escaping (NSImage?) -> Void) {
    guard let browser else {
      completion(nil)
      return
    }
    browser.requestPreview(of: tabID, size: size, completion: completion)
  }

  func showFromSwitcher(_ tabID: TabID) {
    browser?.show(tab: tabID)
  }

  func closeFromSwitcher(_ tabID: TabID) {
    guard let tab = switcherTabs[tabID] else { return }
    if tab.splitPartnerID != ClairTabIDNone {
      browser?.closeSplit(of: tabID)
    } else {
      browser?.close(tab: tabID)
    }
  }
}
