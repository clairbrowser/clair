// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import ClairHost
import Foundation
import Observation

/// What a window hears from `SpacesModel`.
@MainActor
protocol SpacesModelListener: AnyObject {
  /// A Space's tab list changed.
  func spaceTabsDidChange(_ spaceID: SpaceID)
  /// One tab's state changed.
  func spaceTabDidChange(_ tab: any ClairTab)
  /// A tab's page asked for protected media just after a click or a key in it.
  func spaceTabDidRequestProtectedMedia(_ tab: any ClairTab)
  /// Spaces were added, removed, renamed, given an icon, reordered or given
  /// another profile.
  func spacesDidChange()
  /// Profiles were created, renamed or deleted.
  func profilesDidChange()
  /// The filter lists that are on, or the sites excluded from blocking,
  /// changed.
  func contentBlockingDidChange()
  /// A Space's pinned tabs or folders changed.
  func spacePinsDidChange(_ spaceID: SpaceID)
  /// A profile's favorites changed.
  func favoritesDidChange(_ profileID: ProfileID)
}

extension SpacesModelListener {
  func spaceTabDidRequestProtectedMedia(_ tab: any ClairTab) {}
  func profilesDidChange() {}
  func contentBlockingDidChange() {}
  func spacePinsDidChange(_ spaceID: SpaceID) {}
  func favoritesDidChange(_ profileID: ProfileID) {}
}

/// Every Space and each Space's tabs, as the host's `ClairSpacesObserver`
/// reports them. One per host, app-wide. Views observe `spaces`; windows hear
/// about tab lists as listeners and copy their own rows into their
/// `BrowserWindowModel`, so a tab loading in one window doesn't redraw every
/// sidebar.
@Observable
final class SpacesModel: NSObject, ClairSpacesObserver {
  /// The host it reports and changes, or nil for a model that never changes.
  @ObservationIgnored private let host: (any ClairHost)?

  /// Every Space, in the user's order.
  private(set) var spaces: [any ClairSpace] = []

  /// Every profile, in Chromium's order.
  private(set) var profiles: [any ClairProfile] = []

  /// Each Space's tabs, in its order, as last reported.
  @ObservationIgnored private var tabsBySpace: [SpaceID: [any ClairTab]] = [:]
  /// Each Space's pinned items and each profile's favorites, in order, as
  /// last reported.
  @ObservationIgnored private var itemsBySpace: [SpaceID: [any ClairPinnedItem]] = [:]
  @ObservationIgnored private var favoritesByProfile: [ProfileID: [any ClairPinnedItem]] = [:]
  @ObservationIgnored private let listeners = NSHashTable<AnyObject>.weakObjects()
  /// The tabs the regular windows have media player cards for.
  @ObservationIgnored let mediaTabs = MediaTabs()

  init(host: (any ClairHost)?) {
    self.host = host
    super.init()
    guard let host else { return }
    spaces = host.spaces
    profiles = host.profiles
    host.addObserver(self)
  }

  /// A model with no host and no Spaces, for a window opened before the
  /// native layer started.
  static let detached = SpacesModel(host: nil)

  func addListener(_ listener: any SpacesModelListener) {
    listeners.add(listener)
  }

  func removeListener(_ listener: any SpacesModelListener) {
    listeners.remove(listener)
  }

  private var allListeners: [any SpacesModelListener] {
    listeners.allObjects.compactMap { $0 as? any SpacesModelListener }
  }

  // MARK: Reading

  /// The tabs of a Space, in its order, across every window.
  func tabs(inSpace spaceID: SpaceID) -> [any ClairTab] {
    if let tabs = tabsBySpace[spaceID] {
      return tabs
    }
    let tabs = host?.tabs(inSpace: spaceID) ?? []
    tabsBySpace[spaceID] = tabs
    return tabs
  }

  /// The tabs of a Space that a window holds, in the Space's order.
  func tabs(inSpace spaceID: SpaceID, browser browserID: BrowserID) -> [any ClairTab] {
    tabs(inSpace: spaceID).filter { $0.browserID == browserID }
  }

