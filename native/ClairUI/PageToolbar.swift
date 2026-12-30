// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// Which of the toolbar's groups a page header shows.
enum PageHeaderContent: Equatable {
  /// The tab's toolbar: everything, with the split button at the trailing
  /// end.
  case tab
  /// A Peek's: back, forward, reload, the link icon, the host, the pinned
  /// extensions and the site controls.
  case peek
  /// A split's pane's header: the sidebar toggle with `toggle` (the leading
  /// pane's, while the toolbar preference is on), back, forward, the link
  /// icon, the host and ×; with `expanded`, while the pane is focused or
  /// under the pointer, also reload, the split button, site controls, pinned
  /// extensions and indicators.
  case pane(leading: Bool, toggle: Bool, expanded: Bool)
  /// The developer bar (`developer-mode`), in place of the tab's toolbar or
  /// of the header of the split's pane `pane`: the sidebar toggle with
  /// `toggle`, back, forward and reload with `navigation`, the site info
  /// button, the whole URL, copy link, the DevTools buttons, then what ends
  /// the toolbar, and × in a pane. It's the same focused or not.
  case developer(navigation: Bool, toggle: Bool, pane: Int?)

  var isDeveloper: Bool {
    if case .developer = self { return true }
    return false
  }

  /// Whether it leads with the sidebar toggle: the tab's toolbar, and the
  /// leading pane's header while the toolbar preference is on.
  var showsSidebarToggle: Bool {
    switch self {
    case .tab: true
    case .peek: false
    case .pane(_, let toggle, _): toggle
    case .developer(_, let toggle, _): toggle
    }
  }
  var showsBackAndForward: Bool {
    if case .developer(let navigation, _, _) = self { return navigation }
    return true
  }
  var showsReload: Bool {
    switch self {
    case .tab, .peek: true
    case .pane(_, _, let expanded): expanded
    case .developer(let navigation, _, _): navigation
    }
  }
  var showsSiteControls: Bool {
    if case .pane(_, _, let expanded) = self { return expanded }
    return true
  }
  var showsExtensions: Bool { showsSiteControls }
  var showsIndicators: Bool { self != .peek && showsSiteControls }
  var showsSplitButton: Bool { self != .peek && showsSiteControls }
  var showsClose: Bool {
    switch self {
    case .tab, .peek: false
    case .pane: true
    case .developer(_, _, let pane): pane != nil
    }
  }

  /// Whether `other` is the same pane's header with its controls expanded
  /// or collapsed, as its focus or the pointer comes and goes.
  func isExpansion(of other: PageHeaderContent) -> Bool {
    guard case .pane(let leading, let toggle, let expanded) = self,
      case .pane(let otherLeading, let otherToggle, let otherExpanded) = other
    else { return false }
    return leading == otherLeading && toggle == otherToggle && expanded != otherExpanded
  }

  var identifier: String {
    switch self {
    case .tab: "clair.toolbar"
    case .peek: "clair.peekToolbar"
    case .pane(let leading, _, _): "clair.paneToolbar.\(leading ? 0 : 1)"
    case .developer(_, _, let pane): pane.map { "clair.paneToolbar.\($0)" } ?? "clair.developerBar"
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
    case .developer(_, _, nil):
      String(
        localized: "Developer bar", bundle: #bundle,
        comment: "VoiceOver label of the bar above a page in developer mode, with its full address and developer tools.")
    case .pane, .developer:
      String(
        localized: "Pane toolbar", bundle: #bundle,
        comment: "VoiceOver label of the toolbar above one page of a split view.")
    }
  }
}

/// Which page header a toolbar shows: a page's, which is a split's pane
/// while split, or a Peek's.
enum PageHeaderSlot: Equatable {
  /// The card of a split's pane by its index; the first is the single
  /// page's card outside a split.
  case pane(Int)
  case peek
}

extension BrowserWindowModel {
  /// The tab whose page the header in `slot` is over: the parent page's behind
  /// a Peek, and none while a still shows.
  func tab(inHeader slot: PageHeaderSlot) -> (any ClairTab)? {
    switch slot {
    case .peek: peekTab
    case .pane(let index): shownSplit == nil ? toolbarTab : paneTab(index)
    }
  }
}

/// The toolbar's fills: Clair's grey, for a toolbar with no page's colour
/// (`ToolbarBackground`), the line over the page's top row, about 5% black, and
/// the host's background under the pointer.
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
  /// The same, gone: it fades from the same white or black.
  static let hostRest = NSColor(name: "clair.toolbarHostRest") { appearance in
    appearance.isDark
      ? NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0) : NSColor(srgbRed: 0, green: 0, blue: 0, alpha: 0)
  }
}

/// What a page header shows, from the window's model and its slot: one value,
/// so that the header changes only when something it shows does, not on any
/// tab's change.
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
  /// The host as the URL field shows it, the full URL around it while the
  /// preference is on, or the placeholder.
  var address: URLDisplay.Address
  var hostText: String { address.text }
  /// Whether its URL is being edited in the bar.
  var isEditingAddress: Bool
  /// The page's whole URL, whichever the preference shows.
  var fullURL: String?
  var isPlaceholder: Bool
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
    content = Self.content(model: model, slot: slot)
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
    let tab = model.tab(inHeader: slot)
    hasTab = tab != nil
    // The developer bar has the whole URL whatever the preference, and says
    // nothing of the connection: page info does.
    let isDeveloper = content.isDeveloper
    let display = URLDisplay.address(for: tab, full: isDeveloper || model.showsFullURL)
    address = display ?? URLDisplay.Address(host: URLDisplay.placeholder)
    isEditingAddress = isDeveloper && model.addressEdit?.slot == slot
    fullURL = URLDisplay.address(for: tab, full: true)?.text
    isPlaceholder = display == nil
    showsNotSecure = !isDeveloper && URLDisplay.showsNotSecure(for: tab)
    let tabIndicators = tab?.indicators ?? []
    indicators = URLFieldView.indicatorSymbols.map { $0.0 }.filter { tabIndicators.contains($0) }
    extensionIDs = model.pinnedExtensionActions.map(\.extensionID)
    canGoBack = tab?.canGoBack ?? false
    canGoForward = tab?.canGoForward ?? false
    // An unfocused pane's reload follows its own page; the focused one's, the
    // tab's and the Peek's, the window's timing.
    let reloadStop = model.reloadStop.mode
    isLoading = isOtherPane ? tab?.isLoading == true : reloadStop.visible == .stop
    canReload = tab != nil && (isOtherPane || reloadStop.isEnabled)
    isSidebarHidden = model.sidebar.isHidden
    isWindowKey = model.isWindowKey
    isSiteControlCenterOpen = model.siteControlsPopover == .controlCenter
  }

  /// Which of the toolbar's groups the header in `slot` shows, from the
  /// little of the model it depends on: the split, the toolbar preference,
  /// whether its page is in developer mode and the pane whose header the
  /// pointer is near.
  @MainActor
  static func content(model: BrowserWindowModel, slot: PageHeaderSlot) -> PageHeaderContent {
    switch slot {
    case .peek:
      return .peek
    case .pane(let index):
      let split = model.shownSplit
      if model.isInDeveloperMode(model.tab(inHeader: slot)) {
        let policy = model.headerPolicy
        return .developer(
          navigation: policy.developerBarShowsNavigation, toggle: policy.togglePane == index,
          pane: split == nil ? nil : index)
      }
      guard let split else { return .tab }
      return .pane(
        leading: index == 0, toggle: model.headerPolicy.togglePane == index,
        expanded: split.focusedIndex == index || model.hoveredPane == index)
    }
  }
}
