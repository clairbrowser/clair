// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import Testing

@testable import ClairUI

/// A stand-in for Chromium's tab snapshot.
final class FakeTab: NSObject, ClairTab {
  let tabID: TabID
  let title: String
  let url: URL?
  let urlText: String
  let displayHost: String?
  let isNewTabPage: Bool
  let isNotSecure: Bool
  let securityLevel: SecurityLevel
  let favicon: NSImage?
  let isLoading: Bool
  let loadProgress: Double
  let canGoBack: Bool
  let canGoForward: Bool
  let isAudible: Bool
  let isMuted: Bool
  let mediaPlayback: MediaPlayback
  let playsSilentVideo: Bool
  var isPlayingMedia: Bool { playsSilentVideo || isAudible || mediaPlayback == .playing }
  let mediaActions: MediaActions
  let isCrashed: Bool
  /// As the engine has it: not the new tab page, a PDF nor a crashed page.
  var canCaptureFullPage: Bool { !isNewTabPage && !isCrashed && url?.pathExtension != "pdf" }
  let indicators: TabIndicators
  let infobars: [any ClairInfobar]
  let peekParentID: TabID
  let peekID: TabID
  let spaceID: SpaceID
  let browserID: BrowserID
  let pinID: PinID?
  let name: String?
  let customIcon: String?
  let splitPartnerID: TabID
  let isLeadingPane: Bool
  let splitRatio: Double
  let splitName: String?

  init(
    id: TabID, title: String = "", url: String? = nil, isLoading: Bool = false, loadProgress: Double = 0,
    canGoBack: Bool = false, canGoForward: Bool = false, isAudible: Bool = false, isMuted: Bool = false, isCrashed: Bool = false,
    indicators: TabIndicators = [], infobars: [any ClairInfobar] = [], isNotSecure: Bool = false,
    peekParentID: TabID = ClairTabIDNone, peekID: TabID = ClairTabIDNone, spaceID: SpaceID = FakeHost.homeID,
    browserID: BrowserID = 0, pinID: PinID? = nil, name: String? = nil, splitPartnerID: TabID = ClairTabIDNone,
    isLeadingPane: Bool = false, splitRatio: Double = 0.5, splitName: String? = nil, favicon: NSImage? = nil,
    mediaPlayback: MediaPlayback = .none, mediaActions: MediaActions = [], playsSilentVideo: Bool = false,
    securityLevel: SecurityLevel? = nil, customIcon: String? = nil
  ) {
    tabID = id
    self.customIcon = customIcon
    self.mediaPlayback = mediaPlayback
    self.playsSilentVideo = playsSilentVideo
    // The engine reports no actions for a page without controllable media.
    self.mediaActions = mediaPlayback == .none ? [] : mediaActions
    self.splitName = splitPartnerID != ClairTabIDNone ? splitName : nil
    self.favicon = favicon
    self.splitPartnerID = splitPartnerID
    self.isLeadingPane = splitPartnerID != ClairTabIDNone && isLeadingPane
    self.splitRatio = splitPartnerID != ClairTabIDNone ? splitRatio : 0.5
    self.pinID = pinID
    self.name = name
    self.peekParentID = peekParentID
    self.peekID = peekID
    self.spaceID = spaceID
    self.browserID = browserID
    self.title = title
    self.url = url.flatMap(URL.init(string:))
    urlText = url ?? ""
    displayHost = self.url?.host()
    isNewTabPage = url == "chrome://newtab/"
    // The engine's two agree; without a level, an HTTPS page is secure.
    let level = securityLevel ?? (isNotSecure ? .warning : self.url?.scheme == "https" ? .secure : .none)
    self.securityLevel = level
    self.isNotSecure = level == .warning || level == .dangerous
    self.isLoading = isLoading
    self.loadProgress = loadProgress
    self.canGoBack = canGoBack
    self.canGoForward = canGoForward
    self.isAudible = isAudible
    self.isMuted = isMuted
    self.isCrashed = isCrashed
    self.indicators = indicators
    self.infobars = infobars
  }

  /// A copy with some fields changed, as Chromium posts after a change.
  func with(
    title: String? = nil, url: String? = nil, isLoading: Bool? = nil, loadProgress: Double? = nil,
    isAudible: Bool? = nil, isMuted: Bool? = nil, canGoBack: Bool? = nil, canGoForward: Bool? = nil,
    isCrashed: Bool? = nil, indicators: TabIndicators? = nil, isNotSecure: Bool? = nil,
    peekParentID: TabID? = nil, peekID: TabID? = nil, spaceID: SpaceID? = nil, browserID: BrowserID? = nil,
    pinID: PinID?? = nil, name: String?? = nil, splitPartnerID: TabID? = nil, isLeadingPane: Bool? = nil,
    splitRatio: Double? = nil, splitName: String?? = nil, infobars: [any ClairInfobar]? = nil,
    favicon: NSImage?? = nil, mediaPlayback: MediaPlayback? = nil, mediaActions: MediaActions? = nil,
    playsSilentVideo: Bool? = nil, securityLevel: SecurityLevel? = nil, customIcon: String?? = nil
  ) -> FakeTab {
    FakeTab(
      id: tabID, title: title ?? self.title, url: url ?? (self.url?.absoluteString),
      isLoading: isLoading ?? self.isLoading, loadProgress: loadProgress ?? self.loadProgress,
      canGoBack: canGoBack ?? self.canGoBack,
      canGoForward: canGoForward ?? self.canGoForward, isAudible: isAudible ?? self.isAudible,
      isMuted: isMuted ?? self.isMuted, isCrashed: isCrashed ?? self.isCrashed,
      indicators: indicators ?? self.indicators, infobars: infobars ?? self.infobars,
      isNotSecure: isNotSecure ?? self.isNotSecure,
      peekParentID: peekParentID ?? self.peekParentID, peekID: peekID ?? self.peekID,
      spaceID: spaceID ?? self.spaceID, browserID: browserID ?? self.browserID, pinID: pinID ?? self.pinID,
      name: name ?? self.name, splitPartnerID: splitPartnerID ?? self.splitPartnerID,
      isLeadingPane: isLeadingPane ?? self.isLeadingPane, splitRatio: splitRatio ?? self.splitRatio,
      splitName: splitName ?? self.splitName, favicon: favicon ?? self.favicon,
      mediaPlayback: mediaPlayback ?? self.mediaPlayback, mediaActions: mediaActions ?? self.mediaActions,
      playsSilentVideo: playsSilentVideo ?? self.playsSilentVideo,
      securityLevel: securityLevel ?? (isNotSecure == nil && url == nil ? self.securityLevel : nil),
      customIcon: customIcon ?? self.customIcon)
  }

  /// A copy outside any split.
  func unsplit() -> FakeTab {
    with(splitPartnerID: ClairTabIDNone, isLeadingPane: false, splitRatio: 0.5, splitName: .some(nil))
  }
}

/// A stand-in for a pin snapshot.
final class FakePin: NSObject, ClairPin {
  let pinID: PinID
  let isFavorite: Bool
  let spaceID: SpaceID?
  let profileID: ProfileID
  let url: URL
  let title: String
  let name: String?
  let customIcon: String?
  var icon: NSImage?
  let tabID: TabID
  let tabs: [any ClairTab]
  let isAtPinnedURL: Bool
  let isListed: Bool
  let folderID: FolderID?
  let pinnedSplitID: PinnedSplitID?

  /// `isListed` is whether its page is open, unless it's given.
  init(
    id: PinID, isFavorite: Bool = false, spaceID: SpaceID? = FakeHost.homeID,
    profileID: ProfileID = FakeHost.defaultProfileID, url: String, title: String = "", name: String? = nil,
    tab: FakeTab? = nil, isAtPinnedURL: Bool = true, isListed: Bool? = nil, folderID: FolderID? = nil,
    pinnedSplitID: PinnedSplitID? = nil, customIcon: String? = nil
  ) {
    pinID = id
    self.customIcon = customIcon
    self.pinnedSplitID = pinnedSplitID
    self.isFavorite = isFavorite
    self.folderID = isFavorite ? nil : folderID
    self.spaceID = isFavorite ? nil : spaceID
    self.profileID = profileID
    self.url = URL(string: url)!
    self.title = title
    self.name = name
    tabID = tab?.tabID ?? ClairTabIDNone
    tabs = tab.map { [$0] } ?? []
    self.isAtPinnedURL = isAtPinnedURL
    self.isListed = isListed ?? (tab != nil)
  }
}

/// A stand-in for a folder snapshot.
final class FakeFolder: NSObject, ClairFolder {
  let folderID: FolderID
  let spaceID: SpaceID
  let parentFolderID: FolderID?
  let name: String
  let isOpen: Bool
  let items: [any ClairPinnedItem]

  init(
    id: FolderID, spaceID: SpaceID = FakeHost.homeID, parentFolderID: FolderID? = nil, name: String,
    isOpen: Bool = true, items: [any ClairPinnedItem] = []
  ) {
    folderID = id
    self.parentFolderID = parentFolderID
    self.spaceID = spaceID
    self.name = name
    self.isOpen = isOpen
    self.items = items
  }

  /// A folder holding pinned tabs only.
  convenience init(id: FolderID, spaceID: SpaceID = FakeHost.homeID, name: String, isOpen: Bool = true, pins: [any ClairPin]) {
    self.init(id: id, spaceID: spaceID, name: name, isOpen: isOpen, items: pins.map { FakePinnedItem(pin: $0) })
  }
}

/// A stand-in for a pinned or favorited split snapshot.
final class FakePinnedSplit: NSObject, ClairPinnedSplit {
  let pinnedSplitID: PinnedSplitID
  let isFavorite: Bool
  let spaceID: SpaceID?
  let folderID: FolderID?
  let profileID: ProfileID
  let pins: [any ClairPin]
  let ratio: Double
  let name: String?

