// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// What one native window shows, as Chromium last reported it through
/// `ClairWindow`, plus the window's own state (sidebar, overlays). The
/// window's views read it where AppKit tracks what they read, and its
/// effects through `ModelEffect`; only `BrowserWindowController` changes what
/// came from Chromium.
@Observable
final class BrowserWindowModel {
  let profileKind: ProfileKind
  /// Whether it's a blank window: a regular profile's, whose tabs are its own
  /// and in no Space (blank-window spec).
  let isBlank: Bool
  /// The window's ID, which its tabs carry.
  let browserID: BrowserID
  /// Every Space and its tabs, app-wide.
  let spaces: SpacesModel
  /// The sidebar's update banner, app-wide.
  let updateBanner: UpdateBannerState
  /// The sidebar's player cards, for tabs that play while the window doesn't
  /// show them.
  let mediaPlayers: MediaPlayerState

  /// The Space the window shows.
  private(set) var shownSpaceID: SpaceID

  /// The tabs of the Space the window shows, in the Space's order, which is
  /// the sidebar's, Peeks included: every window's in a regular window,
  /// its own in an incognito, guest or blank one.
  private(set) var tabs: [any ClairTab] = [] { didSet { refreshShownTabs() } }
  /// None while the window shows a still or no tab.
  private(set) var activeTabID: TabID = ClairTabIDNone { didSet { refreshShownTabs() } }

  /// The pinned items of the Space the window shows, pinned tabs and
  /// folders, and the favorites of its profile, in their order; none in an
  /// incognito, guest or blank window.
  private(set) var pinnedItems: [any ClairPinnedItem] = []
  /// Every pinned tab of the shown Space, its folders' included, in order.
  private(set) var pins: [any ClairPin] = [] { didSet { refreshShownTabs() } }
  /// The profile's favorites and favorited splits, as the grid's tiles.
  private(set) var favoriteItems: [any ClairPinnedItem] = []
  /// Every favorite, a favorited split's two included.
  private(set) var favorites: [any ClairPin] = [] { didSet { refreshShownTabs() } }
  /// The latest snapshot of each open pin's tab and its Peek, by tab ID.
  private(set) var pinTabs: [TabID: any ClairTab] = [:] { didSet { refreshShownTabs() } }

  /// The tabs of the window's pins and favorites, each followed by its Peek,
  /// then its Today tabs: every tab its rows and tiles stand for.
  var allTabs: [any ClairTab] {
    pinFamilies(favorites) + pinFamilies(pins) + tabs
  }

  private func pinFamilies(_ pins: [any ClairPin]) -> [any ClairTab] {
    pins.flatMap { pin in pin.tabs.compactMap { pinTabs[$0.tabID] ?? $0 } }
  }

  /// Each listed tab as last reported, one observable per tab, so a row that
  /// shows a tab follows that tab alone: a change of one tab lays out its own
  /// row, where reading `tabs` would lay out every row. Kept for the tabs the
  /// window lists, its pins' and their Peeks; its creation is no change
  /// anyone follows.
  @ObservationIgnored private var rowStates: [TabID: TabRowState] = [:]

  /// The observable of `tab`, which follows its later snapshots.
  func rowState(of tab: any ClairTab) -> TabRowState {
    if let state = rowStates[tab.tabID] { return state }
    let state = TabRowState(tab)
    rowStates[tab.tabID] = state
    return state
  }

  /// Gives each tab's observable its latest snapshot, and forgets the tabs
  /// the window no longer lists.
  private func refreshRowStates() {
    guard !rowStates.isEmpty else { return }
    var listed: Set<TabID> = []
    for tab in tabs {
      listed.insert(tab.tabID)
      rowStates[tab.tabID]?.update(tab)
    }
    for pin in pins + favorites {
      for tab in pin.tabs {
        let latest = pinTabs[tab.tabID] ?? tab
        listed.insert(tab.tabID)
        rowStates[tab.tabID]?.update(latest)
      }
    }
    rowStates = rowStates.filter { listed.contains($0.key) }
  }

  /// The bound tab of `pin`, as last reported, or nil.
  func tab(ofPin pin: any ClairPin) -> (any ClairTab)? {
    guard pin.tabID != ClairTabIDNone else { return nil }
    return pinTabs[pin.tabID] ?? PinsLogic.tab(of: pin)
  }

  /// The icon of a dragged row or tile: its tab's, or its pin's
  /// icon.
  func icon(of item: SidebarDragItem) -> TabIcon? {
    switch item {
    case .tab(let tabID):
      return tabs.first { $0.tabID == tabID }.flatMap { PinsLogic.icon(of: $0) }
    case .pin(let pinID):
      guard let pin = (pins + favorites).first(where: { $0.pinID == pinID }) else { return nil }
      return PinsLogic.icon(of: pin, tab: tab(ofPin: pin))
    case .folder:
      return nil
    case .rows(let rows):
      return rows.first.flatMap { icon(of: $0) }
    }
  }

