// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// Whether the browser controls show in a toolbar above the page or in the
/// sidebar. On unless the user turned it off; windows observe it, so a change
/// reaches every open window at once.
struct ToolbarPreference {
  static let key = "ClairShowsToolbar"
  /// Whether the toolbar shows a page's full URL, not only its host: off
  /// unless the user turned it on.
  static let fullURLKey = "ClairShowsFullURLInToolbar"

  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    defaults.register(defaults: [Self.key: true])
  }

  var isOn: Bool {
    get { defaults.bool(forKey: Self.key) }
    nonmutating set { defaults.set(newValue, forKey: Self.key) }
  }

  var showsFullURL: Bool {
    get { defaults.bool(forKey: Self.fullURLKey) }
    nonmutating set { defaults.set(newValue, forKey: Self.fullURLKey) }
  }

  /// The View menu's and the context menus' titles for the change.
  static func menuTitle(isOn: Bool) -> String {
    isOn
      ? String(
        localized: "Hide Toolbar", bundle: #bundle,
        comment: "View menu and page menu item. Hides the toolbar above the page, moving its buttons to the sidebar.")
      : String(
        localized: "Show Toolbar", bundle: #bundle,
        comment: "View menu and page menu item. Shows the toolbar above the page.")
  }

  /// The toolbar's context menu's titles for the change.
  static func fullURLMenuTitle(isOn: Bool) -> String {
    isOn
      ? String(
        localized: "Hide Full URL", bundle: #bundle,
        comment: "Toolbar context menu item. Makes the toolbar show only the host of the page's address.")
      : String(
        localized: "Show Full URL", bundle: #bundle,
        comment: "Toolbar context menu item. Makes the toolbar show the page's whole address, not only its host.")
  }
}

/// Where a window's browser controls show: the one rule every view follows,
/// so split view only has to change the pane count.
struct PageHeaderPolicy: Equatable {
  /// Whether each pane shows a header above its page.
  let panesShowHeader: Bool
  /// Whether a Peek shows its own toolbar, which a developer mode page's bar
  /// under it doesn't bring.
  let peekShowsToolbar: Bool
  /// Whether the sidebar shows the URL field and the pinned extensions: while
  /// the toolbar is off, a split's pane headers included, as in Arc, so the
  /// sidebar doesn't shift as the user moves between a split and other tabs.
  let sidebarShowsURLField: Bool
  /// Whether the sidebar's top row holds buttons, the hide-sidebar button
  /// first: beside the URL field, and as in Arc beside a developer mode page
  /// outside a split, whatever the toolbar preference, while the sidebar is
  /// shown.
  let sidebarShowsButtons: Bool
  /// Whether back, forward and reload are among them: not in a split, whose
  /// pane headers hold them.
  let sidebarShowsNavigation: Bool
  /// The pane whose header leads with the sidebar toggle, if any: the
  /// leading pane, while the sidebar's top row doesn't hold the toggle, or
  /// is hidden beside a developer bar.
  let togglePane: Int?
  /// Whether a developer bar holds back, forward and reload: a pane's always,
  /// and a page's while the sidebar, which holds them otherwise, is hidden.
  let developerBarShowsNavigation: Bool

  /// `isDeveloperPage` is whether the one page shown is in developer mode; in
  /// a split it changes nothing here. A sidebar revealed is hidden: it has
  /// the top row it has over any page, so the row stays as the user goes
  /// between tabs in it.
  init(showsToolbar: Bool, paneCount: Int, isDeveloperPage: Bool = false, isSidebarHidden: Bool = false) {
    let isSplit = paneCount > 1
    let isDeveloperPage = isDeveloperPage && !isSplit
    panesShowHeader = showsToolbar || isSplit || isDeveloperPage
    peekShowsToolbar = showsToolbar || isSplit
    sidebarShowsURLField = !showsToolbar
    sidebarShowsButtons = !showsToolbar || isDeveloperPage && !isSidebarHidden
    sidebarShowsNavigation = sidebarShowsButtons && !isSplit
    togglePane = (isDeveloperPage ? isSidebarHidden : showsToolbar) ? 0 : nil
    developerBarShowsNavigation = isSplit || isSidebarHidden
  }
}