  init(
    id: PinnedSplitID, isFavorite: Bool = false, spaceID: SpaceID? = FakeHost.homeID, folderID: FolderID? = nil,
    profileID: ProfileID = FakeHost.defaultProfileID, pins: [any ClairPin], ratio: Double = 0.5, name: String? = nil
  ) {
    pinnedSplitID = id
    self.name = name
    self.isFavorite = isFavorite
    self.spaceID = isFavorite ? nil : spaceID
    self.folderID = isFavorite ? nil : folderID
    self.profileID = profileID
    self.pins = pins
    self.ratio = ratio
  }
}

/// A stand-in for a pinned item snapshot: a pin, a split or a folder.
final class FakePinnedItem: NSObject, ClairPinnedItem {
  let pin: (any ClairPin)?
  let split: (any ClairPinnedSplit)?
  let folder: (any ClairFolder)?

  init(pin: any ClairPin) {
    self.pin = pin
    split = nil
    folder = nil
  }

  init(split: any ClairPinnedSplit) {
    pin = nil
    self.split = split
    folder = nil
  }

  init(folder: any ClairFolder) {
    pin = nil
    split = nil
    self.folder = folder
  }
}

/// A stand-in for an infobar snapshot.
final class FakeInfobar: NSObject, ClairInfobar {
  let infobarID: Int
  let message: String
  let linkText: String?
  let okButtonLabel: String?
  let cancelButtonLabel: String?
  var icon: NSImage?

  init(id: Int, message: String, linkText: String? = nil, ok: String? = nil, cancel: String? = nil) {
    infobarID = id
    self.message = message
    self.linkText = linkText
    okButtonLabel = ok
    cancelButtonLabel = cancel
  }
}

/// A stand-in for an autocomplete suggestion.
final class FakeSuggestion: NSObject, ClairSuggestion {
  let suggestionID: Int
  let kind: SuggestionKind
  let contents: String
  let descriptionText: String
  let destination: URL?
  /// A search's terms or, near enough to Chromium's, the page's address.
  let fieldText: String
  var icon: NSImage?
  let hasTabMatch: Bool
  let keyword: String?
  let keywordName: String?
  var keywordIcon: NSImage?
  let keywordSearchURL: URL?
  let canDelete: Bool

  init(
    id: Int, kind: SuggestionKind = .history, contents: String, description: String = "",
    destination: String? = nil, hasTabMatch: Bool = false, keyword: String? = nil, keywordName: String? = nil,
    keywordIcon: NSImage? = nil, keywordSearch: String? = nil, canDelete: Bool = false
  ) {
    self.canDelete = canDelete
    suggestionID = id
    self.kind = kind
    self.contents = contents
    descriptionText = description
    self.destination = destination.flatMap(URL.init(string:))
    var address = destination ?? ""
    if address.hasSuffix("/"), address.count(where: { $0 == "/" }) == 3 { address.removeLast() }
    fieldText = kind == .search ? contents : address
    keywordSearchURL = keywordSearch.flatMap(URL.init(string:))
    self.hasTabMatch = hasTabMatch
    self.keyword = keyword
    self.keywordName = keywordName
    self.keywordIcon = keywordIcon
  }
}

/// A stand-in for an extension confirmation snapshot.
final class FakeExtensionPrompt: NSObject, ClairExtensionPrompt {
  let promptID: Int
  let kind: ExtensionPromptKind
  let extensionName: String
  var icon: NSImage?
  let requestedByName: String?
  let permissions: [String]
  let title: String
  let permissionsHeading: String
  let acceptLabel: String
  let cancelLabel: String

  init(
    id: Int, kind: ExtensionPromptKind, name: String, requestedBy: String? = nil, permissions: [String] = [],
    title: String = "", heading: String = "", accept: String = "", cancel: String = ""
  ) {
    promptID = id
    self.kind = kind
    extensionName = name
    requestedByName = requestedBy
    self.permissions = permissions
    self.title = title
    permissionsHeading = heading
    acceptLabel = accept
    cancelLabel = cancel
  }
}

/// A stand-in for an extension action snapshot.
final class FakeExtensionAction: NSObject, ClairExtensionAction {
  let extensionID: String
  let name: String
  let title: String
  var icon: NSImage?
  let badgeText: String
  let badgeBackgroundColor: NSColor?
  let badgeTextColor: NSColor?
  let isPinned: Bool
  let isEnabled: Bool
  let hasPopup: Bool

  init(
    id: String, name: String, title: String? = nil, badge: String = "", badgeBackground: NSColor? = nil, badgeTextColor: NSColor? = nil,
    pinned: Bool = true, enabled: Bool = true, popup: Bool = true
  ) {
    extensionID = id
    self.name = name
    self.title = title ?? name
    badgeText = badge
    badgeBackgroundColor = badgeBackground
    self.badgeTextColor = badgeTextColor
    isPinned = pinned
    isEnabled = enabled
    hasPopup = popup
  }
}

/// A stand-in for a download snapshot.
final class FakeDownload: NSObject, ClairDownload {
  let downloadID: String
  let fileName: String
  let state: DownloadState
  let receivedBytes: Int64
  let totalBytes: Int64
  let failure: DownloadFailure
  let failureText: String?
  let canResume: Bool
  let isSeen: Bool
  let timeLeft: TimeInterval
  let finishedAt: Date?

  init(
    id: String, fileName: String, state: DownloadState = .inProgress, received: Int64 = 0, total: Int64 = 0,
    failure: DownloadFailure = .other, failureText: String? = nil, canResume: Bool = false, seen: Bool = false,
    timeLeft: TimeInterval = -1, finishedAt: Date? = nil
  ) {
    downloadID = id
    self.fileName = fileName
    self.state = state
    receivedBytes = received
    totalBytes = total
    self.failure = failure
    self.failureText = failureText
    self.canResume = canResume
    isSeen = seen
    self.timeLeft = timeLeft
    self.finishedAt = finishedAt
  }
}

/// A stand-in for Chromium's autocomplete session. Tests post suggestions to
/// its delegate with `post(_:finished:)`.
final class FakeAutocomplete: NSObject, ClairAutocomplete {
  let mode: CommandBarMode
  weak var delegate: (any ClairAutocompleteDelegate)?
  private(set) var keyword: String?
  private(set) var keywordName: String?
  /// Tests set it to stand in for the engine's icon arriving later.
  var keywordIcon: NSImage?

  private(set) var queries: [String] = []
  private(set) var opened: [(suggestionID: Int, disposition: OpenDisposition)] = []
  /// The IDs passed to `delete(suggestion:)` for deletable suggestions.
  private(set) var deleted: [Int] = []
  /// Runs on each deletion, as Chromium sends the shorter list during the call.
  var onDelete: ((Int) -> Void)?
  private(set) var isStopped = false
  /// Whether the arrow keys hold the list still.
  private(set) var isHeld = false
  /// The suggestions most recently posted.
  private(set) var suggestions: [FakeSuggestion] = []

  init(mode: CommandBarMode, delegate: any ClairAutocompleteDelegate) {
    self.mode = mode
    self.delegate = delegate
  }

  func query(_ text: String) {
    guard !isStopped else { return }
    isHeld = false
    queries.append(text)
  }

  func holdSuggestions() {
    isHeld = true
  }

  func acceptKeyword(ofSuggestion suggestionID: Int, text: String) {
    guard !isStopped, let suggestion = suggestions.first(where: { $0.suggestionID == suggestionID }) else {
      return
    }
    keyword = suggestion.keyword
    keywordName = suggestion.keywordName
    keywordIcon = suggestion.keywordIcon
    query(text)
  }

  func clearKeyword(text: String) {
    guard !isStopped else { return }
    keyword = nil
    keywordName = nil
    keywordIcon = nil
    query(text)
  }

  func open(suggestion suggestionID: Int, disposition: OpenDisposition) {
    guard !isStopped else { return }
    opened.append((suggestionID, disposition))
  }

  func delete(suggestion suggestionID: Int) {
    guard !isStopped, suggestions.contains(where: { $0.suggestionID == suggestionID && $0.canDelete }) else {
      return
    }
    deleted.append(suggestionID)
    onDelete?(suggestionID)
  }

  func stop() {
    isStopped = true
  }

  /// Sends suggestions to the delegate, as Chromium does when results arrive.
  func post(_ suggestions: [FakeSuggestion], finished: Bool = true) {
    guard !isStopped else { return }
    self.suggestions = suggestions
    delegate?.autocomplete(self, didUpdate: suggestions, finished: finished)
  }
}

/// A stand-in for a history menu item.
final class FakeHistoryItem: NSObject, ClairHistoryItem {
  let itemID: Int
  let kind: HistoryItemKind
  let title: String
  let url: URL?
  let icon: NSImage?

  init(id: Int, title: String, url: String? = nil, icon: NSImage? = nil, kind: HistoryItemKind = .page) {
    itemID = id
    self.kind = kind
    self.title = title
    self.url = url.flatMap(URL.init(string:))
    self.icon = icon
  }

  /// "Show Full History", as Chromium lists it last.
  static func showFullHistory(id: Int) -> FakeHistoryItem {
    FakeHistoryItem(id: id, title: "Show Full History", kind: .showFullHistory)
  }

  func with(icon: NSImage?) -> FakeHistoryItem {
    FakeHistoryItem(id: itemID, title: title, url: url?.absoluteString, icon: icon, kind: kind)
  }
}