  /// The icons of a dragged row or tile: both pages' for a split, in pane
  /// order, as its favorite tile shows them.
  func icons(of item: SidebarDragItem) -> [TabIcon?] {
    switch item {
    case .tab(let tabID):
      if let tab = allTabs.first(where: { $0.tabID == tabID }),
        let (leading, trailing) = TabListLogic.panes(of: tab, in: allTabs)
      {
        return [PinsLogic.icon(of: leading), PinsLogic.icon(of: trailing)]
      }
    case .pin(let pinID):
      if let split = PinsLogic.split(containing: pinID, in: pinnedItems + favoriteItems) {
        return split.pins.map { PinsLogic.icon(of: $0, tab: tab(ofPin: $0)) }
      }
    case .folder:
      break
    case .rows(let rows):
      // A selection shows as its first row does.
      return rows.first.map { icons(of: $0) } ?? []
    }
    return [icon(of: item)]
  }

  /// The pin `tabID` is bound to, among the window's.
  func pin(ofTab tabID: TabID) -> (any ClairPin)? {
    guard tabID != ClairTabIDNone else { return nil }
    return pins.first { $0.tabID == tabID } ?? favorites.first { $0.tabID == tabID }
  }

  /// The favorites' profile: the shown Space's.
  var profileID: ProfileID? { shownSpace?.profileID }

  /// Whether the window shows pinned tabs and favorites: not in incognito,
  /// guest and blank windows.
  var showsPins: Bool { showsSpaces }

  /// The tab another window took, whose dimmed still the card shows, or none.
  /// Its row stays highlighted.
  private(set) var stillTabID: TabID = ClairTabIDNone { didSet { refreshShownTabs() } }
  /// The page as it was when it left, or nil when the copy failed: the card
  /// then dims its background alone.
  private(set) var stillImage: NSImage?

  /// Whether the card shows a still over the hidden placeholder tab.
  var isShowingStill: Bool { stillTabID != ClairTabIDNone }

  /// The app's capture of a whole page.
  @ObservationIgnored var pageCaptures = PageCaptures()

  /// Whether Capture Full Page is offered for `tab`: one at a time, of a page
  /// the engine can capture.
  func canCaptureFullPage(_ tab: (any ClairTab)?) -> Bool {
    pageCaptures.running == nil && tab?.canCaptureFullPage == true
  }

  /// Whether the window shows no tab: no row is highlighted, and the card
  /// shows the logo and shortcuts (spaces spec, "A window with no tab").
  var showsNoTab: Bool { activeTabID == ClairTabIDNone && !isShowingStill }

  /// The Space the window shows, or nil in an incognito, guest or blank
  /// window, whose Space isn't one of the user's.
  var shownSpace: (any ClairSpace)? {
    spaces.space(shownSpaceID)
  }

  /// Whether the window shows the user's Spaces: not in incognito, guest and
  /// blank windows.
  var showsSpaces: Bool {
    profileKind == .regular && !isBlank
  }

  /// The tab whose page the card shows, which the URL field and the
  /// navigation buttons follow: none while the card shows a still or no tab.
  var activeTab: (any ClairTab)? {
    isShowingStill ? nil : allTabs.first { $0.tabID == activeTabID }
  }

  /// The row highlighted in `tabs`: the still's while there's one, else the
  /// active tab's, or its parent's while a Peek shows.
  func highlightedRow(in tabs: [any ClairTab]) -> TabID {
    isShowingStill ? stillTabID : TabListLogic.highlightedRow(activeTabID: activeTabID, in: tabs)
  }

  /// The row or tile highlighted among every tab the window lists.
  var highlightedTab: TabID { highlightedRow(in: allTabs) }

  /// The tab the main menu's pin commands act on: the still's, or the
  /// active tab, or its parent while a Peek shows. A split's trailing pane
  /// is itself, not its row's leading pane, as it has a pin of its own.
  var commandTab: TabID {
    if isShowingStill { return stillTabID }
    if let active = activeTab, active.peekParentID != ClairTabIDNone { return active.peekParentID }
    return activeTabID
  }

  /// The pin or favorite whose row or tile is highlighted, if one is.
  var activePin: (any ClairPin)? { pin(ofTab: highlightedTab) }