  /// A Space's pinned items, pinned tabs and folders, in its order.
  func pinnedItems(inSpace spaceID: SpaceID) -> [any ClairPinnedItem] {
    if let items = itemsBySpace[spaceID] {
      return items
    }
    let items = host?.pinnedItems(inSpace: spaceID) ?? []
    itemsBySpace[spaceID] = items
    return items
  }

  // The media of a tab in any window.
  func playMedia(tab tabID: TabID) { host?.playMedia(tab: tabID) }
  func pauseMedia(tab tabID: TabID) { host?.pauseMedia(tab: tabID) }
  func previousMediaTrack(tab tabID: TabID) { host?.previousMediaTrack(tab: tabID) }
  func nextMediaTrack(tab tabID: TabID) { host?.nextMediaTrack(tab: tabID) }

  /// Separate Tabs on a pinned or favorited split whose pages are closed.
  func separatePinnedSplit(_ splitID: PinnedSplitID) {
    host?.separatePinnedSplit(splitID)
  }

  /// Every pinned tab of a Space, its folders' included, in the sidebar's
  /// order.
  func pins(inSpace spaceID: SpaceID) -> [any ClairPin] {
    PinsLogic.allPins(pinnedItems(inSpace: spaceID))
  }

  /// A Space's folders, at every depth, each before those in it.
  func folders(inSpace spaceID: SpaceID) -> [any ClairFolder] {
    PinsLogic.allFolders(pinnedItems(inSpace: spaceID))
  }

  /// A folder of any Space, at any depth, by its ID.
  func folder(_ folderID: FolderID) -> (any ClairFolder)? {
    for items in itemsBySpace.values {
      if let folder = PinsLogic.path(toFolder: folderID, in: items)?.last { return folder }
    }
    return nil
  }

  /// A profile's favorites and favorited splits, in its order.
  func favoriteItems(ofProfile profileID: ProfileID) -> [any ClairPinnedItem] {
    if let favorites = favoritesByProfile[profileID] {
      return favorites
    }
    let favorites = host?.favorites(ofProfile: profileID) ?? []
    favoritesByProfile[profileID] = favorites
    return favorites
  }

  /// A profile's favorites, a favorited split's two included, in its order.
  func favorites(ofProfile profileID: ProfileID) -> [any ClairPin] {
    PinsLogic.allPins(favoriteItems(ofProfile: profileID))
  }

  /// The number of a Space's pinned tabs whose page is open.
  func openPinCount(inSpace spaceID: SpaceID) -> Int {
    pins(inSpace: spaceID).count { $0.tabID != ClairTabIDNone }
  }

  func space(_ spaceID: SpaceID) -> (any ClairSpace)? {
    spaces.first { $0.spaceID == spaceID }
  }

  func index(of spaceID: SpaceID) -> Int? {
    spaces.firstIndex { $0.spaceID == spaceID }
  }

  /// The number of rows a Space has, Peeks left out, in every window.
  func rowCount(inSpace spaceID: SpaceID) -> Int {
    TabListLogic.rowCount(tabs(inSpace: spaceID))
  }

  func profile(_ profileID: ProfileID) -> (any ClairProfile)? {
    profiles.first { $0.profileID == profileID }
  }

  /// The profile a Space uses, or nil for an unknown Space.
  func profileID(ofSpace spaceID: SpaceID) -> ProfileID? {
    space(spaceID)?.profileID
  }

  /// How many Spaces use a profile.
  func spaceCount(ofProfile profileID: ProfileID) -> Int {
    spaces.count { $0.profileID == profileID }
  }

  /// The profile a new Space uses unless the user chooses one: that of the
  /// Space shown before, or else the first profile (profiles spec, "Each
  /// Space uses one profile").
  func defaultProfile(after spaceID: SpaceID?) -> ProfileID? {
    if let spaceID, let profileID = profileID(ofSpace: spaceID), profile(profileID) != nil {
      return profileID
    }
    return profiles.first?.profileID
  }