/// A stand-in for Chromium's history menu session. Tests post late favicons
/// with `setIcon(_:forItem:)`.
final class FakeHistoryMenu: NSObject, ClairHistoryMenu {
  let direction: HistoryDirection
  weak var delegate: (any ClairHistoryMenuDelegate)?
  private(set) var items: [any ClairHistoryItem]
  private(set) var opened: [(itemID: Int, disposition: OpenDisposition)] = []
  private(set) var isClosed = false

  init(direction: HistoryDirection, items: [FakeHistoryItem], delegate: any ClairHistoryMenuDelegate) {
    self.direction = direction
    self.items = items
    self.delegate = delegate
  }

  func open(item itemID: Int, disposition: OpenDisposition) {
    guard !isClosed else { return }
    opened.append((itemID, disposition))
    isClosed = true
  }

  func close() {
    isClosed = true
  }

  /// A favicon arrived for an item, as Chromium's favicon service reports.
  func setIcon(_ icon: NSImage, forItem itemID: Int) {
    guard !isClosed else { return }
    items = items.map { item in
      guard item.itemID == itemID, let fake = item as? FakeHistoryItem else { return item }
      return fake.with(icon: icon)
    }
    delegate?.historyMenu(self, itemsDidChange: items)
  }
}

/// A stand-in for `ClairNativeWindow`: records where ClairUI puts the window
/// controls.
final class FakeWindow: NSWindow, ClairWindowControls {
  var windowControlsOrigin = CGPoint.zero
  var windowControlsHidden = false

  /// Where the test puts it: AppKit would move it onto the screen, and fit
  /// it to that, as it shows.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}


/// A stand-in for Chromium's `ClairBrowser`. Its helpers change the tabs and
/// tell the host's observers and the window through the same calls Chromium
/// makes, and it records the commands ClairUI sends. It keeps the engine's
/// Space rules: the shown Space follows the active tab, a new tab joins the
/// shown Space, and closing the active row shows the row the user came from,
/// or the row above, or the row below, or else no tab. A regular window lists
/// every tab of its Space and takes one another window holds, leaving that
/// window a still.
final class FakeBrowser: NSObject, ClairBrowser {
  let host: FakeHost
  let window: NSWindow & ClairWindowControls
  let profileKind: ProfileKind
  let isBlank: Bool
  /// The shown Space's, as each window's browser is of one profile.
  var profileID: ProfileID? {
    guard profileKind == .regular else { return nil }
    return host.spaces.first { $0.spaceID == shownSpaceID }?.profileID ?? FakeHost.defaultProfileID
  }
  /// Whether it shows the user's Spaces: not an incognito, guest or blank window.
  var showsSpaces: Bool { profileKind == .regular && !isBlank }
  let browserID: BrowserID
  private(set) var shownSpaceID: SpaceID
  /// None while the window shows a still or no tab, over the engine's hidden
  /// placeholder tab.
  private(set) var activeTabID: TabID = ClairTabIDNone
  private(set) var devToolsView: NSView?
  private(set) var devToolsLayout = DevToolsLayout(dockSide: .none, pageBounds: .zero, hidesPage: false)
  private(set) var extensionActions: [any ClairExtensionAction] = []
  private(set) var downloads: [any ClairDownload] = []
  private(set) var downloadProgress = DownloadProgress()

  // The still.
  private(set) var stillTabID: TabID = ClairTabIDNone
  private(set) var stillImage: NSImage?
  /// Whether Clair opened the window at launch: it then falls back to a
  /// Space's most recently active tab where it never showed one.
  var openedAtLaunch = true
  /// The page's copy the next still gets; nil as when the copy fails.
  var nextStillImage: NSImage? = NSImage(size: NSSize(width: 4, height: 4))

  /// The window ClairUI returned for this browser. Weak, since it holds the
  /// browser: most tests never close it, and it would outlive them.
  weak var clairWindow: (any ClairWindow)?
  private static var nextBrowserID: BrowserID = 1

  /// The row the user selected the active tab from, or none.
  private(set) var cameFromID: TabID = ClairTabIDNone
  /// The tab last active in each Space, in this window.
  private var lastActive: [SpaceID: TabID] = [:]
  /// While Clair picks the next tab before a close, which sets no came-from.
  private var isChoosingNext = false

  /// Every command ClairUI sent, in order, such as "activate 2".
  private(set) var commands: [String] = []
  private(set) var autocompleteSessions: [FakeAutocomplete] = []
  private(set) var historyMenus: [FakeHistoryMenu] = []
  /// What a history menu lists in each direction; empty means the active tab
  /// can't go that way, and no session starts.
  var historyItems: [HistoryDirection: [FakeHistoryItem]] = [:]
  private(set) var isClosed = false

  init(host: FakeHost = FakeHost(), profileKind: ProfileKind = .regular, isBlank: Bool = false) {
    self.host = host
    self.profileKind = profileKind
    self.isBlank = isBlank
    browserID = Self.nextBrowserID
    Self.nextBrowserID += 1
    // A new window shows the Space last shown; incognito, guest and blank
    // windows have a Space of their own.
    if isBlank {
      shownSpaceID = "window-\(browserID)"
    } else if profileKind == .regular {
      shownSpaceID = host.isSpace(host.lastShownSpaceID) ? host.lastShownSpaceID : host.spaces[0].spaceID
    } else {
      // One Space for the off-the-record profile's windows, which list
      // their own tabs.
      shownSpaceID = "private-\(profileKind.rawValue)"
    }
    window = FakeWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1200, height: 800), styleMask: [.titled, .closable, .resizable],
      backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    super.init()
    host.register(self)
  }

  /// The model ClairUI keeps for this host.
  var spaces: SpacesModel { host.spacesModel }

  /// The tabs of the Space the window shows, in the Space's order, Peeks
  /// included: what its sidebar lists. Every window's in a regular window,
  /// its own in an incognito, guest or blank one.
  var tabs: [any ClairTab] { listed(inSpace: shownSpaceID) }

  /// Every tab the window holds, in any Space.
  var allTabs: [FakeTab] { host.tabs(ofBrowser: browserID) }

  private func listed(inSpace spaceID: SpaceID) -> [FakeTab] {
    showsSpaces ? host.list(spaceID) : windowTabs(inSpace: spaceID)
  }

  /// The tabs of a Space the window holds, as its tab strip has them.
  private func windowTabs(inSpace spaceID: SpaceID) -> [FakeTab] {
    host.list(spaceID).filter { $0.browserID == browserID }
  }

  /// A tab the window holds.
  private func tab(_ tabID: TabID) -> FakeTab? {
    host.tab(tabID).flatMap { $0.browserID == browserID ? $0 : nil }
  }

  /// A tab the window lists in some Space, whichever window holds it: the
  /// tabs ClairUI's commands may name.
  private func rowTab(_ tabID: TabID) -> FakeTab? {
    guard let tab = host.tab(tabID) else { return nil }
    if tab.browserID == browserID { return tab }
    guard showsSpaces, host.isSpace(tab.spaceID) || tab.pinID != nil,
      host.browser(tab.browserID)?.showsSpaces == true
    else { return nil }
    return tab
  }

  /// The open pinned tabs of the Space the window shows, in the pins' order.
  var pinnedTabs: [FakeTab] {
    showsSpaces ? host.pinRecords(inSpace: shownSpaceID).compactMap { host.boundTab(of: $0.id) } : []
  }

  /// The rows of open tabs Clair picks the next tab from: open pinned tabs,
  /// of a closed folder's those it lists, then Today rows.
  var openRows: [TabID] {
    let listed = showsSpaces ? host.rowPins(inSpace: shownSpaceID) : []
    return listed.compactMap { host.boundTab(of: $0)?.tabID } + TabListLogic.rows(tabs).map(\.tabID)
  }

  /// The window holding a tab.
  private func holder(of tab: FakeTab) -> FakeBrowser? {
    tab.browserID == browserID ? self : host.browser(tab.browserID)
  }

  /// Changes a Space's list and tells the observers.
  private func mutate(_ spaceID: SpaceID, _ change: (inout [FakeTab]) -> Void) {
    var list = host.list(spaceID)
    change(&list)
    host.setList(list, inSpace: spaceID)
  }

  /// The index in a Space's list of the window's row at `index`, counting
  /// only the tabs the window lists: before it, or after the last.
  private func spaceIndex(forWindowIndex index: Int, inSpace spaceID: SpaceID) -> Int {
    let list = host.list(spaceID)
    let mine = listed(inSpace: spaceID)
    if index <= 0 { return 0 }
    if index < mine.count, let at = list.firstIndex(where: { $0.tabID == mine[index].tabID }) {
      return at
    }
    if let last = mine.last, let at = list.firstIndex(where: { $0.tabID == last.tabID }) {
      return at + 1
    }
    return list.count
  }

  // MARK: Helpers that change the browser as Chromium would

  /// Adds a tab to the Space the window shows, at `index` among the tabs
  /// the window lists there (default: the top, as Clair places new tabs),
  /// and returns it. It becomes active if `activate` or if it's the window's
  /// only tab.
  @discardableResult
  func addTab(title: String = "", url: String? = nil, at index: Int = 0, activate: Bool = true) -> FakeTab {
    let tab = FakeTab(id: host.newTabID(), title: title, url: url, spaceID: shownSpaceID, browserID: browserID)
    host.pageViews[tab.tabID] = NSView()
    let at = spaceIndex(forWindowIndex: index, inSpace: shownSpaceID)
    mutate(shownSpaceID) { $0.insert(tab, at: min(at, $0.count)) }
    clairWindow?.tabDidOpen(tab.tabID)
    if activate || allTabs.count == 1 {
      setActive(tab.tabID)
    }
    return tab
  }

  /// Replaces a tab's snapshot and posts it.
  func change(_ tab: FakeTab) {
    host.replace(tab)
  }

