// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import SwiftUI
import Testing

@testable import ClairUI

/// A window on a fake host with Spaces, as ClairUI sees one.
@MainActor
func spacesWindow(
  _ names: [String] = [], tabs: Int = 1, suite: String = #function,
  spaceShortcutPreference: SpaceShortcutPreference = SpaceShortcutPreference()
) -> (FakeHost, FakeBrowser, BrowserWindowController) {
  let host = FakeHost()
  host.addSpaces(names)
  let browser = FakeBrowser(host: host)
  for index in 0..<tabs {
    browser.addTab(title: "Tab \(index)", url: "https://\(index).example/", at: index, activate: index == 0)
  }
  let controller = BrowserWindowController(
    browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: UserDefaults(suiteName: suite)!),
    spaceShortcutPreference: spaceShortcutPreference)
  browser.clairWindow = controller
  return (host, browser, controller)
}

/// An incognito window on a fake host, as `spacesWindow` makes a regular one.
@MainActor
func incognitoWindow(tabs: Int = 1, suite: String = #function) -> (FakeHost, FakeBrowser, BrowserWindowController) {
  let host = FakeHost()
  let browser = FakeBrowser(host: host, profileKind: .incognito)
  for index in 0..<tabs {
    browser.addTab(title: "Tab \(index)", url: "https://\(index).example/", at: index, activate: index == 0)
  }
  let controller = BrowserWindowController(
    browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: UserDefaults(suiteName: suite)!))
  browser.clairWindow = controller
  return (host, browser, controller)
}

extension FakeHost {
  @discardableResult
  func addSpaces(_ names: [String]) -> [SpaceID] {
    names.compactMap { createSpace(named: $0, icon: nil) }
  }
}

@MainActor
struct SpacesLogicTests {
  let spaces: [any ClairSpace] = [
    FakeSpace(id: "a", name: "Home"), FakeSpace(id: "b", name: "Work", icon: "💼"), FakeSpace(id: "c", name: "Travel"),
  ]

  @Test func nextAndPreviousWrapAround() {
    #expect(SpacesLogic.neighbour(of: "c", by: 1, in: spaces) == "a")
    #expect(SpacesLogic.neighbour(of: "a", by: -1, in: spaces) == "c")
    #expect(SpacesLogic.neighbour(of: "a", by: 1, in: spaces) == "b")
    #expect(SpacesLogic.neighbour(of: "a", by: 1, in: [spaces[0]]) == nil)
  }

  @Test func controlNumberCountsFromOne() {
    #expect(SpacesLogic.space(number: 1, in: spaces) == "a")
    #expect(SpacesLogic.space(number: 3, in: spaces) == "c")
    #expect(SpacesLogic.space(number: 4, in: spaces) == nil)
    #expect(SpacesLogic.space(number: 0, in: spaces) == nil)
  }

  @Test func aLaterSpaceSlidesInFromTheTrailingSide() {
    #expect(SpacesLogic.slidesFromTrailing(to: "b", from: "a", in: spaces))
    #expect(!SpacesLogic.slidesFromTrailing(to: "a", from: "c", in: spaces))
  }

  // MARK: The switcher (spaces spec, "Sidebar footer")

  @Test func oneSpaceHasNoSwitcher() {
    #expect(SpacesLogic.switcherItems([spaces[0]], shown: "a").isEmpty)
  }

  @Test func twoSpacesHaveTwoItemsTheShownOneCurrent() {
    let items = SpacesLogic.switcherItems(Array(spaces.prefix(2)), shown: "a")
    #expect(items.map(\.spaceID) == ["a", "b"])
    #expect(items.map(\.isCurrent) == [true, false])
    #expect(items.map(\.icon) == [nil, "💼"])
    #expect(items.map(\.identifier) == ["clair.space.1", "clair.space.2"])
  }

