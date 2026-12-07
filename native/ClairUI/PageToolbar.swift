// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Which of the toolbar's groups a page header shows (add-page-toolbar D4,
/// add-split-view D9).
enum PageHeaderContent: Equatable {
  /// The tab's toolbar: everything, with the split button at the trailing
  /// end.
  case tab
  /// A Peek's: back, forward, reload, the link icon and the host.
  case peek
  /// A split's pane's header: the sidebar toggle with `toggle` (the leading
  /// pane's, while the toolbar preference is on), back, forward, the link
  /// icon, the host and ×; with `expanded`, while the pane is focused or
  /// under the pointer, also reload, the split button, site controls, pinned
  /// extensions and indicators.
  case pane(leading: Bool, toggle: Bool, expanded: Bool)

  /// The leading controls that always show before reload.
  var leadingCount: Int {
    switch self {
    case .tab: 3
    case .peek: 2
    case .pane(_, let toggle, _): toggle ? 3 : 2
    }
  }
  var showsSidebarToggle: Bool { leadingCount == 3 }
  var showsReload: Bool {
    if case .pane(_, _, let expanded) = self { return expanded }
    return true
  }
  private var showsAll: Bool {
    switch self {
    case .tab: true
    case .peek: false
    case .pane(_, _, let expanded): expanded
    }
  }
  var showsSiteControls: Bool { showsAll }
  var showsExtensions: Bool { showsAll }
  var showsIndicators: Bool { showsAll }
  var showsSplitButton: Bool { showsAll }
  var showsClose: Bool {
    if case .pane = self { return true }
    return false
  }
  /// The trailing controls that always show, from the trailing edge: ×, the
  /// split button and the site controls, as each shows.
  var trailingFixedCount: Int {
    (showsClose ? 1 : 0) + (showsSplitButton ? 1 : 0) + (showsSiteControls ? 1 : 0)
  }

  var identifier: String {
    switch self {
    case .tab: "clair.toolbar"
    case .peek: "clair.peekToolbar"
    case .pane(let leading, _, _): "clair.paneToolbar.\(leading ? 0 : 1)"
    }
  }

  /// What VoiceOver calls the header.
  var label: String {
    switch self {
    case .tab:
      String(
        localized: "Toolbar", bundle: #bundle,
        comment: """
          The toolbar above the page: VoiceOver's name for it, and its choice in Settings › General › Location \
          bar.
          """)
    case .peek:
      String(
        localized: "Peek toolbar", bundle: #bundle,
        comment: "VoiceOver label of the toolbar above a Peek, the preview of a link opened over the page.")
    case .pane:
      String(
        localized: "Pane toolbar", bundle: #bundle,
        comment: "VoiceOver label of the toolbar above one page of a split view.")
    }
  }

  /// The trailing slots of the controls that always show, from the edge:
  /// ×, then the split button, then the site controls (add-split-view D9).
  var closeSlot: Int { 0 }
  var splitSlot: Int { showsClose ? 1 : 0 }
  var siteControlsSlot: Int { splitSlot + (showsSplitButton ? 1 : 0) }
}

/// Which page header a toolbar shows: a page's, which is a split's pane
/// while split, or a Peek's.
enum PageHeaderSlot: Equatable {
  /// The card of a split's pane by its index; the first is the single
  /// page's card outside a split.
  case pane(Int)
  case peek
}

/// The site-controls button that opened the Site Control Center: the
/// sidebar's, or a page header's by its pane (migrate-window-to-appkit D12).
enum SiteControlCenterPlace: Equatable {
  case sidebar
  case pane(Int)
}

/// The toolbar's fills (add-page-toolbar D4): Arc's fixed grey, the line
/// over the page's top row, about 5% black, and the host's background under
/// the pointer.
enum ToolbarFill {
  static let background = NSColor(name: "clair.toolbar") { appearance in
    appearance.isDark ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 238 / 255, alpha: 1)
  }
  static let line = NSColor(name: "clair.toolbarLine") { appearance in
    appearance.isDark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.05)
  }
  /// The host's background under the pointer: 7% black, or 10% white.
  static let hostHover = NSColor(name: "clair.toolbarHostHover") { appearance in
    appearance.isDark
      ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.1) : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.07)
  }
  /// The same, gone: it fades from the same white or black (D9).
  static let hostRest = NSColor(name: "clair.toolbarHostRest") { appearance in
    appearance.isDark
      ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0) : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)
  }
}