  /// Moves a tab within its Space's list, alone, as an extension might.
  func moveTab(_ tabID: TabID, to index: Int) {
    guard let tab = tab(tabID) else { return }
    mutate(tab.spaceID) { list in
      list.removeAll { $0.tabID == tabID }
      list.insert(tab, at: max(0, min(index, list.count)))
    }
  }

  /// Closes a tab as Chromium does on its own, as when its page closes
  /// itself. If it was active, Chromium picks the tab after it in the strip,
  /// or before it, which may be in another Space; the window then shows that
  /// tab's Space. A window showing a still of it shows no tab.
  func closeTabNow(_ tabID: TabID) {
    host.operation {
      guard let tab = tab(tabID) else { return }
      // The other pane stays, by itself.
      if tab.splitPartnerID != ClairTabIDNone {
        host.clearSplit(tabID)
      }
      // A bound tab closing leaves its pin, unbound.
      if let pinID = tab.pinID, host.boundTab(of: pinID)?.tabID == tabID {
        host.pageViews[tabID] = nil
        if cameFromID == tabID {
          cameFromID = ClairTabIDNone
        }
        host.unbind(pinID)
        if activeTabID == tabID {
          cameFromID = ClairTabIDNone
          isChoosingNext = true
          setActive(TabListLogic.rows(tabs).first?.tabID ?? ClairTabIDNone)
          isChoosingNext = false
        }
        host.tabClosed(tabID)
        return
      }
      var next = ClairTabIDNone
      if activeTabID == tabID {
        let strip = allTabs
        if let index = strip.firstIndex(where: { $0.tabID == tabID }) {
          let others = windowTabs(inSpace: tab.spaceID).filter { $0.tabID != tabID }
          let inSpaceIndex = windowTabs(inSpace: tab.spaceID).firstIndex { $0.tabID == tabID } ?? 0
          if !others.isEmpty {
            next = others[min(inSpaceIndex, others.count - 1)].tabID
          } else if strip.count > 1 {
            next = strip[index + 1 < strip.count ? index + 1 : index - 1].tabID
          }
        }
      }
      host.pageViews[tabID] = nil
      mutate(tab.spaceID) { $0.removeAll { $0.tabID == tabID } }
      if cameFromID == tabID {
        cameFromID = ClairTabIDNone
      }
      if activeTabID == tabID {
        // A close that changes the active tab clears the came-from.
        cameFromID = ClairTabIDNone
        isChoosingNext = true
        setActive(next)
        isChoosingNext = false
      }
      host.tabClosed(tabID)
    }
  }

  /// Makes a tab active, as Chromium does for any reason. The window shows
  /// the tab's Space, and remembers the row the user came from. The
  /// placeholder, `ClairTabIDNone` here, leaves both alone; any tab ends the
  /// still.
  func setActive(_ tabID: TabID) {
    host.operation {
      let previous = activeTabID
      activeTabID = tabID
      if let tab = tab(tabID) {
        host.stamp(tabID)
        host.tabShown(tab)
        if previous == ClairTabIDNone {
          // Taking the still's tab back keeps the came-from; moving on doesn't.
          let row = tab.peekParentID != ClairTabIDNone ? tab.peekParentID : tab.tabID
          if row != stillTabID {
            cameFromID = ClairTabIDNone
          }
        } else if !isChoosingNext, previous != tabID, let from = self.tab(previous) {
          let row = from.peekParentID != ClairTabIDNone ? from.peekParentID : from.tabID
          if row != tabID && row != tab.peekParentID {
            cameFromID = row
          }
        }
        // A favorite's tab belongs to no Space, and leaves the window's.
        if !tab.spaceID.isEmpty {
          lastActive[tab.spaceID] = tabID
          if tab.spaceID != shownSpaceID {
            setShown(tab.spaceID)
          }
        } else {
          lastActive[shownSpaceID] = tabID
        }
      }
      if tabID != ClairTabIDNone, stillTabID != ClairTabIDNone {
        endStill()
      }
      clairWindow?.activeTabDidChange(tabID)
      // The row shown until now goes back to a window with a still of it,
      // if no window shows it.
      if let from = self.tab(previous) {
        let row = from.peekParentID != ClairTabIDNone ? from.peekParentID : from.tabID
        let newRow = self.tab(tabID).map { $0.peekParentID != ClairTabIDNone ? $0.peekParentID : $0.tabID }
        if row != newRow {
          host.giveBack(row)
        }
      }
    }
  }

  private func setShown(_ spaceID: SpaceID) {
    let previous = shownSpaceID
    shownSpaceID = spaceID
    if showsSpaces {
      host.lastShownSpaceID = spaceID
    }
    clairWindow?.shownSpaceDidChange(spaceID, from: previous, swappedInFor: ClairBrowserIDNone)
  }

  /// The row to show before the active row `rowID` leaves the Space: the
  /// row the user came from, if it's still listed, or the nearest row above,
  /// or below, from every window's rows. With `avoidingShown`, for a close
  /// another window started, none another window shows.
  func nextRow(leaving rowID: TabID, avoidingShown: Bool = false) -> TabID? {
    // Open pinned tabs, then Today rows; unopened pins are passed over, and a
    // favorite counts as came-from.
    let rows = openRows
    let isFavorite = host.isFavoriteTab(rowID)
    let index = rows.firstIndex(of: rowID)
    guard index != nil || isFavorite else { return nil }
    let usable = { (row: TabID) in row != rowID && (!avoidingShown || !self.host.isShown(row, except: self)) }
    if cameFromID != ClairTabIDNone, rows.contains(cameFromID) || host.isFavoriteTab(cameFromID), usable(cameFromID) {
      return cameFromID
    }
    guard let index else { return rows.first(where: usable) }
    if let above = rows[..<index].last(where: usable) { return above }
    return rows[(index + 1)...].first(where: usable)
  }

  /// Shows `row`, or its Peek, taking it from another window if need be.
  private func activateRow(_ row: TabID) {
    guard let tab = host.tab(row) else { return }
    let target = tab.pinID != nil ? row : TabListLogic.tabToActivate(forRow: row, in: host.list(tab.spaceID))
    if self.tab(target) != nil {
      setActive(target)
    } else {
      take(target)
    }
  }

  /// Shows `row`, or its Peek, as Clair's choice of the next tab, which sets
  /// no came-from.
  private func choose(_ row: TabID) {
    isChoosingNext = true
    activateRow(row)
    isChoosingNext = false
    cameFromID = ClairTabIDNone
  }

  /// Whether `tabID` is the row the window shows: the active tab, or the
  /// parent of the active Peek.
  func isActiveRow(_ tabID: TabID) -> Bool {
    activeTabID != ClairTabIDNone
      && TabListLogic.highlightedRow(activeTabID: activeTabID, in: tabs + pinnedTabs) == tabID
  }

  /// The active tab moved to another Space; the window shows that Space, with
  /// the tab still active.
  func followActiveTab() {
    guard let tab = tab(activeTabID), tab.spaceID != shownSpaceID else { return }
    lastActive[tab.spaceID] = tab.tabID
    setShown(tab.spaceID)
    clairWindow?.activeTabDidChange(activeTabID)
  }

  /// `tabID` was reopened in another profile; it closes at once with its
  /// Peek, without its page asking, and picks no next tab.
  func closeReopened(_ tabID: TabID) {
    guard let tab = tab(tabID) else { return }
    if let peek = self.tab(tab.peekID) {
      closeTabNow(peek.tabID)
    }
    closeTabNow(tabID)
  }

  /// Closes a tab this window holds as Clair does, first showing the next
  /// tab if it's the active row. With none to show, the window shows no tab,
  /// with the command bar.
  fileprivate func closeAsClair(_ tabID: TabID, forAnotherWindow: Bool = false) {
    guard let tab = tab(tabID) else { return }
    // A pane of the shown split closes alone, and the other shows by itself;
    // a pinned split's pane leaves its item.
    if let partner = self.tab(tab.splitPartnerID), isShowingSplit(of: tabID) {
      if let pinID = tab.pinID, let other = partner.pinID,
        let split = host.pinRecord(pinID)?.splitID, host.pinRecord(other)?.splitID == split
      {
        host.takeOutOfSplit(pinID)
      }
      if activeTabID == tabID || self.tab(activeTabID)?.peekParentID == tabID {
        isChoosingNext = true
        setActive(partner.tabID)
        isChoosingNext = false
      }
      closeTabNow(tabID)
      return
    }
    if isActiveRow(tabID) {
      if let next = nextRow(leaving: tabID, avoidingShown: forAnotherWindow) {
        choose(next)
      } else if tab.peekParentID == ClairTabIDNone {
        showNoTab(commandBar: true)
      }
    }
    closeTabNow(tabID)
  }

  /// The window shows no tab, with the command bar for a new one if
  /// `commandBar`.
  func showNoTab(commandBar: Bool) {
    if stillTabID != ClairTabIDNone { endStill() }
    cameFromID = ClairTabIDNone
    setActive(ClairTabIDNone)
    if commandBar { openCommandBar() }
  }

  private func openCommandBar() {
    guard let clairWindow, !clairWindow.commandBarIsOpen else { return }
    clairWindow.showCommandBar(mode: .newTab)
  }

  // MARK: Tabs shared across windows

  /// Moves `tabID`, with its Peek, here and activates it. The window
  /// holding it keeps a still if it showed it.
  func take(_ tabID: TabID) {
    guard let tab = rowTab(tabID), tab.browserID != browserID, let holder = holder(of: tab) else { return }
    let row = tab.peekParentID != ClairTabIDNone ? tab.peekParentID : tab.tabID
    // A split comes whole, both panes with their Peeks.
    let partner = host.tab(row)?.splitPartnerID ?? ClairTabIDNone
    let panes = partner == ClairTabIDNone ? [row] : [row, partner]
    if panes.contains(where: holder.isActiveRow) {
      holder.beginStill(of: row)
    }
    for pane in panes {
      moveFamilyHere(pane)
    }
    setActive(tabID)
  }