  /// Each row's Peek, whose favicon the row shows as a badge; the still's
  /// row shows none, as the still shows the page without its Peek.
  func rowPeeks(in tabs: [any ClairTab]) -> [TabID: any ClairTab] {
    var peeks = TabListLogic.peeksByRow(tabs)
    if isShowingStill {
      peeks[stillTabID] = nil
    }
    return peeks
  }

  // --- where the browser controls show ---
  /// The toolbar preference, as the window last read it.
  var showsToolbar = true
  /// The full URL preference, as the window last read it. It counts only
  /// while the toolbar is on: a split's pane headers show without it too.
  var prefersFullURL = false
  var showsFullURL: Bool { showsToolbar && prefersFullURL }
  /// The modifier of the Spaces' number shortcut, as the window last read
  /// it, for the Space switcher's tooltip.
  var spaceShortcutModifier = SpaceShortcutModifier.control
  /// The panes the card shows: two while the active tab, or the active
  /// Peek's parent, is in a split.
  var paneCount: Int { shownSplit == nil ? 1 : 2 }

  /// The split the window shows, if any. Stored, and set only when it
  /// changes, so the views that read it follow it alone, not every change of
  /// a tab.
  private(set) var shownSplit: ShownSplit?

  /// The tabs another page shares, whose cards have the yellow border.
  /// Stored for the same reason.
  private(set) var sharedTabIDs: Set<TabID> = []

  private func refreshShownTabs() {
    let tabs = allTabs
    let split = isShowingStill ? nil : SplitLogic.shownSplit(activeTabID: activeTabID, in: tabs)
    if split != shownSplit { shownSplit = split }
    let shared = Set(tabs.lazy.filter { $0.indicators.contains(.shared) }.map(\.tabID))
    if shared != sharedTabIDs { sharedTabIDs = shared }
    // The tabs the window shows have no card: the active tab, the panes of
    // its split, and the page under its Peek.
    var shown = Set(split?.paneIDs ?? [])
    if !isShowingStill, activeTabID != ClairTabIDNone {
      shown.insert(activeTabID)
      if let parent = tabs.first(where: { $0.tabID == activeTabID })?.peekParentID, parent != ClairTabIDNone {
        shown.insert(parent)
      }
    }
    mediaPlayers.setShown(shown)
    refreshShownPage()
  }

  /// The address of the page the card shows outside a split, behind the Peek
  /// while one covers it. Stored for the same reason: where the controls are
  /// follows whether it's in developer mode.
  private(set) var shownPageURL: URL?

  private func refreshShownPage() {
    let url = toolbarTab?.url
    if url != shownPageURL { shownPageURL = url }
  }

  /// The tab whose page pane `index` shows, behind the Peek while one covers
  /// it: none in the trailing pane without a split, or while the card shows
  /// a still or no tab.
  func tabID(inPane index: Int) -> TabID? {
    if let shownSplit { return shownSplit.paneIDs[index] }
    guard index == 0, !isShowingStill else { return nil }
    let shown = shownPeek?.parentID ?? activeTabID
    return shown == ClairTabIDNone ? nil : shown
  }
  /// The pane whose header the pointer is near (`PaneHoverBand`), which
  /// shows all its controls (split-view spec, "Controls of the other
  /// pane").
  var hoveredPane: Int?
  /// The ratio while the divider is dragged, before the engine has it, and
  /// the panes of the split it's dragged in.
  var liveSplitRatio: Double?
  var liveSplitPanes: [TabID]?
  /// The dragged ratio of `split`, only while it's the split dragged.
  func liveRatio(of split: ShownSplit) -> Double? {
    liveSplitPanes == split.paneIDs ? liveSplitRatio : nil
  }
  /// The modifier keys held while the link status shows.
  var statusModifiers: NSEvent.ModifierFlags = []
  /// A tab dragged over the page, and the zone under it.
  var pageDrop: SplitLogic.DropZone?

  /// The tab a pane shows: a split's pane's, or the toolbar's tab outside a
  /// split.
  func paneTab(_ index: Int) -> (any ClairTab)? {
    guard let split = shownSplit else { return index == 0 ? toolbarTab : nil }
    return allTabs.first { $0.tabID == split.paneIDs[index] }
  }