  /// An item has its profile's name while there are two profiles, and none
  /// with one; the first nine have the keys of their shortcut.
  @Test func switcherItemsHaveTheirProfileAndTheirKeys() {
    let profiles = [FakeProfile(id: "p", name: "Personal"), FakeProfile(id: "o", name: "Office")]
    let ten: [any ClairSpace] = (1...10).map { FakeSpace(id: "\($0)", name: "\($0)", profile: $0 == 2 ? "o" : "p") }
    let two = SpacesLogic.switcherItems(ten, profiles: profiles, shown: "1")
    #expect(two.prefix(3).map(\.profileName) == ["Personal", "Office", "Personal"])
    #expect(two[1].shortcut == ["⌃", "2"])
    #expect(two[8].shortcut == ["⌃", "9"])
    #expect(two[9].shortcut.isEmpty)
    #expect(two[1].notCurrent.profileName == "Office")
    let one = SpacesLogic.switcherItems(ten, profiles: [profiles[0]], shown: "1")
    #expect(one.allSatisfy { $0.profileName == nil })
    #expect(one[0].shortcut == ["⌃", "1"])
  }

  /// With Cmd chosen for the Spaces, the first nine have ⌘ and their number,
  /// and the tenth still none.
  @Test func aSpacesKeysFollowTheModifier() {
    let ten: [any ClairSpace] = (1...10).map { FakeSpace(id: "\($0)", name: "\($0)", profile: "p") }
    let items = SpacesLogic.switcherItems(ten, shown: "1", modifier: .command)
    #expect(items[0].shortcut == ["⌘", "1"])
    #expect(items[8].shortcut == ["⌘", "9"])
    #expect(items[9].shortcut.isEmpty)
  }