  /// Moves `row` and its Peek into this window, keeping their place.
  fileprivate func moveFamilyHere(_ row: TabID) {
    guard let tab = host.tab(row) else { return }
    if let pinID = tab.pinID, host.boundTab(of: pinID)?.tabID == row {
      host.rebind(pinID, to: tab.with(browserID: browserID))
      return
    }
    let family: Set<TabID> = [row, tab.peekID]
    mutate(tab.spaceID) { list in
      for index in list.indices where family.contains(list[index].tabID) {
        list[index] = list[index].with(browserID: browserID)
      }
    }
  }

  /// Another window took `row`, which this window showed.
  fileprivate func beginStill(of row: TabID) {
    stillTabID = row
    stillImage = nextStillImage
    clairWindow?.stillDidChange()
    setActive(ClairTabIDNone)
  }

  /// Another tab became active.
  private func endStill() {
    stillTabID = ClairTabIDNone
    stillImage = nil
    clairWindow?.stillDidChange()
  }

  /// The still's tab closed: the window shows no tab, with the command bar.
  func stillTabClosedForHost() {
    stillTabID = ClairTabIDNone
    stillImage = nil
    clairWindow?.stillDidChange()
    cameFromID = ClairTabIDNone
    openCommandBar()
  }

  /// Takes back the tab of its still, which no window shows any more,
  /// without becoming key.
  func takeBack(_ row: TabID) {
    guard stillTabID == row else { return }
    activateRow(row)
  }

  /// The window became key, as when the user clicks in it: it becomes the
  /// most recently active, and takes back the tab of its still.
  func becomeKey() {
    host.operation {
      host.activated(self)
      if stillTabID != ClairTabIDNone {
        activateRow(stillTabID)
      }
    }
  }

  /// Hands every tab to the most recently active other regular window. Returns
  /// whether there was one.
  private func handTabsToAnotherWindow() -> Bool {
    guard showsSpaces, let target = host.mostRecentBrowser(except: self) else { return false }
    let rows = allTabs.filter { $0.peekParentID == ClairTabIDNone }.map(\.tabID)
    for row in rows {
      target.moveFamilyHere(row)
      // A third window with a still of it takes it back.
      host.giveBack(row)
    }
    if target.stillTabID != ClairTabIDNone, target.tab(target.stillTabID) != nil {
      target.activateRow(target.stillTabID)
    }
    return true
  }

  /// Opens a Peek of `parent` right after it in its Space and shows it, as a
  /// Shift+click does in Chromium.
  @discardableResult
  func openPeek(of parent: TabID, title: String = "", url: String? = nil) -> FakeTab? {
    guard let parentTab = tab(parent) else { return nil }
    let peek = FakeTab(
      id: host.newTabID(), title: title, url: url, peekParentID: parent, spaceID: parentTab.spaceID,
      browserID: browserID)
    host.pageViews[peek.tabID] = NSView()
    mutate(parentTab.spaceID) { list in
      guard let index = list.firstIndex(where: { $0.tabID == parent }) else { return }
      list[index] = parentTab.with(peekID: peek.tabID)
      list.insert(peek, at: index + 1)
    }
    setActive(peek.tabID)
    return peek
  }

  /// Unlinks a Peek from its parent, as expanding it or Chromium's own moves
  /// do.
  func unlinkPeek(_ peekID: TabID) {
    guard let peek = tab(peekID) else { return }
    mutate(peek.spaceID) { list in
      if let parentIndex = list.firstIndex(where: { $0.tabID == peek.peekParentID }) {
        list[parentIndex] = list[parentIndex].with(peekID: ClairTabIDNone)
      }
      if let index = list.firstIndex(where: { $0.tabID == peekID }) {
        list[index] = peek.with(peekParentID: ClairTabIDNone)
      }
    }
  }

  /// Marks the Peek of `parent` as closing, as the engine does before it
  /// activates the parent: the parent stops reporting it, the Peek keeps its
  /// parent.
  func beginClosingPeek(of parent: TabID) {
    guard let tab = tab(parent) else { return }
    mutate(tab.spaceID) { list in
      if let index = list.firstIndex(where: { $0.tabID == parent }) {
        list[index] = tab.with(peekID: ClairTabIDNone)
      }
    }
  }

  /// What the engine copies of a Peek's page as it closes; nil for a copy
  /// that failed.
  var peekPicture: NSImage?

  /// Keeps an Esc in the active Peek, as its page does with a dialog open.
  func keepEscape(for duration: TimeInterval = 1) {
    clairWindow?.peekDidKeepEscape(for: duration)
  }

  /// The Peek's ID for a parent or a Peek, or nil.
  private func peek(of tabID: TabID) -> FakeTab? {
    guard let tab = tab(tabID) else { return nil }
    let peekID = tab.peekParentID != ClairTabIDNone ? tab.tabID : tab.peekID
    return self.tab(peekID)
  }

  func setDevTools(_ view: NSView?, layout: DevToolsLayout) {
    devToolsView = view
    devToolsLayout = layout
    clairWindow?.devToolsDidChange()
  }

  /// Asks the window to confirm, as Chromium does.
  func showExtensionPrompt(_ prompt: FakeExtensionPrompt) {
    clairWindow?.showExtensionPrompt(prompt)
  }

  func dismissExtensionPrompt(_ promptID: Int) {
    clairWindow?.dismissExtensionPrompt(promptID)
  }

  func setExtensionActions(_ actions: [FakeExtensionAction]) {
    extensionActions = actions
    clairWindow?.extensionActionsDidChange(actions)
  }

  func setDownloads(_ downloads: [FakeDownload], progress: DownloadProgress = DownloadProgress()) {
    self.downloads = downloads
    downloadProgress = progress
    clairWindow?.downloadsDidChange(downloads, progress: progress)
  }

  /// Reports a download starting from this window, as Chromium does once its
  /// save path is decided.
  func startDownload(_ downloadID: String, fromPage: Bool = true) {
    clairWindow?.downloadDidStart(downloadID, fromPage: fromPage)
  }

  /// Closes the window as Chromium does once its tabs have closed.
  func closeWindow() {
    isClosed = true
    clairWindow?.browserDidClose()
  }

  /// The latest command bar session.
  var autocomplete: FakeAutocomplete? { autocompleteSessions.last }

  // MARK: ClairBrowser

  private func record(_ command: String) {
    guard !isClosed else { return }
    commands.append(command)
  }

  func pageView(for tabID: TabID) -> NSView? {
    tab(tabID) != nil ? host.pageViews[tabID] : nil
  }

  func isPointerOverScrollbar(of tabID: TabID) -> Bool {
    false
  }

  func moveAllTabs(toSpace spaceID: SpaceID) {
    record("moveAllTabs \(spaceID)")
  }

  func showSpace(_ spaceID: SpaceID) {
    host.operation {
      record("showSpace \(spaceID)")
      guard showsSpaces, host.isSpace(spaceID), spaceID != shownSpaceID else { return }
      // The tab last active there here, whichever window shows it now; else,
      // in a window opened at launch, the most recently active row.
      let list = host.list(spaceID)
      let rows = TabListLogic.rows(list).map(\.tabID)
      let last = lastActive[spaceID].flatMap { id -> TabID? in
        guard let tab = list.first(where: { $0.tabID == id }) else { return nil }
        return rows.contains(tab.peekParentID != ClairTabIDNone ? tab.peekParentID : id) ? id : nil
      }
      let recent = rows.max { host.lastActive(row: $0) < host.lastActive(row: $1) }
      setShown(spaceID)
      if let last {
        if tab(last) != nil { setActive(last) } else { take(last) }
      } else if openedAtLaunch, let recent {
        activateRow(recent)
      } else {
        // The command bar opens only in a Space that lists no tab.
        showNoTab(commandBar: list.isEmpty && host.pinRecords(inSpace: spaceID).isEmpty)
      }
    }
  }

  func activate(tab tabID: TabID) {
    #expect(!host.isPostingPins, "Tab \(tabID) activated as the engine changes the tab strip, which aborts")
    host.operation {
      record("activate \(tabID)")
      if tab(tabID) != nil {
        setActive(tabID)
      } else if rowTab(tabID) != nil {
        take(tabID)
      }
    }
  }

  func close(tab tabID: TabID) {
    host.operation {
      record("close \(tabID)")
      // Clair picks the next tab before it closes the active row, in the
      // window that holds it.
      guard let tab = rowTab(tabID) else { return }
      holder(of: tab)?.closeAsClair(tabID, forAnotherWindow: tab.browserID != browserID)
    }
  }

  func closeTabs(below tabID: TabID) {
    host.operation {
      record("closeBelow \(tabID)")
      // As the engine: from the tab's Peek, which stays (ClairPeeks::LastOfFamily),
      // over the rows of its Space, in whichever window holds each.
      guard let tab = rowTab(tabID) else { return }
      let list = listed(inSpace: tab.spaceID)
      let last = tab.peekID != ClairTabIDNone ? tab.peekID : tabID
      guard let index = list.firstIndex(where: { $0.tabID == last }) else { return }
      for below in list[(index + 1)...] {
        if let current = host.tab(below.tabID) {
          holder(of: current)?.closeAsClair(below.tabID, forAnotherWindow: current.browserID != browserID)
        }
      }
    }
  }