  /// What the link status reads, worded with the modifier keys held.
  var wordedStatus: String? {
    guard let statusText else { return nil }
    guard statusIsLink else { return statusText }
    let inPeek = allTabs.first { $0.tabID == statusTabID }.map(TabListLogic.isPeek) ?? false
    return SplitLogic.linkStatus(
      url: statusText, modifiers: statusModifiers, opensPeekOnShiftClick: opensPeekOnShiftClick, inPeek: inPeek)
  }
  /// The Peek preference, as the window last read it.
  var opensPeekOnShiftClick = true
  var headerPolicy: PageHeaderPolicy {
    let paneCount = paneCount
    let isDeveloperPage = paneCount == 1 && developerMode.isOn(for: shownPageURL)
    return PageHeaderPolicy(
      showsToolbar: showsToolbar, paneCount: paneCount, isDeveloperPage: isDeveloperPage,
      isSidebarHidden: isDeveloperPage && sidebar.isHidden)
  }
  /// Whether the page shows its header, the toolbar or the developer bar.
  /// Views read this, not the preference.
  var showsPageHeader: Bool { headerPolicy.panesShowHeader }
  /// Whether the page the window acts on, a Peek's while one shows, has a
  /// header.
  var showsActiveHeader: Bool {
    shownPeek != nil && !isShowingStill ? headerPolicy.peekShowsToolbar : showsPageHeader
  }
  /// Whether the sidebar shows the URL field and the pinned extensions.
  var sidebarShowsURLField: Bool { headerPolicy.sidebarShowsURLField }
  /// Whether the sidebar's top row holds buttons.
  var sidebarShowsButtons: Bool { headerPolicy.sidebarShowsButtons }
  /// Whether the sidebar's top row shows back, forward and reload.
  var sidebarShowsNavigation: Bool { headerPolicy.sidebarShowsNavigation }

  /// The Peek the card shows over its parent, if any.
  var shownPeek: TabListLogic.ShownPeek? { didSet { refreshShownPage() } }

  /// The tab whose state the tab's toolbar shows: the parent while a Peek
  /// covers it, else the active tab.
  var toolbarTab: (any ClairTab)? {
    guard let shownPeek, !isShowingStill else { return activeTab }
    return allTabs.first { $0.tabID == shownPeek.parentID }
  }

  /// The Peek's tab, which its own toolbar shows.
  var peekTab: (any ClairTab)? {
    guard let shownPeek else { return nil }
    return allTabs.first { $0.tabID == shownPeek.peekID }
  }

  /// What the URL field shows, or nil for its placeholder.
  var urlFieldText: String? { URLDisplay.text(for: activeTab) }
  /// Whether back, forward and reload can act on the page the card shows.
  var canGoBack: Bool { activeTab?.canGoBack ?? false }
  var canGoForward: Bool { activeTab?.canGoForward ?? false }
  var canReload: Bool { activeTab != nil }

  private(set) var extensionActions: [any ClairExtensionAction] = []
  private(set) var downloads: [any ClairDownload] = []
  /// Where each finished download's file was when the downloads list last looked: as
  /// it opened, or as the download finished or was used since.
  private var downloadFiles: [String: DownloadFile] = [:]
  /// Asks the engine where a download's file is now, which looks at the disk: nil
  /// when it's gone, or not there yet.
  @ObservationIgnored var findDownloadFile: (_ downloadID: String) -> URL? = { _ in nil }

  /// What the downloads list shows, the newest first: a download whose file is gone
  /// is left out, and stays in Chromium's history.
  var listedDownloads: [any ClairDownload] {
    downloads.filter { downloadFiles[$0.downloadID] != .gone }
  }
  /// The whole app's download progress, as the Dock shows it.
  private(set) var appDownloadProgress = DownloadProgress()

  var pinnedExtensionActions: [any ClairExtensionAction] {
    extensionActions.filter(\.isPinned)
  }

  /// Whether the downloads button marks a download the user hasn't looked at since
  /// it finished or failed.
  var hasUnseenDownloads: Bool { downloads.contains(where: DownloadsLogic.isUnseen) }

  /// The progress ring's value, 0 to 1, for every profile's running downloads
  /// together, and no ring when none runs. Those of unknown size are left out,
  /// so the ring is empty when that's all of them.
  var downloadProgress: Double? {
    let progress = appDownloadProgress
    guard progress.count > 0 else { return nil }
    return min(max(progress.fraction, 0), 1)
  }

  // --- the window's own state ---
  /// What the Space header is editing.
  var spaceHeaderEdit: SpaceHeaderEdit?
  /// The row whose title is a field.
  var renaming: RowRename?
  /// The tab or pin whose icon the user is choosing.
  var iconEdit: TabIconTarget?
  /// Whether the shown Space's pinned section is collapsed.
  var isPinnedSectionCollapsed = false
  /// The tab the window opened last, active or in the background, which the
  /// tab list scrolls to.
  var openedTab = ClairTabIDNone
  /// The rows of the tab list picked with Cmd+click and Shift+click. Read
  /// `selectedRows` for what's selected.
  private(set) var selection = TabSelection()

