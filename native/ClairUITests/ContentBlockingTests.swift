// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import Testing

@testable import ClairUI

/// The rule that ties the switches to their lists, over the fake host's lists.
/// One case per scenario of the content-blocking spec's "A category is on
/// while one of its lists is" and "Switching a category".
@MainActor
struct ContentBlockingLogicTests {
  private let lists = FakeHost().blockLists
  private let ads: Set = ["easylist", "ublock-ads"]

  private func on(_ enabled: Set<String>) -> [ContentBlockingCategory] {
    ContentBlockingCategory.allCases.filter { ContentBlockingLogic.isOn($0, lists: lists, enabled: enabled) }
  }

  private func switching(
    _ category: ContentBlockingCategory, _ on: Bool, _ enabled: Set<String>, regional: Set<String> = []
  ) -> Set<String> {
    ContentBlockingLogic.switching(category, on: on, lists: lists, enabled: enabled, regional: regional)
  }

  @Test func theLastListOfACategory() {
    let next = ContentBlockingLogic.checking("easyprivacy", on: false, enabled: ads.union(["easyprivacy"]))
    #expect(next == ads)
    #expect(on(next) == [.ads])
  }

  @Test func oneListOfACategory() {
    let next = ContentBlockingLogic.checking("ublock-cookies", on: true, enabled: [])
    #expect(next == ["ublock-cookies"])
    #expect(on(next) == [.cookieBanners])
  }

  @Test func aRegionalListAlone() {
    let next = ContentBlockingLogic.checking("polish", on: true, enabled: [])
    #expect(next == ["polish"])
    #expect(on(next) == [.ads])
  }

  @Test(arguments: [
    (ContentBlockingCategory.trackers, Set(["easyprivacy", "ublock-privacy"])),
    (.cookieBanners, Set(["easylist-cookies", "ublock-cookies"])),
  ])
  func turningTrackersOrCookieBannersOnAndOff(category: ContentBlockingCategory, own: Set<String>) {
    let others = ads.union(["polish"])
    #expect(switching(category, true, others) == others.union(own))
    // From one of its lists, too.
    #expect(switching(category, false, others.union(own.prefix(1))) == others)
  }

  /// Turning ads off takes the regional lists with it, and back on brings the
  /// Ad Blockers lists alone, the one turned off by hand among them.
  @Test func turningAdsOffAndOnAgain() {
    let off = switching(.ads, false, ["easylist", "polish", "easyprivacy"])
    #expect(off == ["easyprivacy"])
    #expect(switching(.ads, true, off) == ads.union(["easyprivacy"]))
  }

  /// The locale's regional lists come with it, and the others stay as they are.
  @Test func turningAdsOnTurnsOnTheLocalesLists() {
    #expect(switching(.ads, true, ["polish"], regional: ["vietnamese"]) == ads.union(["polish", "vietnamese"]))
    #expect(switching(.trackers, true, [], regional: ["vietnamese"]) == ["easyprivacy", "ublock-privacy"])
  }
}

/// Which regional lists a locale gets.
struct RegionalBlockListsTests {
  @Test(arguments: [
    ("DE", "en", ["german"]),
    ("US", "ko", ["korean"]),
    ("BE", "en", ["dutch", "french"]),
    // The region's and the language's.
    ("CH", "fr", ["french", "german"]),
    ("GB", "en", []),
    // Never RU AdList, which uBlock Origin gives it.
    ("UA", "uk", []),
  ])
  func byRegionAndLanguage(region: String, language: String, expected: [String]) {
    #expect(RegionalBlockLists.ids(region: region, language: language).sorted() == expected)
  }
}

/// The app's model of what's blocked, over the fake host.
@MainActor
struct ContentBlockingModelTests {
  private let host = FakeHost()
  private let defaults = ["easylist", "ublock-ads", "easyprivacy", "ublock-privacy"]

  private func model(regional: Set<String> = []) -> ContentBlockingModel {
    ContentBlockingModel(host: host, spaces: host.spacesModel, regional: regional)
  }

  @Test func theDefaultsAreOnUntilTheUserChooses() {
    let model = model()
    model.start(environment: [:])
    #expect(host.enabledBlockListIDs == defaults)
    #expect(!host.blockListsWereChosen)
    #expect(host.contentBlockingStarts == 1)
    #expect(ContentBlockingCategory.allCases.filter(model.isOn) == [.ads, .trackers])
  }

  @Test func whatTheUserChoseStaysNothingOnIncluded() {
    host.setEnabledBlockListIDs([], asDefaults: false)
    let model = model()
    model.start(environment: [:])
    #expect(host.enabledBlockListIDs.isEmpty)
    #expect(host.contentBlockingStarts == 1)
    #expect(!model.isAnyOn)
  }