  func clearToday() {
    host.operation {
      record("clearToday")
      // As the engine (ClairBrowserWindow::ClearToday): the shown Space's
      // Today tabs, a split's two panes each, in whichever window holds
      // each, but those of the row this window shows or highlights; those
      // too when they are all there is. A Peek closes with its parent.
      let all = tabs + pinnedTabs
      @MainActor func row(of tabID: TabID) -> TabID { TabListLogic.highlightedRow(activeTabID: tabID, in: all) }
      let today = listed(inSpace: shownSpaceID).filter { $0.peekParentID == ClairTabIDNone }
      let shown = stillTabID != ClairTabIDNone ? stillTabID : row(of: activeTabID)
      let others = today.filter { row(of: $0.tabID) != shown }
      for tab in others.isEmpty ? today : others {
        guard let current = host.tab(tab.tabID) else { continue }
        holder(of: current)?.closeAsClair(tab.tabID, forAnotherWindow: current.browserID != browserID)
      }
    }
  }

  func move(tab tabID: TabID, to index: Int) {
    record("move \(tabID) \(index)")
    // As the engine: a tab and its Peek move as one in the Space's list, the
    // tab ending at `index` and its Peek right after it.
    guard let tab = rowTab(tabID) else { return }
    let peek = tab.peekID != ClairTabIDNone ? host.tab(tab.peekID) : nil
    let family = [tab] + (peek.map { [$0] } ?? [])
    mutate(tab.spaceID) { list in
      list.removeAll { candidate in family.contains { $0.tabID == candidate.tabID } }
      list.insert(contentsOf: family, at: max(0, min(index, list.count)))
    }
  }

  func closePeek(of tabID: TabID) {
    record("closePeek \(tabID)")
    if let tab = rowTab(tabID), tab.browserID != browserID {
      holder(of: tab)?.closePeekHere(of: tabID)
      return
    }
    closePeekHere(of: tabID)
  }

  fileprivate func closePeekHere(of tabID: TabID) {
    guard let peek = peek(of: tabID) else { return }
    // As the engine: the shown Peek is pictured, the parent stops reporting
    // it, then becomes active, then the Peek goes once its page has unloaded.
    if activeTabID == peek.tabID { clairWindow?.peekWillClose(peek.tabID, picture: peekPicture) }
    beginClosingPeek(of: peek.peekParentID)
    if activeTabID == peek.tabID {
      setActive(peek.peekParentID)
    }
    closeTabNow(peek.tabID)
  }

  func expandPeek(of tabID: TabID) {
    record("expandPeek \(tabID)")
    if let tab = rowTab(tabID), tab.browserID != browserID {
      holder(of: tab)?.expandPeekHere(of: tabID)
      return
    }
    expandPeekHere(of: tabID)
  }

  fileprivate func expandPeekHere(of tabID: TabID) {
    guard let peek = peek(of: tabID) else { return }
    unlinkPeek(peek.tabID)
    if activeTabID != peek.tabID {
      setActive(peek.tabID)
    }
  }

  // MARK: Split view

  /// Whether the window shows `tabID`'s split: the active tab, or the Peek's
  /// parent, is one of its panes.
  func isShowingSplit(of tabID: TabID) -> Bool {
    guard let tab = host.tab(tabID), tab.splitPartnerID != ClairTabIDNone else { return false }
    let active = self.tab(activeTabID)
    let shown = active.flatMap { $0.peekParentID != ClairTabIDNone ? $0.peekParentID : $0.tabID }
    return shown == tabID || shown == tab.splitPartnerID
  }

  /// Makes a split of two of the window's tabs, as the engine does once it
  /// holds both, `other` focused.
  func makeSplit(_ tabID: TabID, with otherID: TabID, otherLeading: Bool = false, ratio: Double = 0.5) {
    host.operation {
      if otherLeading {
        host.setSplit(otherID, tabID, ratio: ratio)
      } else {
        host.setSplit(tabID, otherID, ratio: ratio)
      }
      setActive(otherID)
    }
  }

  func split(tab tabID: TabID, with otherID: TabID, side: SplitSide) {
    host.operation {
      record("split \(tabID) \(otherID) \(side.rawValue)")
      guard tabID != otherID, let tab = rowTab(tabID), let other = rowTab(otherID),
        tab.peekParentID == ClairTabIDNone, other.peekParentID == ClairTabIDNone,
        tab.splitPartnerID == ClairTabIDNone, other.splitPartnerID == ClairTabIDNone
      else { return }
      // A pinned tab's or favorite's page stays with its pin, and its copy
      // joins the split. The split's row takes `tabID`'s place, or the Today
      // tab's where that's a copy.
      let first = copyOfPinned(tab), second = copyOfPinned(other)
      if first != tabID, second == otherID {
        moveRow(first, beside: second, after: side == .leading)
      } else {
        moveRow(second, beside: first, after: side == .trailing)
      }
      // Both come here first, as a take does.
      for row in [first, second].compactMap(rowTab) where row.browserID != browserID {
        moveFamilyHere(row.tabID)
      }
      makeSplit(first, with: second, otherLeading: side == .leading)
    }
  }

  func split(pin pinID: PinID, with tabID: TabID, side: SplitSide) -> Bool {
    var isMade = false
    host.operation {
      record("splitPin \(pinID) \(tabID) \(side.rawValue)")
      guard showsSpaces, let tab = rowTab(tabID), tab.peekParentID == ClairTabIDNone else { return }
      isMade = host.addToNewSplit(pinID, tab: tab, leading: side == .leading)
      guard isMade else { return }
      // The pinned tab's page opens if it isn't, and both show.
      openPin(pinID)
      setActive(tabID)
    }
    return isMade
  }

  /// The tab, or for a pinned tab's or favorite's page a copy of it, a new
  /// Today tab at the top of the shown Space.
  private func copyOfPinned(_ tab: FakeTab) -> TabID {
    guard let pinID = tab.pinID else { return tab.tabID }
    let record = host.pinRecord(pinID)
    return addCopy(title: tab.title, url: tab.urlText, name: record?.name, customIcon: record?.customIcon)
  }

  /// A new background Today tab at `url`, first in the shown Space.
  private func addCopy(title: String, url: String, name: String?, customIcon: String?) -> TabID {
    let copy = FakeTab(
      id: host.newTabID(), title: title, url: url, spaceID: shownSpaceID, browserID: browserID, name: name,
      customIcon: customIcon)
    host.pageViews[copy.tabID] = NSView()
    mutate(shownSpaceID) { $0.insert(copy, at: 0) }
    clairWindow?.tabDidOpen(copy.tabID)
    return copy.tabID
  }

  /// Moves a Today tab's row right before or after another's, in its Space.
  private func moveRow(_ tabID: TabID, beside anchorID: TabID, after: Bool) {
    guard let tab = host.tab(tabID), let anchor = host.tab(anchorID), tab.spaceID == anchor.spaceID else { return }
    mutate(tab.spaceID) { list in
      guard let moved = list.first(where: { $0.tabID == tabID }) else { return }
      list.removeAll { $0.tabID == tabID }
      let family = TabListLogic.rowFamily(anchorID, in: list)
      guard let first = list.firstIndex(where: { family.contains($0.tabID) }),
        let last = list.lastIndex(where: { family.contains($0.tabID) })
      else { return list.insert(moved, at: 0) }
      list.insert(moved, at: after ? last + 1 : first)
    }
  }

  func openCopy(ofPin pinID: PinID) -> TabID {
    var copy = ClairTabIDNone
    host.operation {
      record("openCopy \(pinID)")
      guard showsSpaces, let record = host.pinRecord(pinID) else { return }
      // A closed pin stays closed: the copy opens at its pinned URL.
      let bound = host.boundTab(of: pinID)
      copy = addCopy(
        title: bound?.title ?? record.title, url: bound?.urlText ?? record.url, name: record.name,
        customIcon: record.customIcon)
    }
    return copy
  }

  func duplicateSplit(of tabID: TabID) {
    host.operation {
      record("duplicateSplit \(tabID)")
      guard let tab = rowTab(tabID), let partner = host.tab(tab.splitPartnerID) else { return }
      if let pinID = tab.pinID, let splitID = host.pinRecord(pinID)?.splitID {
        duplicatePinnedSplitHere(splitID)
        return
      }
      let (lead, trail) = tab.isLeadingPane ? (tab, partner) : (partner, tab)
      let focused = host.lastActive(row: trail.tabID) > host.lastActive(row: lead.tabID) ? 1 : 0
      let copies = [lead, trail].map {
        addCopy(title: $0.title, url: $0.urlText, name: $0.name, customIcon: $0.customIcon)
      }
      // The row right below the split's.
      moveRow(copies[0], beside: trail.tabID, after: true)
      moveRow(copies[1], beside: copies[0], after: true)
      host.setSplit(copies[0], copies[1], ratio: lead.splitRatio)
      if let name = lead.splitName { host.setSplitName(name, forTab: copies[0]) }
      setActive(copies[focused])
    }
  }

  func duplicatePinnedSplit(_ splitID: PinnedSplitID) {
    host.operation {
      record("duplicatePinnedSplit \(splitID)")
      duplicatePinnedSplitHere(splitID)
    }
  }

  /// Copies of a pinned or favorited split's pages, or its pinned URLs, as
  /// the first Today row, shown.
  private func duplicatePinnedSplitHere(_ splitID: PinnedSplitID) {
    guard showsSpaces, let split = host.splitRecord(splitID) else { return }
    let pins = host.pinRecords(ofSplit: splitID)
    guard pins.count == 2 else { return }
    let copies = pins.map { pin in
      let bound = host.boundTab(of: pin.id)
      return addCopy(
        title: bound?.title ?? pin.title, url: bound?.urlText ?? pin.url, name: pin.name, customIcon: pin.customIcon)
    }
    moveRow(copies[0], beside: copies[1], after: false)
    host.setSplit(copies[0], copies[1], ratio: split.ratio)
    if let name = split.name { host.setSplitName(name, forTab: copies[0]) }
    setActive(copies[0])
  }