  // MARK: Changing

  // Every change to the Spaces goes through here, so the sidebar, the menu
  // bar and Manage Spaces follow the same rules.

  /// Creates a Space after the last, named `name` without the spaces around
  /// it, using `profileID`. Nil when the name is empty.
  @discardableResult
  func createSpace(named name: String, icon: String?, profile profileID: ProfileID) -> SpaceID? {
    host?.createSpace(named: SpacesLogic.cleanName(name), icon: icon, profile: profileID)
  }

  /// Renames a Space to `name` without the spaces around it. An empty name,
  /// or the one it has, changes nothing.
  func renameSpace(_ spaceID: SpaceID, to name: String) {
    let name = SpacesLogic.cleanName(name)
    guard !name.isEmpty, let space = space(spaceID), space.name != name else { return }
    host?.renameSpace(spaceID, to: name)
  }

  func setIcon(_ icon: String?, forSpace spaceID: SpaceID) {
    host?.setIcon(icon, forSpace: spaceID)
  }

  func moveSpace(_ spaceID: SpaceID, to index: Int) {
    host?.moveSpace(spaceID, to: index)
  }

  func moveTab(_ tab: TabID, toSpace spaceID: SpaceID) {
    host?.move(tab: tab, toSpace: spaceID)
  }

  // MARK: Pins

  /// Pins a Today tab at `index` in its Space's pinned section, or in
  /// `folderID`.
  func pin(tab: TabID, inFolder folderID: FolderID? = nil, at index: Int) {
    host?.pin(tab: tab, inFolder: folderID, at: index)
  }

  func favorite(tab: TabID, at index: Int) {
    host?.favorite(tab: tab, at: index)
  }

  func movePin(_ pinID: PinID, toSpace spaceID: SpaceID, folder folderID: FolderID? = nil, at index: Int) {
    host?.movePin(pinID, toSpace: spaceID, folder: folderID, at: index)
  }

  func movePin(_ pinID: PinID, toFavoritesAt index: Int) {
    host?.movePin(pinID, toFavoritesAt: index)
  }

  func removePin(_ pinID: PinID) {
    host?.removePin(pinID)
  }

  func returnToPinnedURL(_ pinID: PinID) {
    host?.returnToPinnedURL(pinID)
  }

  func replacePinnedURLWithCurrent(_ pinID: PinID) {
    host?.replacePinnedURLWithCurrent(pinID)
  }

  func setPinnedURL(_ url: URL, forPin pinID: PinID) {
    host?.setPinnedURL(url, forPin: pinID)
  }

  func setName(_ name: String?, forTab tabID: TabID) {
    host?.setName(name, forTab: tabID)
  }

  func setName(_ name: String?, forPin pinID: PinID) {
    host?.setName(name, forPin: pinID)
  }

  func setIcon(_ icon: String?, for target: TabIconTarget) {
    switch target {
    case .tab(let tabID): host?.setIcon(icon, forTab: tabID)
    case .pin(let pinID): host?.setIcon(icon, forPin: pinID)
    }
  }

  /// Names a Today split by one of its tabs (split-view spec, "Naming a
  /// split"); nil clears the name.
  func setSplitName(_ name: String?, forTab tabID: TabID) {
    host?.setSplitName(name, forTab: tabID)
  }

  func setName(_ name: String?, forPinnedSplit splitID: PinnedSplitID) {
    host?.setName(name, forPinnedSplit: splitID)
  }

  // MARK: Folders

  /// Adds a folder named `name` at `index` among a Space's pinned items, or
  /// in `folderID`, and returns its ID.
  @discardableResult
  func createFolder(
    named name: String, inSpace spaceID: SpaceID, folder folderID: FolderID? = nil, at index: Int
  ) -> FolderID? {
    let name = SpacesLogic.cleanName(name)
    guard !name.isEmpty else { return nil }
    return host?.createFolder(named: name, inSpace: spaceID, folder: folderID, at: index)
  }