  /// The rows of the shown Space's list that can be selected, in its order.
  var listedRows: TabSelectionLogic.Listed {
    let highlighted = highlightedTab
    return TabSelectionLogic.listed(
      pinned: PinsLogic.pinnedRows(pinnedItems, collapsed: isPinnedSectionCollapsed, highlighted: highlighted),
      today: tabs, highlighted: highlighted)
  }

  /// The selected rows, in the list's order: the picked ones that are still
  /// listed, with the active tab's row unless it was taken out. Empty while
  /// none is picked.
  var selectedRows: [SidebarDragItem] {
    guard !selection.isEmpty else { return [] }
    let listed = listedRows
    return TabSelectionLogic.selected(picked: selection.picked, activeRow: listed.active, listed: listed.rows)
  }

  /// Cmd+click on `row`.
  func toggleSelection(of row: SidebarDragItem) {
    let listed = listedRows
    var new = selection
    new.toggle(row, activeRow: listed.active, listed: listed.rows)
    if new != selection { selection = new }
  }

  /// Shift+click on `row`.
  func extendSelection(to row: SidebarDragItem) {
    let listed = listedRows
    var new = selection
    new.extend(to: row, activeRow: listed.active, listed: listed.rows)
    if new != selection { selection = new }
  }

  /// Leaves nothing selected but the active tab.
  func endSelection() {
    if !selection.isEmpty { selection.clear() }
  }

  /// Forgets the picked rows that left the list, so that one that comes back,
  /// as its folder opens again, isn't selected.
  func trimSelection() {
    guard !selection.isEmpty else { return }
    var new = selection
    new.trim(to: listedRows.rows)
    if new != selection { selection = new }
  }
  /// Whether the empty favorites box shows, for a profile with none.
  var showsFavoritesHint = false
  /// Whether a drag above the Space header opened the favorites' drop zone.
  /// It closes when the drag ends.
  var favoritesDropZoneOpen = false
  /// The slot a drag over the favorites would drop into, which the tiles make
  /// room for: its place among them, a dragged one of them not counted.
  var favoritesDropSlot: Int?
  /// The New Space form, while it shows in place of the header and list.
  var newSpaceForm: NewSpaceFormState?
  /// The slide from the Space shown before, while it runs.
  var spaceSlide: SpaceSlide?
  /// The swipe that ended on another Space, until the window shows it.
  var spaceSwipe: SpaceSwipeEnd?
  var sidebar: SidebarState
  var commandBar: CommandBarModel?
  /// The URL being edited in a developer bar, if one is.
  var addressEdit: AddressEdit?
  /// Whether the command bar is open for a new tab, which draws "New Tab" as
  /// the open tab in place of the active one's row or tile.
  var opensNewTab: Bool { commandBar?.mode == .newTab }
  var find: FindState?
  var statusText: String?
  /// Whether `statusText` is a link's URL, which the capsule words with the
  /// modifier keys held, and the page it's in.
  var statusIsLink = false
  var statusTabID: TabID = ClairTabIDNone
  var exclusiveAccessNotice: String?
  /// The popup in the card's top-trailing corner.
  let notice = NoticeState()
  /// Confirm on the Peek's Close button.
  let peekConfirm = PeekConfirmState()
  var isPageFullscreen = false
  /// The app's record of the protected media message.
  @ObservationIgnored var protectedMedia = ProtectedMediaModel()
  /// The app's record of the websites in developer mode.
  @ObservationIgnored var developerMode = DeveloperModeModel()
  /// The app's model of what's blocked.
  @ObservationIgnored var contentBlocking = ContentBlockingModel(host: nil)
  /// The app's record of the pages' colours.
  @ObservationIgnored var pageColors = PageColors()
  /// What hangs from a site-controls button, if anything.
  var siteControlsPopover: SiteControlsPopover?
  /// The site-controls button it hangs from, which alone shows it.
  var siteControlsPopoverPlace = SiteControlsPopoverPlace.sidebar
  /// Whether the downloads list shows, over the bottom of the tab list.
  private(set) var isDownloadsListOpen = false
  /// Whether the user last used the sidebar's controls rather than a pane
  /// header's, while both show them: a split or a developer mode page with
  /// the toolbar off.
  var usedSidebarControls = false
  /// Whether Chromium's bubbles, extension popups and the Site Control
  /// Center attach to the sidebar's controls rather than the page header's.
  var bubblesInSidebar: Bool { sidebarShowsURLField && (!showsActiveHeader || usedSidebarControls) }
  /// The closed folder whose popover shows beside the sidebar, if any.
  /// Its row stays lit meanwhile.
  var folderPopoverFolder: FolderID?
  var isFolderPopoverShown: Bool { folderPopoverFolder != nil }
  /// Whether the footer's plus menu is open.
  var isPlusMenuOpen = false
  /// Whether one of the sidebar's popovers is open, a folder's and the plus
  /// menu too.
  var isSidebarPopoverOpen: Bool {
    siteControlsPopover != nil || isDownloadsListOpen || isFolderPopoverShown || isPlusMenuOpen
  }
  /// What keeps a hidden sidebar revealed wherever the pointer goes, if
  /// anything does.
  var sidebarHold: SidebarHold? {
    if showsNoTab, sidebar.keptInSpace != shownSpaceID { return .noTab }
    if newSpaceForm != nil || spaceHeaderEdit != nil || iconEdit != nil { return .editing }
    return isSidebarPopoverOpen ? .popover : nil
  }
  var isWindowKey = true
  /// Whether any of the window is on the screen, not covered or put away.
  var isWindowVisible = false
  /// Whether the window is in macOS full screen, where the top row has no
  /// window controls to make room for.
  var isWindowFullscreen = false
  /// Whether the window is on its way out of macOS full screen.
  @ObservationIgnored var isLeavingFullscreen = false
  var windowControls = WindowControlsMetrics.macOS27
  /// What the reload button shows.
  let reloadStop = ReloadStopState(doubleClickInterval: NSEvent.doubleClickInterval)