  func splitWithNewTab(_ tabID: TabID) {
    host.operation {
      record("splitWithNewTab \(tabID)")
      guard let pane = rowTab(tabID), pane.peekParentID == ClairTabIDNone, pane.splitPartnerID == ClairTabIDNone
      else {
        return
      }
      // A pinned tab's or favorite's copy.
      let tabID = copyOfPinned(pane)
      guard let tab = rowTab(tabID) else { return }
      if tab.browserID != browserID {
        moveFamilyHere(tabID)
      }
      // A new tab page right after the tab's row in Today, or at the top.
      let page = FakeTab(id: host.newTabID(), url: "chrome://newtab/", spaceID: shownSpaceID, browserID: browserID)
      host.pageViews[page.tabID] = NSView()
      mutate(shownSpaceID) { list in
        let family = TabListLogic.rowFamily(tabID, in: list)
        let at = list.lastIndex { family.contains($0.tabID) }.map { $0 + 1 } ?? 0
        list.insert(page, at: at)
      }
      makeSplit(tabID, with: page.tabID)
    }
  }

  func showSplit(of tabID: TabID) {
    host.operation {
      record("showSplit \(tabID)")
      guard let tab = rowTab(tabID) else { return }
      guard let partner = host.tab(tab.splitPartnerID) else {
        activate(tab: tabID)
        return
      }
      // The pane focused last.
      let last = host.lastActive(row: partner.tabID) > host.lastActive(row: tabID) ? partner.tabID : tabID
      if self.tab(last) != nil { setActive(last) } else { take(last) }
    }
  }

  func replacePane(of tabID: TabID, with newTabID: TabID) {
    host.operation {
      record("replacePane \(tabID) \(newTabID)")
      guard let pane = tab(tabID), let partner = host.tab(pane.splitPartnerID), let dropped = rowTab(newTabID),
        dropped.splitPartnerID == ClairTabIDNone, dropped.peekParentID == ClairTabIDNone,
        newTabID != pane.splitPartnerID
      else { return }
      // A pinned tab's or favorite's copy, beside the other pane.
      let newTabID = copyOfPinned(dropped)
      if newTabID != dropped.tabID {
        moveRow(newTabID, beside: partner.tabID, after: !pane.isLeadingPane)
      }
      guard let replacement = rowTab(newTabID) else { return }
      if replacement.browserID != browserID {
        moveFamilyHere(newTabID)
      }
      let leading = pane.isLeadingPane
      let ratio = pane.splitRatio
      host.clearSplit(tabID)
      if leading {
        host.setSplit(newTabID, partner.tabID, ratio: ratio)
      } else {
        host.setSplit(partner.tabID, newTabID, ratio: ratio)
      }
      // The replaced tab is the row right below the split's.
      if let moved = host.tab(tabID), host.list(moved.spaceID).contains(where: { $0.tabID == tabID }) {
        mutate(moved.spaceID) { list in
          list.removeAll { $0.tabID == tabID }
          let family = TabListLogic.rowFamily(partner.tabID, in: list)
          let at = list.lastIndex { family.contains($0.tabID) }.map { $0 + 1 } ?? list.count
          list.insert(moved, at: at)
        }
      }
      setActive(newTabID)
    }
  }

  func swapSplit(of tabID: TabID) {
    host.operation {
      record("swapSplit \(tabID)")
      guard rowTab(tabID) != nil else { return }
      host.swapSplit(of: tabID)
    }
  }

  func separateSplit(of tabID: TabID) {
    host.operation {
      record("separateSplit \(tabID)")
      guard let tab = rowTab(tabID), let partner = host.tab(tab.splitPartnerID) else { return }
      if let pinID = tab.pinID, let split = host.pinRecord(pinID)?.splitID,
        partner.pinID.flatMap({ host.pinRecord($0)?.splitID }) == split
      {
        host.separatePinnedSplit(split)
        return
      }
      host.clearSplit(tabID)
    }
  }

  func closeSplit(of tabID: TabID) {
    host.operation {
      record("closeSplit \(tabID)")
      guard let tab = rowTab(tabID), let partner = host.tab(tab.splitPartnerID), let holder = holder(of: tab) else {
        return
      }
      holder.closeBothPanes(tab.isLeadingPane ? tab.tabID : partner.tabID, tab.isLeadingPane ? partner.tabID : tab.tabID)
    }
  }

  /// Closes a split's panes as Clair does: the next row first while it
  /// shows, and the pins of a pinned split stay.
  fileprivate func closeBothPanes(_ leadID: TabID, _ trailID: TabID) {
    if isShowingSplit(of: leadID) {
      let rowID = TabListLogic.highlightedRow(activeTabID: leadID, in: tabs + pinnedTabs)
      if let next = nextRow(leaving: rowID), next != leadID, next != trailID {
        choose(next)
      }
    }
    host.clearSplit(leadID)
    closeTabNow(trailID)
    closeTabNow(leadID)
  }

  func setSplitRatio(_ ratio: Double, of tabID: TabID) {
    record("setSplitRatio \(ratio) \(tabID)")
    guard rowTab(tabID) != nil else { return }
    host.setSplitRatio(min(max(ratio, 0.05), 0.95), of: tabID)
  }

  func openPeekInSplit(of tabID: TabID) {
    host.operation {
      record("openPeekInSplit \(tabID)")
      guard let peek = peek(of: tabID), let parent = self.tab(peek.peekParentID),
        parent.splitPartnerID == ClairTabIDNone
      else { return }
      unlinkPeek(peek.tabID)
      // A pinned tab's or favorite's page stays with its pin, and its copy
      // leads, the first Today row.
      let lead = copyOfPinned(parent)
      if lead != parent.tabID {
        moveRow(peek.tabID, beside: lead, after: true)
      }
      host.setSplit(lead, peek.tabID)
      setActive(peek.tabID)
    }
  }

  // MARK: Pins

  func openPin(_ pinID: PinID) {
    host.operation {
      record("openPin \(pinID)")
      guard showsSpaces, let record = host.pinRecord(pinID) else { return }
      // A pinned split opens each page that isn't open, as a split with its
      // ratio.
      if let splitID = record.splitID, let split = host.splitRecord(splitID) {
        var panes: [TabID] = []
        // The pane whose page is open has the focus, or the leading one.
        let open = host.pinRecords(ofSplit: splitID).compactMap { host.boundTab(of: $0.id)?.tabID }
        for pin in host.pinRecords(ofSplit: splitID) {
          if let bound = host.boundTab(of: pin.id) {
            if bound.browserID != browserID { moveFamilyHere(bound.tabID) }
            panes.append(bound.tabID)
          } else {
            let tab = FakeTab(
              id: host.newTabID(), title: pin.title, url: pin.url, spaceID: pin.spaceID ?? "", browserID: browserID,
              pinID: pin.id)
            host.pageViews[tab.tabID] = NSView()
            host.bind(pin.id, to: tab)
            panes.append(tab.tabID)
          }
        }
        if panes.count == 2, host.tab(panes[0])?.splitPartnerID != panes[1] {
          host.setSplit(panes[0], panes[1], ratio: split.ratio)
          setActive(open.first ?? panes[0])
          return
        }
        showSplit(of: panes[0])
        return
      }
      if let bound = host.boundTab(of: pinID) {
        if bound.browserID == browserID { setActive(bound.tabID) } else { take(bound.tabID) }
        return
      }
      let tab = FakeTab(
        id: host.newTabID(), title: record.title, url: record.url, spaceID: record.spaceID ?? "",
        browserID: browserID, pinID: pinID)
      host.pageViews[tab.tabID] = NSView()
      host.bind(pinID, to: tab)
      setActive(tab.tabID)
    }
  }

  func unpin(_ pinID: PinID, to index: Int) {
    host.operation {
      record("unpin \(pinID) \(index)")
      guard showsSpaces else { return }
      host.unpin(pinID, toIndex: index, in: self)
    }
  }

  func duplicate(tab tabID: TabID) { record("duplicate \(tabID)") }
  func setMuted(_ muted: Bool, tab tabID: TabID) { record("\(muted ? "mute" : "unmute") \(tabID)") }

  // MARK: The tab switcher

  func show(tab tabID: TabID) {
    host.operation {
      record("show \(tabID)")
      guard let tab = rowTab(tabID) else { return }
      // A split shows as its row does; a tab with a Peek shows its Peek.
      // Activating a tab of another Space shows that Space first (setActive).
      if tab.splitPartnerID != ClairTabIDNone {
        showSplit(of: tabID)
      } else {
        activateRow(tab.peekParentID != ClairTabIDNone ? tab.peekParentID : tabID)
      }
    }
  }

  func requestPreview(of tabID: TabID, size: NSSize, completion: @escaping (NSImage?) -> Void) {
    record("preview \(tabID)")
    completion(rowTab(tabID) != nil ? host.previews[tabID] : nil)
  }
  /// The capture that's running: the test covers the page and ends it.
  private(set) var capture: (tabID: TabID, file: URL, cover: (NSImage?) -> Void, completion: (PageCaptureResult) -> Void)?

  func captureFullPage(
    of tabID: TabID, to file: URL, cover: @escaping (NSImage?) -> Void,
    completion: @escaping (PageCaptureResult) -> Void
  ) {
    record("capture \(tabID)")
    capture = (tabID, file, cover, completion)
  }

  func goBack() { record("back") }
  func goForward() { record("forward") }
  func reload() { record("reload") }
  func stop() { record("stop") }

  func open(_ url: URL, disposition: OpenDisposition) {
    record("open \(url.absoluteString) \(disposition.rawValue)")
  }