  /// The items a dragged one has passed move by its width toward the place
  /// it left, and no other does: none passed, one and two in each direction,
  /// a wide dragged item among narrow ones, and a strip laid out right to
  /// left.
  @Test func theItemsADragPassesMakeRoom() {
    let widths: [CGFloat] = [34, 34, 34, 34]
    let centers: [CGFloat] = [17, 51, 85, 119]
    func offsets(_ from: Int, _ to: Int) -> [CGFloat] {
      SpacesLogic.dragOffsets(from: from, to: to, widths: widths, centers: centers)
    }
    #expect(offsets(2, 2) == [0, 0, 0, 0])
    #expect(offsets(2, 1) == [0, 34, 0, 0])
    #expect(offsets(3, 1) == [0, 34, 34, 0])
    #expect(offsets(1, 2) == [0, 0, -34, 0])
    #expect(offsets(0, 2) == [0, -34, -34, 0])
    // A compact strip's wide item, dragged past two small ones.
    #expect(
      SpacesLogic.dragOffsets(from: 0, to: 2, widths: [22.5, 7, 7], centers: [11.25, 26, 33]) == [0, -22.5, -22.5])
    // Right to left, the first item is the rightmost.
    #expect(
      SpacesLogic.dragOffsets(from: 2, to: 0, widths: [34, 34, 34], centers: [85, 51, 17]) == [-34, -34, 0])
    // A slot the strip doesn't have moves nothing.
    #expect(offsets(2, 9) == [0, 0, 0, 0])
  }

  @Test func aDraggedSpaceLandsInTheNearestSlot() {
    // Five items 34 pt apart: half a pitch or more moves one slot.
    #expect(SpacesLogic.dragTarget(from: 4, translation: -136, pitch: 34, count: 5) == 0)
    #expect(SpacesLogic.dragTarget(from: 0, translation: 18, pitch: 34, count: 5) == 1)
    #expect(SpacesLogic.dragTarget(from: 0, translation: 16, pitch: 34, count: 5) == 0)
    #expect(SpacesLogic.dragTarget(from: 2, translation: 500, pitch: 34, count: 5) == 4)
    #expect(SpacesLogic.dragTarget(from: 2, translation: -500, pitch: 34, count: 5) == 0)
    // From the centres: as the pitch for even ones, ties included.
    let even: [CGFloat] = [18, 52, 86, 120, 154]
    for (from, translation) in [(4, -136), (0, 18), (0, 16), (0, 17), (2, 500), (2, -500), (3, -17)] as [(Int, CGFloat)] {
      #expect(
        SpacesLogic.dragTarget(from: from, translation: translation, centers: even)
          == SpacesLogic.dragTarget(from: from, translation: translation, pitch: 34, count: 5))
    }
    // A compact strip's: a 24 pt current item first, then 10 pt ones 8 pt
    // apart. Dropped on the second item's centre, it lands there.
    let compact: [CGFloat] = [12, 27, 35, 43, 51]
    #expect(SpacesLogic.dragTarget(from: 0, translation: 15, centers: compact) == 1)
    #expect(SpacesLogic.dragTarget(from: 0, translation: 23, centers: compact) == 2)
    #expect(SpacesLogic.dragTarget(from: 2, translation: -23, centers: compact) == 0)
  }

  // MARK: The header's menu (spaces spec, "Space header", "Deleting a Space")

  @Test func headerMenuOffersArcsItems() {
    let titles = SpacesLogic.headerMenu(spaceCount: 2, hasIcon: false).map { $0?.title }
    // New Folder between dividers after Set Profile.
    #expect(
      titles == [
        "Change Space Icon…", "Rename Space…", "Set Profile", nil, "New Folder", nil, "Manage Spaces…", nil,
        "Delete Space",
      ])
  }

  @Test func headerMenuOffersRemoveSpaceIconOnlyWithAnIcon() {
    let titles = SpacesLogic.headerMenu(spaceCount: 2, hasIcon: true).map { $0?.title }
    #expect(Array(titles.prefix(3)) == ["Change Space Icon…", "Remove Space Icon", "Rename Space…"])
    #expect(!SpacesLogic.headerMenu(spaceCount: 2, hasIcon: false).contains { $0?.command == .removeIcon })
  }

  @Test func deleteSpaceIsOffForTheOnlySpace() {
    let delete = { (count: Int) in SpacesLogic.headerMenu(spaceCount: count, hasIcon: true).compactMap { $0 }.first { $0.command == .delete } }
    #expect(delete(1)?.isEnabled == false)
    #expect(delete(2)?.isEnabled == true)
    let others = SpacesLogic.headerMenu(spaceCount: 1, hasIcon: true).compactMap { $0 }.filter { $0.command != .delete }
    #expect(others.allSatisfy { $0.isEnabled })
  }

  // MARK: Move to Space

  @Test func moveToSpaceListsEveryOtherSpace() {
    #expect(SpacesLogic.moveTargets(from: "b", in: spaces).map(\.spaceID) == ["a", "c"])
    #expect(SpacesLogic.moveTargets(from: "a", in: [spaces[0]]).isEmpty)
    #expect(SpacesLogic.label(of: spaces[1]) == "💼 Work")
    #expect(SpacesLogic.label(of: spaces[0]) == "Home")
  }

  /// "What Move to lists": Favorites beside a star, then the other Spaces.
  @Test func moveToListsFavoritesThenTheOtherSpaces() {
    let menu = TabMenus.items(
      tab: FakeTab(id: 1, title: "One"), canPin: true, moveTargets: SpacesLogic.moveTargets(from: "a", in: spaces),
      actions: nil)
    guard case .submenu(_, let items) = menu.first(where: { $0.title == "Move to" }) else {
      Issue.record("The row's menu has no Move to")
      return
    }
    #expect(items.map(\.title) == ["Favorites", nil, "💼 Work", "Travel"])
    guard case .symbol(_, "star", _) = items.first else { Issue.record("Favorites has no star"); return }
  }

  /// "One Space": Favorites alone; and no Move to in an incognito window.
  @Test func moveToWithOneSpaceListsFavoritesAlone() {
    let menu = { (canPin: Bool) in
      TabMenus.items(tab: FakeTab(id: 1, title: "One"), canPin: canPin, moveTargets: [], actions: nil)
    }
    guard case .submenu(_, let items) = menu(true).first(where: { $0.title == "Move to" }) else {
      Issue.record("The row's menu has no Move to")
      return
    }
    #expect(items.map(\.title) == ["Favorites"])
    #expect(!menu(false).contains { $0.title == "Move to" })
  }

  // MARK: Names and the form

  @Test func newSpaceFormNeedsAName() {
    var form = NewSpaceFormState()
    #expect(!form.canCreate)
    form.name = "   "
    #expect(!form.canCreate)
    form.name = " Work "
    #expect(form.canCreate)
    #expect(SpacesLogic.cleanName(form.name) == "Work")
  }

  /// One whole sentence for each pairing, worded for each count
  /// (localization spec, "Counts and names sit in whole sentences").
  @Test func theDeletionMessageIsWordedForEachCount() {
    #expect(SpacesLogic.deletionMessage(tabCount: 1) == "Deleting it closes its tab.")
    #expect(SpacesLogic.deletionMessage(tabCount: 3) == "Deleting it closes its 3 tabs.")
    #expect(SpacesLogic.deletionMessage(tabCount: 0, folderCount: 1) == "Deleting it removes its folder.")
    #expect(SpacesLogic.deletionMessage(tabCount: 0, folderCount: 2) == "Deleting it removes its 2 folders.")
    #expect(
      SpacesLogic.deletionMessage(tabCount: 1, folderCount: 1) == "Deleting it closes its tab and removes its folder.")
    #expect(
      SpacesLogic.deletionMessage(tabCount: 1, folderCount: 2) == "Deleting it closes its tab and removes its 2 folders.")
    #expect(
      SpacesLogic.deletionMessage(tabCount: 3, folderCount: 1) == "Deleting it closes its 3 tabs and removes its folder.")
    #expect(
      SpacesLogic.deletionMessage(tabCount: 3, folderCount: 2)
        == "Deleting it closes its 3 tabs and removes its 2 folders.")
    #expect(SpacesLogic.deletionMessage(tabCount: 1234) == "Deleting it closes its 1,234 tabs.")
  }

  @Test func aManageSpacesRowReadsItsTabsWordedForTheCount() {
    let space = FakeSpace(id: "work", name: "Work")
    #expect(ManageSpacesRow(space: space, tabCount: 0).accessibilityText == "Work, 0 tabs")
    #expect(ManageSpacesRow(space: space, tabCount: 1).accessibilityText == "Work, 1 tab")
    #expect(ManageSpacesRow(space: space, tabCount: 3).accessibilityText == "Work, 3 tabs")
  }

  @Test func aSpaceCountIsWordedForItsNumber() {
    #expect(SpacesLogic.spaceCountLabel(0) == nil)
    #expect(SpacesLogic.spaceCountLabel(1) == "1 Space")
    #expect(SpacesLogic.spaceCountLabel(2) == "2 Spaces")
  }
}