  init(
    profileKind: ProfileKind, isBlank: Bool = false, sidebar: SidebarState, browserID: BrowserID = 0,
    shownSpaceID: SpaceID = "",
    spaces: SpacesModel = .detached, updateBanner: UpdateBannerState = .detached, showsToolbar: Bool = true
  ) {
    self.profileKind = profileKind
    self.isBlank = isBlank
    self.showsToolbar = showsToolbar
    self.sidebar = sidebar
    self.browserID = browserID
    mediaPlayers = MediaPlayerState(
      listsOwnTabsOnly: profileKind != .regular || isBlank, browserID: browserID, spaces: spaces)
    self.shownSpaceID = shownSpaceID
    self.spaces = spaces
    self.updateBanner = updateBanner
  }

  /// Shows another Space's rows, read from `spaces`.
  func setShownSpace(_ spaceID: SpaceID) {
    shownSpaceID = spaceID
    forgetSidebarKeptIn()
    reloadTabs()
  }

  /// Whether the window lists only the tabs it holds: an incognito, guest or
  /// blank window, whose tabs never leave it.
  var listsOwnTabsOnly: Bool { !showsSpaces }

  /// Reads the window's rows of its Space again from `spaces`.
  func reloadTabs() {
    tabs =
      listsOwnTabsOnly
      ? spaces.tabs(inSpace: shownSpaceID, browser: browserID) : spaces.tabs(inSpace: shownSpaceID)
    reloadPins()
  }

  /// Reads the Space's pinned tabs and the profile's favorites again.
  func reloadPins() {
    defer { refreshRowStates() }
    guard showsPins else {
      pinnedItems = []
      pins = []
      favoriteItems = []
      favorites = []
      pinTabs = [:]
      return
    }
    pinnedItems = spaces.pinnedItems(inSpace: shownSpaceID)
    pins = PinsLogic.allPins(pinnedItems)
    favoriteItems = profileID.map { spaces.favoriteItems(ofProfile: $0) } ?? []
    favorites = PinsLogic.allPins(favoriteItems)
    var latest: [TabID: any ClairTab] = [:]
    for pin in pins + favorites {
      for tab in pin.tabs {
        latest[tab.tabID] = tab
      }
    }
    pinTabs = latest
  }

  /// The window shows a still of `tabID`, with `image`, or none.
  func setStill(_ tabID: TabID, image: NSImage?) {
    stillTabID = tabID
    stillImage = tabID == ClairTabIDNone ? nil : image
  }

  /// Replaces the snapshot of one tab; a tab the list doesn't have is ignored,
  /// since the list update that adds it carries its state.
  func updateTab(_ tab: any ClairTab) {
    if pinTabs[tab.tabID] != nil {
      pinTabs[tab.tabID] = tab
      rowStates[tab.tabID]?.update(tab)
      return
    }
    guard let index = tabs.firstIndex(where: { $0.tabID == tab.tabID }) else {
      return
    }
    tabs[index] = tab
    rowStates[tab.tabID]?.update(tab)
  }

  /// Whether `tab` is one of the window's: a Today tab of its Space, or an
  /// open pin's.
  func lists(_ tab: any ClairTab) -> Bool {
    pinTabs[tab.tabID] != nil
      || (tab.spaceID == shownSpaceID && (!listsOwnTabsOnly || tab.browserID == browserID))
  }

  func setActiveTab(_ tabID: TabID) {
    activeTabID = tabID
    forgetSidebarKeptIn()
  }