/// What a page header shows, from the window's model and its slot
/// (migrate-window-to-appkit D11): one value, so that the header changes
/// only when something it shows does, not on any tab's change.
struct PageHeaderState: Equatable {
  let slot: PageHeaderSlot
  /// A page's toolbar, a split's pane's header, expanded while focused or
  /// under the pointer, or a Peek's.
  var content: PageHeaderContent
  /// The split shown, by its panes' tabs: showing another, or none, swaps
  /// the header at once.
  var paneIDs: [TabID]?
  /// The pane's tab while split.
  var paneTabID: TabID?
  /// Whether the pane isn't the focused one: its controls focus it first.
  var isOtherPane: Bool
  /// Whether it's the header bubbles and the Site Control Center hang from:
  /// the focused pane's, or the page's.
  var isFocusedPane: Bool
  var hasTab: Bool
  /// The host as the URL field shows it, or the placeholder.
  var hostText: String
  var isPlaceholder: Bool
  /// The host's width as it shows whole.
  var hostWidth: CGFloat
  var showsNotSecure: Bool
  /// The tab's permission indicators, in the order they show.
  var indicators: [TabIndicators]
  /// The pinned extensions, by their IDs, in pinned order.
  var extensionIDs: [String]
  var canGoBack: Bool
  var canGoForward: Bool
  var canReload: Bool
  /// Whether reload shows stop.
  var isLoading: Bool
  var isSidebarHidden: Bool
  var isWindowKey: Bool
  var isSiteControlCenterOpen: Bool

  @MainActor
  init(model: BrowserWindowModel, slot: PageHeaderSlot) {
    self.slot = slot
    let split = model.shownSplit
    switch slot {
    case .peek:
      content = .peek
    case .pane(let index):
      content =
        split.map { split in
          .pane(
            leading: index == 0, toggle: model.headerPolicy.togglePane == index,
            expanded: split.focusedIndex == index || model.hoveredPane == index)
        } ?? .tab
    }
    paneIDs = split?.paneIDs
    if case .pane(let index) = slot, let split {
      paneTabID = split.paneIDs[index]
      isOtherPane = split.focusedIndex != index
      isFocusedPane = !isOtherPane
    } else {
      paneTabID = nil
      isOtherPane = false
      isFocusedPane = slot == .pane(0)
    }
    let tab: (any ClairTab)? =
      switch slot {
      case .peek: model.peekTab
      // The parent page's behind a Peek, nothing while a still shows.
      case .pane(let index): split == nil ? model.toolbarTab : model.paneTab(index)
      }
    hasTab = tab != nil
    let display = URLDisplay.text(for: tab)
    hostText = display ?? URLDisplay.placeholder
    isPlaceholder = display == nil
    hostWidth = ToolbarArrangement.hostWidth(for: hostText)
    showsNotSecure = URLDisplay.showsNotSecure(for: tab)
    let tabIndicators = tab?.indicators ?? []
    indicators = URLFieldView.indicatorSymbols.map { $0.0 }.filter { tabIndicators.contains($0) }
    extensionIDs = model.pinnedExtensionActions.map(\.extensionID)
    canGoBack = tab?.canGoBack ?? false
    canGoForward = tab?.canGoForward ?? false
    // An unfocused pane's reload follows its own page (add-split-view D9);
    // the focused one's, the tab's and the Peek's, the window's timing.
    let reloadStop = model.reloadStop.mode
    isLoading = isOtherPane ? tab?.isLoading == true : reloadStop.visible == .stop
    canReload = tab != nil && (isOtherPane || reloadStop.isEnabled)
    isSidebarHidden = model.sidebar.isHidden
    isWindowKey = model.isWindowKey
    isSiteControlCenterOpen = model.isSiteControlCenterOpen
  }

  /// What the arrangement places: the indicators and extensions only where
  /// the content shows them.
  var layoutContent: ToolbarArrangement.Content {
    ToolbarArrangement.Content(
      leadingCount: content.leadingCount, hasReload: content.showsReload, hasLink: !isPlaceholder,
      hasNotSecure: showsNotSecure, hostWidth: hostWidth, trailingFixedCount: content.trailingFixedCount,
      extensionCount: content.showsExtensions ? extensionIDs.count : 0,
      indicatorCount: content.showsIndicators ? indicators.count : 0)
  }
}