/// The icon field's helper.
struct SpaceIconTests {
  @Test func keepsTheFirstEmojiOfMixedText() {
    #expect(EmojiIcon.edit(for: "ab📚cd✈️") == .set("📚"))
    #expect(EmojiIcon.edit(for: "📚✈️") == .set("📚"))
  }

  @Test func keepsSkinTonesAndJoinedSequences() {
    #expect(EmojiIcon.edit(for: "👍🏽") == .set("👍🏽"))
    #expect(EmojiIcon.edit(for: "x👩‍💻") == .set("👩‍💻"))
    #expect(EmojiIcon.edit(for: "✈️") == .set("✈️"))
    #expect(EmojiIcon.edit(for: "🏳️‍🌈!") == .set("🏳️‍🌈"))
  }

  @Test func textWithNoEmojiChangesNothing() {
    #expect(EmojiIcon.edit(for: "a") == .unchanged)
    #expect(EmojiIcon.edit(for: "123 #") == .unchanged)
  }

  @Test func emptyClears() {
    #expect(EmojiIcon.edit(for: "") == .clear)
  }

  /// A command the field editor sends, such as Delete or Return.
  @MainActor
  private func command(_ selector: Selector, to view: IconPickerView) {
    _ = view.control(NSTextField(), textView: NSTextView(), doCommandBy: selector)
  }