  /// A tab, or another Space, ends what hiding the sidebar with no tab to
  /// show asked for: the next time the window has none, the sidebar is held
  /// out again.
  private func forgetSidebarKeptIn() {
    if let space = sidebar.keptInSpace, !showsNoTab || space != shownSpaceID {
      sidebar.keptInSpace = nil
    }
  }

  func setExtensionActions(_ actions: [any ClairExtensionAction]) {
    extensionActions = actions
  }

  func setDownloads(_ downloads: [any ClairDownload], progress: DownloadProgress) {
    self.downloads = downloads
    setDownloadProgress(progress)
    if isDownloadsListOpen { fillDownloadsList() }
  }

  /// Opens the downloads list, which with no download to show stays closed, or
  /// closes it. Each time it opens, and not on a timer, it looks for the files again.
  func showDownloadsList(_ shows: Bool) {
    guard shows != isDownloadsListOpen else { return }
    guard shows else {
      isDownloadsListOpen = false
      return
    }
    downloadFiles = [:]
    fillDownloadsList()
  }

  /// Looks for the files of the finished downloads the list has room for, from the
  /// newest back, and opens it, or closes it with none to show.
  private func fillDownloadsList() {
    var rows = 0
    for download in downloads {
      guard rows < DownloadsLogic.maximumRows else { break }
      let id = download.downloadID
      if download.state == .complete, downloadFiles[id] == nil {
        downloadFiles[id] = findDownloadFile(id).map(DownloadFile.at) ?? .gone
      }
      if downloadFiles[id] != .gone { rows += 1 }
    }
    let isOpen = rows > 0
    if isOpen != isDownloadsListOpen { isDownloadsListOpen = isOpen }
  }

  /// Where a listed download's file was when the list last looked.
  func listedFile(ofDownload downloadID: String) -> URL? {
    if case .at(let url) = downloadFiles[downloadID] { return url }
    return nil
  }

  /// Where a download's file is now, as something is about to use it. One that's
  /// gone since the list opened leaves it.
  func file(ofDownload downloadID: String) -> URL? {
    let url = findDownloadFile(downloadID)
    if downloads.first(where: { $0.downloadID == downloadID })?.state == .complete {
      let file = url.map(DownloadFile.at) ?? .gone
      if downloadFiles[downloadID] != file { downloadFiles[downloadID] = file }
      if isDownloadsListOpen { fillDownloadsList() }
    }
    return url
  }

  /// Takes the app-wide progress, leaving the model alone when nothing
  /// changed, so the sidebar doesn't redraw for nothing.
  func setDownloadProgress(_ progress: DownloadProgress) {
    let current = appDownloadProgress
    guard
      progress.count != current.count || progress.isIndeterminate != current.isIndeterminate
        || progress.fraction != current.fraction
    else { return }
    appDownloadProgress = progress
  }
}

/// One tab of the window's, as last reported, which a row of the tab list
/// reads in its layout so that it follows that tab and no other.
@Observable
final class TabRowState {
  private(set) var tab: any ClairTab

  init(_ tab: any ClairTab) {
    self.tab = tab
  }

  /// Takes `tab`'s latest snapshot, when it's another.
  func update(_ tab: any ClairTab) {
    if tab !== self.tab { self.tab = tab }
  }
}

/// A row being renamed in place (tab-names spec, "Renaming a row in place").
struct RowRename: Equatable {
  enum Row: Equatable {
    case tab(TabID)
    case pin(PinID)
    /// A folder's name.
    case folder(FolderID)
    /// A Today split's name, by one of its tabs, and a pinned split's
    /// (split-view spec, "Naming a split").
    case split(TabID)
    case pinnedSplit(PinnedSplitID)
  }

  let row: Row
  let id = UUID()
}

/// A slide from one Space to another: the earlier Space's header and rows, as
/// they were, slide out while the new Space's slide in.
struct SpaceSlide: Identifiable {
  let id = UUID()
  let fromSpace: (any ClairSpace)?
  let fromTabs: [any ClairTab]
  /// Whether the new Space comes in from the trailing side, being later in
  /// the order.
  let fromTrailing: Bool
  /// Its pinned items.
  var fromItems: [any ClairPinnedItem] = []
  /// Whether its pinned section is collapsed.
  var fromCollapsed = false
  /// The tab whose row was the active one.
  var fromHighlighted = ClairTabIDNone
  /// The width of the list it slides out of, in the window this one is
  /// swapped in for, which this one's sidebar is about to take.
  var width: CGFloat?
  /// The swipe the slide goes on from, if one switched the Space.
  var swipe: Swipe?

  struct Swipe {
    /// How far the earlier Space's content was from its place.
    let offset: CGFloat
    /// The content's speed, in points a second.
    let speed: CGFloat
    /// How far down the earlier Space's list was scrolled.
    let listTop: CGFloat
  }
}