  /// Renames a folder; an empty name, or the one it has, changes nothing.
  func renameFolder(_ folderID: FolderID, to name: String) {
    let name = SpacesLogic.cleanName(name)
    guard !name.isEmpty, let folder = folder(folderID), folder.name != name else { return }
    host?.renameFolder(folderID, to: name)
  }

  func setFolder(_ folderID: FolderID, open: Bool) {
    host?.setFolder(folderID, open: open)
  }

  func moveFolder(_ folderID: FolderID, toSpace spaceID: SpaceID, folder outerID: FolderID? = nil, at index: Int) {
    host?.moveFolder(folderID, toSpace: spaceID, folder: outerID, at: index)
  }

  func duplicateFolder(_ folderID: FolderID) {
    host?.duplicateFolder(folderID)
  }

  /// Deletes a folder and its pinned tabs, without asking; the caller asks.
  func deleteFolder(_ folderID: FolderID) {
    host?.deleteFolder(folderID)
  }

  func closeTabs(inFolder folderID: FolderID) {
    host?.closeTabs(inFolder: folderID)
  }

  /// Makes a Space of the folder and returns its ID.
  @discardableResult
  func turnFolderIntoSpace(_ folderID: FolderID) -> SpaceID? {
    host?.turnFolderIntoSpace(folderID)
  }

  /// A pin of any Space or profile, by its ID.
  func pin(_ pinID: PinID) -> (any ClairPin)? {
    for items in itemsBySpace.values {
      if let pin = PinsLogic.allPins(items).first(where: { $0.pinID == pinID }) { return pin }
    }
    for items in favoritesByProfile.values {
      if let pin = PinsLogic.allPins(items).first(where: { $0.pinID == pinID }) { return pin }
    }
    return nil
  }

  // MARK: Profiles

  /// Creates a profile named `name` without the spaces around it, and calls
  /// `completion` with its ID once it exists, or with nil.
  func createProfile(named name: String, completion: @escaping (ProfileID?) -> Void) {
    let name = SpacesLogic.cleanName(name)
    guard !name.isEmpty, let host else {
      completion(nil)
      return
    }
    host.createProfile(named: name, completion: completion)
  }

  /// Renames a profile; an empty name, or the one it has, changes nothing.
  /// Where a profile's downloads are saved, and whether each asks instead.
  func downloadSettings(ofProfile profileID: ProfileID, _ completion: @escaping (URL?, Bool) -> Void) {
    guard let host else { return completion(nil, false) }
    host.downloadSettings(forProfile: profileID) { directory, asks in
      MainActor.assumeIsolated { completion(directory, asks) }
    }
  }

  func renameProfile(_ profileID: ProfileID, to name: String) {
    let name = SpacesLogic.cleanName(name)
    guard !name.isEmpty, let profile = profile(profileID), profile.name != name else { return }
    host?.renameProfile(profileID, to: name)
  }

  /// Whether a profile can be removed: only one no Space uses, which is never
  /// the last.
  func canDeleteProfile(_ profileID: ProfileID) -> Bool {
    profile(profileID) != nil && spaceCount(ofProfile: profileID) == 0
  }

  /// Deletes a profile and its data, without asking; the caller asks.
  func deleteProfile(_ profileID: ProfileID) {
    guard canDeleteProfile(profileID) else { return }
    host?.deleteProfile(profileID)
  }

  /// What changing a Space's profile takes, or nil when there's nothing to
  /// change: an unknown Space or profile, or the one it uses.
  struct ProfileChange {
    let space: any ClairSpace
    let profile: any ClairProfile
    /// Its open rows, in every window: the Today rows and the pinned tabs
    /// whose page is open.
    let tabCount: Int
    /// Whether to ask first: only when it has tabs (profiles spec, "Changing
    /// a Space's profile").
    var needsConfirmation: Bool { tabCount > 0 }
  }

  func profileChange(of spaceID: SpaceID, to profileID: ProfileID) -> ProfileChange? {
    guard let space = space(spaceID), space.profileID != profileID, let profile = profile(profileID) else {
      return nil
    }
    return ProfileChange(
      space: space, profile: profile, tabCount: rowCount(inSpace: spaceID) + openPinCount(inSpace: spaceID))
  }