  func startAutocomplete(mode: CommandBarMode, delegate: any ClairAutocompleteDelegate) -> any ClairAutocomplete {
    record("autocomplete \(mode.rawValue)")
    let session = FakeAutocomplete(mode: mode, delegate: delegate)
    autocompleteSessions.append(session)
    return session
  }

  func startHistoryMenu(direction: HistoryDirection, delegate: any ClairHistoryMenuDelegate)
    -> (any ClairHistoryMenu)?
  {
    record("historyMenu \(direction.rawValue)")
    guard let items = historyItems[direction], !items.isEmpty else { return nil }
    let menu = FakeHistoryMenu(direction: direction, items: items, delegate: delegate)
    historyMenus.append(menu)
    return menu
  }

  /// The latest history menu session.
  var historyMenu: FakeHistoryMenu? { historyMenus.last }

  func focusPage() { record("focusPage") }
  func find(_ text: String, forward: Bool) { record("find \(text) \(forward ? "forward" : "backward")") }
  func stopFinding() { record("stopFinding") }

  func showPageInfo(at kind: AnchorKind, indicator: TabIndicators) {
    record("pageInfo \(kind.rawValue) \(indicator.rawValue)")
  }

  func toggleDevTools(_ panel: DevToolsPanel) { record("devTools \(panel.rawValue)") }

  func runExtensionAction(_ extensionID: String, anchor: AnchorKind) {
    record("runExtension \(extensionID) \(anchor.rawValue)")
  }

  func setExtensionAction(_ extensionID: String, pinned: Bool) {
    record("\(pinned ? "pin" : "unpin") \(extensionID)")
  }

  func extensionPopupDidClose() { record("popupClosed") }

  func contextMenu(forExtension extensionID: String) -> NSMenu? {
    record("extensionMenu \(extensionID)")
    return nil
  }

  func answerExtensionPrompt(_ promptID: Int, accepted: Bool) {
    record("answerPrompt \(promptID) \(accepted)")
  }
  /// Where the finished downloads' files are; one that isn't here is gone.
  var downloadedFiles: [String: URL] = [:]
  var latestDownload: String?
  func file(ofDownload downloadID: String) -> URL? { downloadedFiles[downloadID] }
  func latestDownloadedFile() -> URL? { latestDownload.flatMap { downloadedFiles[$0] } }
  func openDownload(_ downloadID: String) { record("openDownload \(downloadID)") }
  func showDownloadInFinder(_ downloadID: String) { record("showDownload \(downloadID)") }
  func cancelDownload(_ downloadID: String) { record("cancelDownload \(downloadID)") }
  func resumeDownload(_ downloadID: String) { record("resumeDownload \(downloadID)") }
  func discardDownload(_ downloadID: String) { record("discardDownload \(downloadID)") }
  func markDownloadsSeen() { record("downloadsSeen") }

  func infobar(_ infobarID: Int, tab tabID: TabID, didChoose action: InfobarAction) {
    record("infobar \(infobarID) \(tabID) \(action.rawValue)")
  }

  // MARK: Bookmarks

  var bookmarkFolders: [any ClairBookmarkFolder] { host.bookmarks.folders }

  func updateBookmark(_ bookmarkID: BookmarkID, title: String, folder folderID: BookmarkFolderID) {
    // An empty title becomes the active tab's when it shows the bookmark's
    // URL, or else the URL.
    let url = host.bookmarks.nodes[bookmarkID]?.url ?? ""
    let active = allTabs.first { $0.tabID == activeTabID && $0.url?.absoluteString == url }
    host.bookmarks.update(bookmarkID, title: title, folder: folderID, pageTitle: active?.title ?? url)
  }

  func removeBookmark(_ bookmarkID: BookmarkID) {
    host.bookmarks.remove(bookmarkID)
  }

  func addBookmarkFolder(_ title: String) -> BookmarkFolderID {
    host.bookmarks.addFolderAsClair(title)
  }

  func requestClose() {
    host.operation {
      record("requestClose")
      // Another regular window keeps the tabs, and this one closes.
      if handTabsToAnotherWindow() {
        closeWindow()
      }
    }
  }
}

/// A `ClairWindow` test double that records what Chromium tells it.
final class RecordingWindow: NSObject, ClairWindow {
  let pageContainerView = NSView()
  var opensPeekOnShiftClick = true
  var opensPeekForOtherSites = true
  private(set) var calls: [String] = []

  func shownSpaceDidChange(_ spaceID: SpaceID, from previousSpaceID: SpaceID?, swappedInFor outgoingBrowserID: BrowserID) {
    calls.append("space \(spaceID) from \(previousSpaceID ?? "-")")
  }

  func tabDidOpen(_ tabID: TabID) { calls.append("open \(tabID)") }
  func activeTabDidChange(_ tabID: TabID) { calls.append("active \(tabID)") }
  func stillDidChange() { calls.append("still") }
  func devToolsDidChange() { calls.append("devtools") }
  func showQuitConfirmation() { calls.append("quit?") }
  func showCommandBar(mode: CommandBarMode) { calls.append("commandBar \(mode.rawValue)") }
  var commandBarIsTouched = false
  var commandBarIsOpen = false
  func showFind(text: String, focus: Bool) { calls.append("find \(text)\(focus ? "" : " unfocused")") }
  var findHasKeyboard = false
  func hideFind() { calls.append("hideFind") }
  func findResultDidChange(_ result: FindResult) { calls.append("findResult \(result.activeMatch)/\(result.matchCount)") }
  func statusTextDidChange(_ text: String?, isLink: Bool, tab tabID: TabID) {
    calls.append("status \(text ?? "-")")
  }
  func showToast(_ message: String) { calls.append("toast \(message)") }
  func pageFullscreenDidChange(_ fullscreen: Bool) { calls.append("pageFullscreen \(fullscreen)") }
  func showExclusiveAccessNotice(_ text: String?) { calls.append("notice \(text ?? "-")") }
  let showsExclusiveAccessNotice = false
  func showZoomLevel(_ percent: Int) { calls.append("zoom \(percent)") }

  func anchor(for kind: AnchorKind, indicator: TabIndicators, extensionID: String?) -> BubbleAnchor {
    BubbleAnchor(rect: .zero, edge: .bottom)
  }

  func extensionActionsDidChange(_ actions: [any ClairExtensionAction]) {
    calls.append("extensions \(actions.count)")
  }

  func showExtensionPopup(_ view: NSView, size: NSSize, extension extensionID: String, anchor: AnchorKind) {
    calls.append("popup \(extensionID)")
  }

  func extensionPopupDidResize(_ size: NSSize) { calls.append("popupResize") }
  func closeExtensionPopup() { calls.append("closePopup") }
  func showExtensionPrompt(_ prompt: any ClairExtensionPrompt) { calls.append("prompt \(prompt.promptID)") }
  func dismissExtensionPrompt(_ promptID: Int) { calls.append("dismissPrompt \(promptID)") }
  func downloadsDidChange(_ downloads: [any ClairDownload], progress: DownloadProgress) {
    calls.append("downloads \(downloads.count)")
  }
  func downloadDidStart(_ downloadID: String, fromPage: Bool) { calls.append("downloadStarted \(downloadID)") }
  func browserDidClose() { calls.append("closed") }
  func closeSelection() -> Bool { false }
  func peekDidKeepEscape(for duration: TimeInterval) { calls.append("keptEscape \(duration)") }
  func peekWillClose(_ peekID: TabID, picture: NSImage?) { calls.append("peekWillClose \(peekID)") }
  func showBookmarkDialog(_ bookmark: any ClairBookmark) { calls.append("bookmarkDialog \(bookmark.bookmarkID)") }
  func showBookmarksBarNotice() { calls.append("bookmarksBarNotice") }
}

/// A `ClairSpacesObserver` test double that records what the host tells it.
final class RecordingSpacesObserver: NSObject, ClairSpacesObserver {
  private(set) var calls: [String] = []
  private(set) var lastTab: (any ClairTab)?
  private(set) var lists: [SpaceID: [any ClairTab]] = [:]

  func spacesDidChange(_ spaces: [any ClairSpace]) {
    calls.append("spaces \(spaces.map(\.name).joined(separator: ","))")
  }

  func tabsDidChange(_ tabs: [any ClairTab], inSpace spaceID: SpaceID) {
    lists[spaceID] = tabs
    calls.append("tabs \(spaceID) \(tabs.map { String($0.tabID) }.joined(separator: ","))")
  }

  func tabDidChange(_ tab: any ClairTab) {
    lastTab = tab
    calls.append("tab \(tab.tabID)")
  }

  func tabDidRequestProtectedMedia(_ tab: any ClairTab) {
    calls.append("protectedMedia \(tab.tabID)")
  }

  func profilesDidChange(_ profiles: [any ClairProfile]) {
    calls.append("profiles \(profiles.map(\.name).joined(separator: ","))")
  }

  func contentBlockingDidChange() {
    calls.append("contentBlocking")
  }

  func pinnedItemsDidChange(_ items: [any ClairPinnedItem], inSpace spaceID: SpaceID) {
    calls.append("pins \(spaceID) \(Self.titles(items))")
  }

  func favoritesDidChange(_ favorites: [any ClairPinnedItem], ofProfile profileID: ProfileID) {
    calls.append("favorites \(profileID) \(Self.titles(favorites))")
  }

  /// Items as a test reads them: a pin's title, "News|Docs" for a split, and
  /// "[Folder: …]" for a folder.
  static func titles(_ items: [any ClairPinnedItem]) -> String {
    items.map { item in
      if let pin = item.pin { return pin.title }
      if let split = item.split { return split.pins.map(\.title).joined(separator: "|") }
      return item.folder.map { "[\($0.name): \(titles($0.items))]" } ?? ""
    }.joined(separator: ",")
  }
}