  /// Only the emoji picker changes the icon: it keeps the first emoji, and
  /// typing changes nothing (spaces spec, "Space icon").
  @MainActor
  @Test func onlyThePickerChangesTheIcon() {
    var changes: [String?] = []
    let view = IconPickerView()
    view.icon = "📚"
    view.onChange = { changes.append($0) }
    view.receive("✈️")
    #expect(changes.isEmpty)
    view.beginPicking()
    view.receive("a")
    #expect(changes.isEmpty)
    view.receive("x✈️🌴")
    #expect(changes == ["✈️"])
    #expect(view.icon == "✈️")
    command(#selector(NSResponder.deleteBackward(_:)), to: view)
    #expect(changes == ["✈️", nil])
    #expect(view.icon == nil)
  }

  /// In a live edit the field keeps editing as emoji arrive, so a later
  /// emoji and Delete still reach it, and Tab moves focus on, ending it.
  @MainActor
  @Test func aLiveEditKeepsTakingEmoji() async throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 200, height: 100), styleMask: [.titled], backing: .buffered,
      defer: false)
    window.isReleasedWhenClosed = false
    let other = NSTextField(frame: NSRect(x: 60, y: 10, width: 100, height: 22))
    let view = IconPickerView(frame: NSRect(x: 10, y: 10, width: 26, height: 26))
    window.contentView?.addSubview(view)
    window.contentView?.addSubview(other)
    view.input.nextKeyView = other
    var changes: [String?] = []
    var ends = 0
    var opened = 0
    view.onChange = { changes.append($0) }
    view.onEnd = { ends += 1 }
    view.openPicker = { opened += 1 }
    view.beginPicking()
    try await Task.sleep(for: .milliseconds(100))
    #expect(opened == 1)
    let editor = try #require(view.input.currentEditor() as? NSTextView)
    editor.insertText("📚", replacementRange: editor.selectedRange())
    #expect(changes == ["📚"])
    #expect(view.input.currentEditor() != nil)
    #expect(editor.string.isEmpty)
    editor.insertText("✈️", replacementRange: editor.selectedRange())
    #expect(changes == ["📚", "✈️"])
    editor.doCommand(by: #selector(NSResponder.deleteBackward(_:)))
    #expect(changes == ["📚", "✈️", nil])
    #expect(ends == 0)
    editor.doCommand(by: #selector(NSResponder.insertTab(_:)))
    #expect(ends == 1)
    #expect(!view.isPicking)
    window.close()
  }

  /// Each edit ends once, by Return or Esc, and one that something else ends
  /// isn't reported.
  @MainActor
  @Test func everyEditEndsOnce() {
    var ends = 0
    let view = IconPickerView()
    view.onEnd = { ends += 1 }
    view.beginPicking()
    command(#selector(NSResponder.insertNewline(_:)), to: view)
    command(#selector(NSResponder.cancelOperation(_:)), to: view)
    #expect(ends == 1)
    #expect(!view.isPicking)
    view.beginPicking()
    command(#selector(NSResponder.cancelOperation(_:)), to: view)
    #expect(ends == 2)
    view.beginPicking()
    view.cancelPicking()
    #expect(ends == 2)
    #expect(!view.isPicking)
  }
}

/// The Spaces' one model and its changes.
@MainActor
struct SpacesModelTests {
  @Test func renamingCleansTheNameAndSkipsItsOwn() {
    let host = FakeHost()
    let model = SpacesModel(host: host)
    model.renameSpace(FakeHost.homeID, to: "  ")
    model.renameSpace(FakeHost.homeID, to: " Home ")
    #expect(!host.commands.contains { $0.hasPrefix("rename") })
    model.renameSpace(FakeHost.homeID, to: " Research ")
    #expect(host.spaces[0].name == "Research")
    #expect(model.spaces[0].name == "Research")
  }

  @Test func creatingCleansTheName() {
    let host = FakeHost()
    let model = SpacesModel(host: host)
    #expect(model.createSpace(named: "   ", icon: nil, profile: FakeHost.defaultProfileID) == nil)
    let work = model.createSpace(named: " Work ", icon: "💼", profile: FakeHost.defaultProfileID)
    #expect(work == host.spaces[1].spaceID)
    #expect(host.spaces[1].name == "Work")
  }

  @Test func deletionTellsWhetherToAsk() throws {
    let (host, browser, controller) = spacesWindow()
    let model = controller.model.spaces
    #expect(model.deletion(of: FakeHost.homeID) == nil)
    let work = try #require(model.createSpace(named: "Work", icon: nil, profile: FakeHost.defaultProfileID))
    #expect(model.deletion(of: "gone") == nil)
    #expect(try #require(model.deletion(of: work)).needsConfirmation == false)
    browser.showSpace(work)
    browser.addTab(title: "Work tab")
    let deletion = try #require(model.deletion(of: work))
    #expect(deletion.space.name == "Work")
    #expect(deletion.tabCount == 1)
    #expect(deletion.needsConfirmation)
    model.deleteSpace(work)
    #expect(host.spaces.map(\.name) == ["Home"])
    model.deleteSpace(FakeHost.homeID)
    #expect(host.spaces.count == 1)
  }

  /// The engine tells of a deleted Space while its tabs are still closing,
  /// and pushes no list for it afterwards.
  @Test func aDeletedSpacesTabsAreDropped() {
    let (host, browser, _) = spacesWindow(["Work"])
    let work = host.spaces[1].spaceID
    let model = SpacesModel(host: host)
    model.tabsDidChange(browser.allTabs, inSpace: work)
    model.tabsDidChange(browser.allTabs, inSpace: "private")
    #expect(model.tabs(inSpace: work).count == 1)
    model.spacesDidChange([host.spaces[0]])
    #expect(model.tabs(inSpace: work).isEmpty)
    // An incognito window's Space was never one of the user's.
    #expect(model.tabs(inSpace: "private").count == 1)
  }
}

/// The window's Space actions against the fake host.
@MainActor
struct SpaceActionsTests {
  @Test func theWindowListsOnlyItsSpacesTabs() {
    let (host, browser, controller) = spacesWindow(["Work"], tabs: 2)
    let work = host.spaces[1].spaceID
    controller.showSpace(work)
    #expect(controller.model.shownSpaceID == work)
    #expect(controller.model.tabs.isEmpty)
    browser.addTab(title: "Work tab")
    #expect(controller.model.tabs.map(\.title) == ["Work tab"])
    controller.showSpace(FakeHost.homeID)
    #expect(controller.model.tabs.map(\.title) == ["Tab 0", "Tab 1"])
  }

  /// An incognito window's tabs stay its own; a regular window lists every
  /// window's, in SharedTabsTests.
  @Test func anotherWindowsTabsAreLeftOut() {
    let (host, _, controller) = incognitoWindow(tabs: 1)
    let other = FakeBrowser(host: host, profileKind: .incognito)
    other.addTab(title: "Elsewhere")
    #expect(host.list(controller.model.shownSpaceID).count == 2)
    #expect(controller.model.tabs.map(\.title) == ["Tab 0"])
  }

  @Test func showingASpaceWithNoTabsOpensTheCommandBar() {
    let (host, _, controller) = spacesWindow(["Work"])
    controller.showSpace(host.spaces[1].spaceID)
    #expect(controller.model.commandBar?.mode == .newTab)
  }

  @Test func removeSpaceIconClearsTheIcon() throws {
    let (host, _, controller) = spacesWindow()
    host.setIcon("💼", forSpace: FakeHost.homeID)
    let space = try #require(controller.model.shownSpace)
    #expect(space.icon == "💼")
    let items = SpaceHeaderView.menuItems(for: space, model: controller.model, actions: controller)
    let remove = items.compactMap { item -> (() -> Void)? in
      if case .action("Remove Space Icon", let run) = item { return run }
      return nil
    }
    try #require(remove.count == 1)
    remove[0]()
    #expect(host.spaces[0].icon == nil)
  }

  @Test func creatingASpaceShowsIt() {
    let (host, browser, controller) = spacesWindow()
    controller.beginNewSpace()
    #expect(controller.model.newSpaceForm != nil)
    controller.createSpace(named: " Work ", icon: "💼", profile: nil)
    #expect(controller.model.newSpaceForm == nil)
    #expect(host.spaces.map(\.name) == ["Home", "Work"])
    #expect(host.spaces.last?.icon == "💼")
    #expect(browser.shownSpaceID == host.spaces[1].spaceID)
  }

  @Test func cancellingCreatesNothing() {
    let (host, browser, controller) = spacesWindow()
    controller.beginNewSpace()
    controller.model.newSpaceForm?.name = "Work"
    controller.cancelNewSpace()
    #expect(controller.model.newSpaceForm == nil)
    #expect(host.spaces.count == 1)
    #expect(browser.shownSpaceID == FakeHost.homeID)
  }

  /// Esc in the form, from its focused name field, cancels.
  @Test func escInTheFormCreatesNothing() throws {
    let (host, _, controller) = spacesWindow()
    controller.beginNewSpace()
    controller.model.newSpaceForm?.name = "Nope"
    let form = NewSpaceFormView(model: controller.model, actions: controller)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 260, height: 600), styleMask: [.titled], backing: .buffered,
      defer: false)
    window.contentView = form
    window.showOffScreen()
    window.takeKeyboard()
    defer { window.orderOut(nil) }
    // The form focuses its name field once it appears.
    RunLoop.main.run(until: .now + 0.5)
    let escape = NSEvent.keyEvent(
      with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
      context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53)
    window.sendEvent(try #require(escape))
    RunLoop.main.run(until: .now + 0.2)
    #expect(controller.model.newSpaceForm == nil)
    #expect(host.spaces.count == 1)
  }

  @Test func deletingAnEmptySpaceSkipsTheConfirmation() {
    let (host, _, controller) = spacesWindow(["Work"])
    let work = host.spaces[1].spaceID
    controller.deleteSpace(work)
    #expect(controller.dialogs.showing == nil)
    #expect(host.spaces.map(\.name) == ["Home"])
  }

  @Test func deletingASpaceWithTabsAsksFirst() throws {
    let (host, browser, controller) = spacesWindow(["Work"])
    let work = host.spaces[1].spaceID
    browser.showSpace(work)
    browser.addTab(title: "Work tab")
    controller.deleteSpace(work)
    let dialog = try #require(controller.dialogs.showing)
    #expect(dialog.page.title == "Delete the “Work” Space?")
    #expect(dialog.page.message == "Deleting it closes its tab.")
    #expect(host.spaces.count == 2)
    dialog.answer(.accepted)
    #expect(host.spaces.map(\.name) == ["Home"])
    #expect(browser.shownSpaceID == FakeHost.homeID)
    #expect(browser.allTabs.allSatisfy { $0.spaceID == FakeHost.homeID })
  }

  @Test func theOnlySpaceIsntDeleted() {
    let (host, _, controller) = spacesWindow()
    controller.deleteSpace(FakeHost.homeID)
    #expect(controller.dialogs.showing == nil)
    #expect(host.spaces.count == 1)
  }

  /// The window follows its active tab, with no notice.
  @Test func movingTheActiveTabShowsItsNewSpace() {
    let (host, browser, controller) = spacesWindow(["Work"], tabs: 3)
    let work = host.spaces[1].spaceID
    let active = browser.activeTabID
    controller.moveTab(active, toSpace: work)
    #expect(browser.shownSpaceID == work)
    #expect(controller.model.shownSpaceID == work)
    #expect(browser.activeTabID == active)
    #expect(host.list(work).first?.tabID == active)
    #expect(controller.model.tabs.first?.tabID == active)
    #expect(controller.model.notice.notice == nil)
  }

  /// Moving any other tab leaves the window, and says where the tab went.
  @Test func movingAnotherTabShowsANotice() {
    let (host, browser, controller) = spacesWindow(["Work"], tabs: 3)
    let work = host.spaces[1].spaceID
    let active = browser.activeTabID
    let other = try! #require(controller.model.tabs.first { $0.tabID != active }).tabID
    controller.moveTab(other, toSpace: work)
    #expect(browser.shownSpaceID == FakeHost.homeID)
    #expect(browser.activeTabID == active)
    #expect(host.list(work).first?.tabID == other)
    #expect(controller.model.notice.notice?.text == "Tab was moved to Work")
  }

  /// In an incognito window, which lists its own tabs only.
  @Test func draggingARowCountsTheWindowsTabsOnly() {
    let (host, browser, controller) = incognitoWindow(tabs: 2)
    let other = FakeBrowser(host: host, profileKind: .incognito)
    other.addTab(title: "Elsewhere", at: 1, activate: false)
    // The Space's list: Tab 0, Tab 1, Elsewhere, wherever the other window
    // put its tab; this window's rows are Tab 0 and Tab 1.
    let first = browser.tabs[0].tabID
    let windowIndex = TabListLogic.stripIndex(movingRow: 0, toRow: 1, in: controller.model.tabs)
    #expect(windowIndex == 1)
    controller.move(tab: first, to: windowIndex ?? 0)
    #expect(controller.model.tabs.map(\.title) == ["Tab 1", "Tab 0"])
    #expect(host.list(controller.model.shownSpaceID).contains { $0.title == "Elsewhere" })
  }

  @Test func spaceIndexSkipsOtherWindowsTabs() {
    let a = FakeTab(id: 1, browserID: 1), b = FakeTab(id: 2, browserID: 2), c = FakeTab(id: 3, browserID: 1)
    let d = FakeTab(id: 4, browserID: 1)
    // The Space: a, b (another window's), c, d. The window: a, c, d.
    let space: [any ClairTab] = [a, b, c, d], window: [any ClairTab] = [a, c, d]
    #expect(TabListLogic.spaceIndex(movingTab: 4, toWindowIndex: 0, windowTabs: window, spaceTabs: space) == 0)
    // Between c and d: b, c, a, d.
    #expect(TabListLogic.spaceIndex(movingTab: 1, toWindowIndex: 1, windowTabs: window, spaceTabs: space) == 2)
    #expect(TabListLogic.spaceIndex(movingTab: 1, toWindowIndex: 2, windowTabs: window, spaceTabs: space) == 3)
    #expect(TabListLogic.spaceIndex(movingTab: 9, toWindowIndex: 0, windowTabs: window, spaceTabs: space) == nil)
  }

  @Test func incognitoWindowsHaveNoSpaces() {
    let host = FakeHost()
    host.addSpaces(["Work"])
    let browser = FakeBrowser(host: host, profileKind: .incognito)
    browser.addTab(title: "Private")
    let controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces,
      preferences: SidebarPreferences(defaults: UserDefaults(suiteName: #function)!))
    browser.clairWindow = controller
    #expect(!controller.model.showsSpaces)
    #expect(controller.model.shownSpace == nil)
    #expect(controller.model.tabs.map(\.title) == ["Private"])
    controller.beginNewSpace()
    #expect(controller.model.newSpaceForm == nil)
    controller.showSpace(host.spaces[1].spaceID)
    #expect(!browser.commands.contains { $0.hasPrefix("showSpace") })
  }
}

/// Manage Spaces' state.
@MainActor
struct ManageSpacesTests {
  @Test func opensOnTheWindowsSpace() {
    let (host, _, controller) = spacesWindow(["Work", "Travel"])
    let work = host.spaces[1].spaceID
    controller.showSpace(work)
    let state = ManageSpacesState(spaces: controller.model.spaces, selecting: controller.model.shownSpaceID)
    #expect(state.selection == work)
    #expect(state.nameDraft == "Work")
  }

  @Test func addMakesANewSpaceLastAndSelectsIt() {
    let (host, _, controller) = spacesWindow()
    let state = ManageSpacesState(spaces: controller.model.spaces, selecting: FakeHost.homeID)
    state.add()
    #expect(host.spaces.map(\.name) == ["Home", "New Space"])
    #expect(state.selection == host.spaces[1].spaceID)
    #expect(state.nameDraft == "New Space")
    #expect(state.nameFocusRequests == 1)
  }

  @Test func removeIsOffForTheOnlySpace() {
    let (_, _, controller) = spacesWindow()
    let state = ManageSpacesState(spaces: controller.model.spaces, selecting: FakeHost.homeID)
    #expect(!state.canRemove)
    state.add()
    #expect(state.canRemove)
  }

  @Test func anEmptiedNameReverts() {
    let (host, _, controller) = spacesWindow()
    let state = ManageSpacesState(spaces: controller.model.spaces, selecting: FakeHost.homeID)
    state.nameDraft = "Res"
    state.nameChanged()
    #expect(host.spaces[0].name == "Res")
    state.nameDraft = "  "
    state.nameChanged()
    #expect(host.spaces[0].name == "Res")
    state.commitName()
    #expect(state.nameDraft == "Res")
  }

  @Test func draggingReordersSpaces() {
    let (host, _, controller) = spacesWindow(["Work", "Travel"])
    let state = ManageSpacesState(spaces: controller.model.spaces, selecting: FakeHost.homeID)
    state.move(host.spaces[2].spaceID, to: 0)
    #expect(host.spaces.map(\.name) == ["Travel", "Home", "Work"])
  }

  @Test func removingASpaceSelectsTheOneBefore() {
    let (host, _, controller) = spacesWindow(["Work", "Travel"])
    let travel = host.spaces[2].spaceID
    let state = ManageSpacesState(spaces: controller.model.spaces, selecting: travel)
    host.deleteSpace(travel)
    state.removed(travel, at: 2)
    #expect(state.selection == host.spaces[1].spaceID)
    #expect(state.nameDraft == "Work")
  }
}