  /// Makes a Space use another profile, reopening its tabs there, without
  /// asking; the caller asks where `profileChange(of:to:)` says to.
  func setProfile(_ profileID: ProfileID, forSpace spaceID: SpaceID) {
    guard profileChange(of: spaceID, to: profileID) != nil else { return }
    host?.setProfile(profileID, forSpace: spaceID)
  }

  /// What deleting a Space takes.
  struct Deletion {
    let space: any ClairSpace
    /// Its rows, in every window, and its pinned tabs, which go with it.
    let tabCount: Int
    /// Its folders, which go with it too.
    var folderCount = 0
    /// Whether to ask first (spaces spec, "Deleting a Space").
    var needsConfirmation: Bool {
      SpacesLogic.deletionNeedsConfirmation(tabCount: tabCount, folderCount: folderCount)
    }
  }

  /// What deleting `spaceID` takes, or nil when it can't be deleted: the only
  /// Space, or one that's gone.
  func deletion(of spaceID: SpaceID) -> Deletion? {
    guard spaces.count > 1, let space = space(spaceID) else { return nil }
    return Deletion(
      space: space, tabCount: rowCount(inSpace: spaceID) + pins(inSpace: spaceID).count,
      folderCount: folders(inSpace: spaceID).count)
  }

  /// Deletes a Space and closes its tabs, without asking; the caller asks
  /// where `deletion(of:)` says to.
  func deleteSpace(_ spaceID: SpaceID) {
    guard deletion(of: spaceID) != nil else { return }
    host?.deleteSpace(spaceID)
  }

  // MARK: ClairSpacesObserver

  func spacesDidChange(_ spaces: [any ClairSpace]) {
    let known = Set(spaces.map(\.spaceID))
    // A deleted Space's list goes, whatever it still holds: the engine tells
    // of the Space before its tabs' closing, and pushes no list for a Space
    // that's gone. Private Spaces of incognito windows were never in `spaces`
    // and stay.
    for space in self.spaces where !known.contains(space.spaceID) {
      tabsBySpace[space.spaceID] = nil
      itemsBySpace[space.spaceID] = nil
    }
    self.spaces = spaces
    for listener in allListeners {
      listener.spacesDidChange()
    }
  }

  func tabsDidChange(_ tabs: [any ClairTab], inSpace spaceID: SpaceID) {
    tabsBySpace[spaceID] = tabs
    for listener in allListeners {
      listener.spaceTabsDidChange(spaceID)
    }
  }

  func profilesDidChange(_ profiles: [any ClairProfile]) {
    self.profiles = profiles
    for listener in allListeners {
      listener.profilesDidChange()
    }
  }

  func contentBlockingDidChange() {
    for listener in allListeners {
      listener.contentBlockingDidChange()
    }
  }

  func tabDidChange(_ tab: any ClairTab) {
    // A tab that no list has yet arrives with the list that adds it.
    if var tabs = tabsBySpace[tab.spaceID], let index = tabs.firstIndex(where: { $0.tabID == tab.tabID }) {
      tabs[index] = tab
      tabsBySpace[tab.spaceID] = tabs
    }
    for listener in allListeners {
      listener.spaceTabDidChange(tab)
    }
  }

  func tabDidRequestProtectedMedia(_ tab: any ClairTab) {
    for listener in allListeners {
      listener.spaceTabDidRequestProtectedMedia(tab)
    }
  }

  func pinnedItemsDidChange(_ items: [any ClairPinnedItem], inSpace spaceID: SpaceID) {
    itemsBySpace[spaceID] = items
    for listener in allListeners {
      listener.spacePinsDidChange(spaceID)
    }
  }

  func favoritesDidChange(_ favorites: [any ClairPinnedItem], ofProfile profileID: ProfileID) {
    favoritesByProfile[profileID] = favorites
    for listener in allListeners {
      listener.favoritesDidChange(profileID)
    }
  }
}