/// Why a hidden sidebar stays revealed over the page wherever the pointer
/// goes (`sidebar`, "A revealed sidebar waits for its popovers" and "The
/// hidden sidebar in a window with no tab").
enum SidebarHold {
  /// One of its popovers is open.
  case popover
  /// The New Space form, the Space's name field or its icon picker is up,
  /// which reveals it.
  case editing
  /// The window shows no tab, which reveals it with no slide.
  case noTab

  /// Whether it brings the sidebar out, rather than only keeping it there.
  var revealsSidebar: Bool { self != .popover }
}

/// The sidebar's state in one window.
struct SidebarState: Equatable {
  static let defaultWidth: CGFloat = 228
  /// Arc's limits. The window controls can raise the lower one
  /// (`WindowControlsMetrics.narrowestSidebar`).
  static let widthRange: ClosedRange<CGFloat> = 164...500

  var width: CGFloat
  var isHidden: Bool
  /// Shown as a floating overlay over the page while hidden.
  var isRevealed = false
  /// The Space whose sidebar the user hid while the window showed no tab,
  /// where it stays in until a tab or another Space shows.
  var keptInSpace: SpaceID?

  init(width: CGFloat = SidebarState.defaultWidth, isHidden: Bool = false) {
    self.width = Self.clamp(width)
    self.isHidden = isHidden
  }

  static func clamp(_ width: CGFloat) -> CGFloat {
    min(max(width, widthRange.lowerBound), widthRange.upperBound)
  }

  /// Whether the sidebar takes its place beside the card, so its controls are
  /// where Chromium's bubbles attach.
  var isShownInPlace: Bool { !isHidden }
}

/// Where the window controls landed, relative to the sidebar's top-leading
/// corner, as accessibility reads them. The top row is laid out from them, so
/// the two line up on any macOS.
struct WindowControlsMetrics: Equatable {
  /// macOS 27's, which match Arc's, until the buttons are first read.
  static let macOS27 = WindowControlsMetrics(centreY: 24, trailingX: 74)
  /// In full screen, where there are no window controls: Arc keeps the top
  /// row where it is and starts hide-sidebar 13 pt in.
  static let fullScreen = WindowControlsMetrics(centreY: 24, trailingX: 13 - topRowGap)

  /// The close button's vertical centre.
  var centreY: CGFloat
  /// The zoom button's trailing edge.
  var trailingX: CGFloat

  /// The gap between the zoom button and the top row's first button: 4 pt
  /// more than Arc's 3, which the owner found too tight.
  static let topRowGap: CGFloat = 7

  /// Where the top row's first button may start. 81 on macOS 27.
  var topRowLeading: CGFloat { trailingX + Self.topRowGap }

  /// The narrowest sidebar, where the compact row's back button (90 pt from
  /// the trailing edge) starts at the zoom button's edge. 164 on macOS 27.
  var narrowestSidebar: CGFloat { max(SidebarState.widthRange.lowerBound, trailingX + 90) }

  /// Whether `other` differs by half a point or more.
  func differs(from other: WindowControlsMetrics) -> Bool {
    abs(centreY - other.centreY) >= 0.5 || abs(trailingX - other.trailingX) >= 0.5
  }
}

/// Find in page, while the find field is open.
struct FindState: Equatable {
  var text: String
  var result = FindResult(activeMatch: 0, matchCount: 0, finished: true)

  static func == (lhs: FindState, rhs: FindState) -> Bool {
    lhs.text == rhs.text && lhs.result.activeMatch == rhs.result.activeMatch
      && lhs.result.matchCount == rhs.result.matchCount && lhs.result.finished == rhs.result.finished
  }

  /// "1/3", or nothing before there's a result.
  var resultText: String {
    if text.isEmpty || (result.matchCount == 0 && !result.finished) { return "" }
    return "\(result.activeMatch.formatted())/\(result.matchCount.formatted())"
  }

  /// "1 of 3", as VoiceOver reads the result, or nothing before there's one.
  var spokenResultText: String {
    if text.isEmpty { return "" }
    if result.matchCount == 0 {
      return result.finished
        ? String(
          localized: "0 of 0", bundle: #bundle,
          comment: "Find field, read by VoiceOver when the page has no matches: none selected of none found.")
        : ""
    }
    return String(
      localized: "\(result.activeMatch) of \(result.matchCount)", bundle: #bundle,
      comment: """
        Find field, read by VoiceOver for the "2/5" it shows. The placeholders are the number of the selected match and the number \
        of matches on the page, as in "2 of 5".
        """)
  }
}