  /// Onboarding's regional list is a default that the next launch keeps, which
  /// only a launch without onboarding doesn't have.
  @Test func onboardingsRegionalListOutlivesALaunch() {
    let first = model(regional: ["polish"])
    first.start(environment: [:])
    #expect(host.enabledBlockListIDs == defaults)
    first.turnOnRegionalLists()
    #expect(host.enabledBlockListIDs == defaults + ["polish"])
    model(regional: ["polish"]).start(environment: [:])
    #expect(host.enabledBlockListIDs == defaults + ["polish"])
    #expect(!host.blockListsWereChosen)
  }

  @Test func onboardingLeavesWhatTheUserChose() {
    let model = model(regional: ["polish"])
    model.start(environment: [:])
    model.turnOnRegionalLists()
    model.set(list: "polish", on: false)
    model.turnOnRegionalLists()
    #expect(host.enabledBlockListIDs == defaults)
  }

  /// The runtime suite's stand-in for a ClairUI without content blocking.
  @Test func theTestVariableKeepsItFromStarting() {
    model().start(environment: [ContentBlockingModel.offVariable: "1"])
    #expect(host.enabledBlockListIDs.isEmpty)
    #expect(host.contentBlockingStarts == 0)
  }

  @Test func aSwitchIsTheUsersChoice() {
    let model = model()
    model.start(environment: [:])
    model.set(.trackers, on: false)
    #expect(host.enabledBlockListIDs == ["easylist", "ublock-ads"])
    #expect(host.blockListsWereChosen)
    model.set(list: "polish", on: true)
    #expect(host.enabledBlockListIDs == ["easylist", "ublock-ads", "polish"])
  }

  /// A change made elsewhere reaches it with nothing telling it but the host.
  @Test func itFollowsTheHost() {
    let model = model()
    host.setEnabledBlockListIDs(["ublock-cookies"], asDefaults: false)
    host.setContentBlockingExcluded(true, forSite: "example.com")
    #expect(model.isOn(.cookieBanners) && !model.isOn(.ads))
    #expect(model.excludedSites == ["example.com"])
  }

  @Test func onlyWebPagesHaveASite() {
    let model = model()
    #expect(model.site(for: URL(string: "https://news.example.com/article")) == "example.com")
    #expect(model.site(for: URL(string: "http://localhost:3000/")) == "localhost")
    for url in ["chrome://settings/", "file:///a.html", "about:blank"] {
      #expect(model.site(for: URL(string: url)) == nil)
    }
    #expect(model.site(for: nil) == nil)
  }
}

/// The dialog of lists behind "Customize…".
@MainActor
struct BlockListsDialogTests {
  private let host = FakeHost()
  private let presenter = ClairDialogPresenter(host: .init(begin: { _ in }, end: { _ in }))

  @Test func theSectionsAndRowsAreInTheCatalogsOrder() {
    let groups = BlockListGroup.groups(of: host.blockLists)
    #expect(groups.map(\.title) == ["Ad Blockers", "Trackers", "Cookie Banners", "Regional Ad Blockers"])
    #expect(groups.flatMap { $0.lists.map(\.listID) } == host.blockLists.map(\.listID))
  }

  /// Onboarding's has none, since no page can open there.
  @Test func hidingTheInfoButtonsLeavesNone() {
    func buttons(_ openHomePage: (@MainActor (URL) -> Void)?) -> Int {
      let view = NSHostingView(
        rootView: BlockListsView(model: ContentBlockingModel(host: host), openHomePage: openHomePage))
      view.setFrameSize(NSSize(width: ClairDialogView.contentWidth, height: BlockListsView.height))
      view.layoutSubtreeIfNeeded()
      return view.subviewsOfType(NSButton.self).count
    }
    // SwiftUI's checkboxes aren't AppKit's buttons, and its borderless ones are.
    #expect(buttons { _ in } == host.blockLists.count)
    #expect(buttons(nil) == 0)
  }

  @Test func doneIsItsOnlyButtonAndItOpensOnce() throws {
    let model = ContentBlockingModel(host: host)
    let dialog = try #require(BlockListsDialog.show(on: presenter, model: model, openHomePage: nil))
    #expect(BlockListsDialog.show(on: presenter, model: model, openHomePage: nil) == nil)
    #expect(dialog.page.buttons.map(\.title) == ["Done"])
    #expect(dialog.page.escapePressesDefault)
    dialog.press(dialog.page.buttons[0])
    #expect(presenter.showing == nil)
  }
}
