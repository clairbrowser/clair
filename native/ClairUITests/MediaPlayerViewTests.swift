// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The sidebar's media player in a window: a card, the stack of them in its
/// slot above the update banner's, and what their buttons ask of the host.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct MediaPlayerViewTests {
  private let host = FakeHost()
  private let browser: FakeBrowser
  private let controller: BrowserWindowController
  private let banner = UpdateBannerState()
  private let defaults: UserDefaults
  /// A tab that plays in the background, on a site that isn't a music site.
  private let playing: FakeTab
  /// The tab the window shows.
  private let shown: FakeTab

  init() {
    defaults = UserDefaults(suiteName: "MediaPlayerViewTests")!
    defaults.removePersistentDomain(forName: "MediaPlayerViewTests")
    browser = FakeBrowser(host: host)
    let toolbar = ToolbarPreference(defaults: defaults)
    toolbar.isOn = false
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, updateBanner: banner,
      preferences: SidebarPreferences(defaults: defaults), peekPreference: PeekPreference(defaults: defaults),
      pinsPreferences: PinsPreferences(defaults: defaults), toolbarPreference: toolbar)
    browser.clairWindow = controller
    controller.sidebar.sidebarView.reducesMotion = { true }
    playing = browser.addTab(title: "A song", url: "https://radio.example/")
    shown = browser.addTab(title: "Shown", url: "https://shown.example/")
    browser.change(playing.with(mediaPlayback: .playing))
    settle()
  }

  /// Runs the run loop, with a layout pass after each turn, until the stack
  /// shows the model's cards and `done` holds, for at most two seconds.
  private func settle(until done: () -> Bool = { true }) {
    let deadline = Date.now + 2
    var turns = 0
    repeat {
      // What's still missing after two turns takes time of its own.
      if turns < 2 { runLoopTurn() } else { RunLoop.main.run(mode: .default, before: .now + 0.02) }
      controller.rootViewController.view.layoutSubtreeIfNeeded()
      turns += 1
      let caughtUp = sidebar.players?.cards.map(\.tabID) == controller.model.mediaPlayers.cards
      // Two turns at least: a model effect runs a turn after its change.
      if turns >= 2, caughtUp, done() { return }
    } while Date.now < deadline
  }

  /// A layout pass alone, with no turn of the run loop.
  private func layOut() {
    controller.rootViewController.view.layoutSubtreeIfNeeded()
  }

  private var sidebar: SidebarRootView { controller.sidebar.sidebarView }
  private var players: MediaPlayerStackView { sidebar.players! }

  private func first<View: NSView>(_ type: View.Type, in view: NSView? = nil) -> View? {
    for child in (view ?? sidebar).subviews {
      if let found = child as? View ?? first(type, in: child) { return found }
    }
    return nil
  }

  private func frame(_ view: NSView) -> CGRect { view.convert(view.bounds, to: sidebar) }

  /// More tabs that play in the background, each started after the last.
  @discardableResult
  private func addPlaying(_ count: Int) -> [FakeTab] {
    let tabs = (0..<count).map { index in
      let tab = browser.addTab(title: "More \(index)", url: "https://more\(index).example/", activate: false)
      browser.change(tab.with(mediaPlayback: .playing))
      return tab.with(mediaPlayback: .playing)
    }
    settle()
    return tabs
  }

  /// A card of its own, outside the sidebar, for `tab`.
  private func card(for tab: FakeTab) -> MediaPlayerCardView {
    MediaPlayerCardView(tabID: tab.tabID, model: controller.model, actions: controller)
  }

  // MARK: The card

  /// At the narrowest sidebar's card, 164 − 2 × 8, and the widest's, at rest
  /// and with its title row.
  @Test(arguments: [false, true])
  func theCardLaysOutSoundly(expanded: Bool) {
    let card = card(for: playing)
    card.isExpanded = expanded
    let height = Metrics.MediaPlayer.cardHeight(expanded: expanded)
    expectSoundLayout(of: card, sizes: [NSSize(width: 148, height: height), NSSize(width: 484, height: height)])
  }

  /// `media-player`, "The card's controls": five controls spread evenly,
  /// none cut off or overlapping at the narrowest sidebar, and in the same
  /// places with the title row above them.
  @Test func theControlsAreSpreadEvenlyAndKeepTheirPlaces() throws {
    let card = card(for: playing)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 148, height: 66), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 148, height: 66))
    window.contentView = content
    content.addSubview(constrained: card)
    NSLayoutConstraint.activate([
      card.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      card.trailingAnchor.constraint(equalTo: content.trailingAnchor),
      card.bottomAnchor.constraint(equalTo: content.bottomAnchor),
    ])
    content.layoutSubtreeIfNeeded()
    #expect(card.frame.height == 33)
    let atRest = card.controls.map(\.frame)
    #expect(atRest.map(\.midX) == [22, 48, 74, 100, 126])
    for (before, after) in zip(atRest, atRest.dropFirst()) { #expect(before.maxX <= after.minX) }
    #expect(atRest.allSatisfy { card.bounds.contains($0) })
    #expect(!card.showsTitleRow && card.showsControls)
    card.isExpanded = true
    content.layoutSubtreeIfNeeded()
    #expect(card.frame.height == 66)
    // The same places from the card's bottom, which stays.
    #expect(card.controls.map { $0.frame.offsetBy(dx: 0, dy: -33) } == atRest)
    #expect(card.showsTitleRow)
    // The title starts at the favicon's edge and the × sits over the speaker.
    #expect(card.titleLabel.alignmentRect(forFrame: card.titleLabel.frame).minX == 14)
    #expect(card.closeButton.frame.midX == card.muteButton.frame.midX)
    // Within half a point: a hosted Mac's 1x screen rounds the half away.
    #expect(abs(card.closeButton.frame.midY - 16.5) <= 0.5)
    // The title row rides the card's top edge, as in Arc: at rest it lies
    // over the controls, clear, and takes no clicks.
    card.isExpanded = false
    content.layoutSubtreeIfNeeded()
    #expect(abs(card.closeButton.frame.midY - 16.5) <= 0.5 && !card.showsTitleRow)
    let overMute = card.convert(NSPoint(x: card.muteButton.frame.midX, y: 16.5), to: content)
    #expect(card.hitTest(overMute) === card.muteButton)
    // In a wide card, as in Arc, previous and next stay 58 pt from play or
    // pause, and the favicon and the speaker 22 pt from the card's edges.
    for (width, centres) in [(276.0, [22.0, 80, 138, 196, 254]), (376, [22, 130, 188, 246, 354])] {
      let wide = self.card(for: playing)
      let holder = NSView(frame: NSRect(x: 0, y: 0, width: width, height: 33))
      holder.addSubview(constrained: wide)
      NSLayoutConstraint.activate([
        wide.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
        wide.widthAnchor.constraint(equalToConstant: width), wide.bottomAnchor.constraint(equalTo: holder.bottomAnchor),
      ])
      holder.layoutSubtreeIfNeeded()
      let found = wide.controls.map { $0.frame.midX }
      #expect(zip(found, centres).allSatisfy { abs($0 - $1) < 0.01 }, "at \(width): \(found)")
    }
    window.contentView = nil
  }

  /// A title wider than the card is cut short before the close button, which
  /// stays whole; a renamed tab shows its name.
  @Test func aLongTitleIsCutShortBeforeTheCloseButton() {
    browser.change(
      playing.with(
        title: "A title much longer than any card at the narrowest sidebar could ever show in one line",
        mediaPlayback: .playing))
    let card = card(for: playing)
    card.isExpanded = true
    card.frame = NSRect(x: 0, y: 0, width: 148, height: 66)
    card.layoutSubtreeIfNeeded()
    let title = card.titleLabel.alignmentRect(forFrame: card.titleLabel.frame)
    #expect(title.width > 0 && title.maxX <= card.closeButton.frame.minX - Metrics.MediaPlayer.titleGap)
    #expect(card.closeButton.frame.width == Metrics.MediaPlayer.buttonSize)
    browser.change(playing.with(name: .some("My radio"), mediaPlayback: .playing))
    card.layoutSubtreeIfNeeded()
    #expect(card.titleLabel.stringValue == "My radio")
  }

  /// `media-player`, "The card for assistive technology": the controls in
  /// order, each a button named by its tooltip, a dimmed one disabled, then
  /// the title and the close button, at rest too.
  @Test func voiceOverReadsTheControlsThenTheTitleAndClose() {
    browser.change(playing.with(mediaPlayback: .playing, mediaActions: [.nextTrack]))
    let card = card(for: playing)
    card.frame = NSRect(x: 0, y: 0, width: 199, height: 33)
    card.layoutSubtreeIfNeeded()
    var read: [String] = []
    for child in card.accessibilityChildren() ?? [] {
      let view = (child as? NSCell)?.controlView ?? child as? NSView
      if let button = view as? IconButton {
        #expect(button.accessibilityRole() == .button)
        read.append((button.accessibilityLabel() ?? "") + (button.isAccessibilityEnabled() ? "" : " (dimmed)"))
      } else if let label = view as? NSTextField {
        read.append(label.stringValue)
      }
    }
    #expect(
      read == [
        "Back to Tab", "Previous Track (dimmed)", "Pause", "Next Track", "Mute this tab", "A song", "Close Mini Player",
      ])
    #expect(card.accessibilityIdentifier() == "clair.mediaPlayer")
    #expect(
      (card.controls + [card.closeButton]).map { $0.accessibilityIdentifier() } == [
        "clair.mediaPlayer.tab", "clair.mediaPlayer.previous", "clair.mediaPlayer.playPause", "clair.mediaPlayer.next",
        "clair.mediaPlayer.mute", "clair.mediaPlayer.close",
      ])
  }

  /// The card follows its tab: after a change of the model and a layout
  /// pass, with nothing telling it.
  @Test func theCardFollowsItsTab() throws {
    let card = try #require(players.cards.first)
    #expect(card.playButton.help == "Pause")
    #expect(!card.previousButton.isEnabled && !card.nextButton.isEnabled)
    #expect(card.muteButton.help == "Mute this tab")
    #expect(card.titleLabel.stringValue == "A song")
    let favicon = NSImage(size: NSSize(width: 16, height: 16))
    browser.change(
      playing.with(
        title: "Another song", isMuted: true, favicon: .some(favicon), mediaPlayback: .paused,
        mediaActions: [.previousTrack, .nextTrack]))
    layOut()
    #expect(card.playButton.help == "Play")
    #expect(card.playButton.glyph == .symbol("play.fill", size: 15, weight: .semibold))
    #expect(card.previousButton.isEnabled && card.nextButton.isEnabled)
    #expect(card.muteButton.help == "Unmute this tab")
    #expect(card.muteButton.glyph == .symbol("speaker.slash.fill", size: 15, weight: .semibold))
    #expect(card.titleLabel.stringValue == "Another song")
    #expect(first(PageIconView.self, in: card.tabButton)?.icon == .favicon(favicon))
  }

  // MARK: The buttons

  /// Each click makes its one call, for its own card's tab.
  @Test func eachButtonActsOnItsOwnCardsTab() throws {
    let other = addPlaying(1)[0]
    browser.change(other.with(mediaActions: [.previousTrack, .nextTrack]))
    players.setFanned(true, animated: false)
    settle()
    let front = try #require(players.cards.first { $0.tabID == other.tabID })
    let behind = try #require(players.cards.first { $0.tabID == playing.tabID })
    let hostCalls = host.commands.count
    let browserCalls = browser.commands.count
    front.previousButton.performClick(nil)
    front.nextButton.performClick(nil)
    front.playButton.performClick(nil)
    behind.playButton.performClick(nil)
    behind.muteButton.performClick(nil)
    #expect(
      Array(host.commands[hostCalls...]) == [
        "previousMediaTrack \(other.tabID)", "nextMediaTrack \(other.tabID)", "pauseMedia \(other.tabID)",
        "pauseMedia \(playing.tabID)",
      ])
    #expect(Array(browser.commands[browserCalls...]) == ["mute \(playing.tabID)"])
    // Paused now: the same button resumes it.
    layOut()
    front.playButton.performClick(nil)
    #expect(host.commands.last == "playMedia \(other.tabID)")
  }

  /// A dimmed track button makes no call and takes no click.
  @Test func aDimmedButtonDoesNothing() throws {
    let card = try #require(players.cards.first)
    let calls = host.commands.count
    card.previousButton.performClick(nil)
    card.nextButton.performClick(nil)
    #expect(host.commands.count == calls)
    #expect(!card.nextButton.accessibilityPerformPress())
    let centre = NSPoint(x: card.nextButton.frame.midX, y: card.nextButton.frame.midY)
    #expect(card.hitTest(card.convert(centre, to: card.superview)) === card)
  }

  /// The favicon and the title go back to the tab, whose card then goes, and
  /// the close button dismisses the card without pausing.
  @Test func theFaviconAndTheTitleShowTheTabAndCloseDismissesTheCard() throws {
    let other = addPlaying(1)[0]
    players.setFanned(true, animated: false)
    settle()
    let calls = host.commands.count
    try #require(players.cards.first { $0.tabID == other.tabID }).closeButton.performClick(nil)
    settle()
    #expect(players.cards.map(\.tabID) == [playing.tabID])
    #expect(host.commands.count == calls)
    try #require(players.cards.first).tabButton.performClick(nil)
    settle()
    #expect(browser.commands.last == "show \(playing.tabID)")
    #expect(controller.model.activeTabID == playing.tabID)
    #expect(players.cards.isEmpty)

    // Left again, its title: only a press and a release on it count.
    browser.activate(tab: shown.tabID)
    players.setFanned(true, animated: false)
    settle { players.isFanned }
    let card = try #require(players.cards.first)
    let title = NSPoint(x: card.titleLabel.frame.midX, y: card.titleLabel.frame.midY)
    let gap = NSPoint(x: card.bounds.midX, y: card.bounds.maxY - 2)
    func send(_ type: NSEvent.EventType, at point: NSPoint) throws {
      let event = try #require(
        NSEvent.mouseEvent(
          with: type, location: card.convert(point, to: nil), modifierFlags: [], timestamp: 0,
          windowNumber: controller.browserWindow.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
      if type == .leftMouseDown { card.mouseDown(with: event) } else { card.mouseUp(with: event) }
    }
    #expect(card.hitTest(card.convert(title, to: card.superview)) === card)
    for (press, release) in [(title, gap), (gap, title), (gap, gap)] {
      try send(.leftMouseDown, at: press)
      try send(.leftMouseUp, at: release)
      #expect(controller.model.activeTabID == shown.tabID)
    }
    try send(.leftMouseDown, at: title)
    #expect(controller.model.activeTabID == shown.tabID)
    try send(.leftMouseUp, at: title)
    #expect(controller.model.activeTabID == playing.tabID)
  }

  // MARK: The stack

  /// None, one, two and nine cards, at rest and fanned, at the window's
  /// least size and the narrowest and widest sidebars, with and without the
  /// update pill and each update card.
  @Test(arguments: [
    (0, UpdateBanner.none), (1, .none), (1, .waiting(version: "9.9")), (2, .complete(version: "9.9")), (9, .none),
    (9, .waiting(version: "9.9")),
  ])
  func theSidebarLaysOutSoundlyWithCards(count: Int, shown: UpdateBanner) {
    if count == 0 {
      browser.activate(tab: playing.tabID)
    } else {
      addPlaying(count - 1)
    }
    banner.banner = shown
    settle()
    #expect(players.cards.count == count)
    for fanned in [false, true] {
      players.setFanned(fanned && count > 0, animated: false)
      if let card = first(WaitingCardView.self) {
        if fanned { card.region.takePointer() } else { card.region.losePointer() }
        card.region.hover.update()
      }
      for width in [SidebarState.widthRange.lowerBound, SidebarState.widthRange.upperBound] {
        controller.model.sidebar.width = width
        settle()
        expectSoundLayout(
          of: controller.rootViewController.view,
          sizes: [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)])
      }
    }
  }

  /// One card sits directly above the footer, 8 pt in from the sidebar's
  /// sides and 33 pt tall, and the list ends 8 pt above it.
  @Test func oneCardSitsAboveTheFooter() throws {
    let card = try #require(players.cards.first)
    let footer = try #require(first(SidebarFooterView.self))
    let pager = try #require(first(SpacePagerView.self))
    let cardFrame = frame(card)
    #expect(cardFrame.maxY == frame(footer).minY)
    #expect(cardFrame.minX == 8 && cardFrame.maxX == sidebar.bounds.width - 8)
    #expect(cardFrame.height == 33)
    #expect(frame(pager).maxY == cardFrame.minY - 8)
    #expect(!card.isExpanded)
    // At the widest sidebar the card still spans it, with previous and next
    // 58 pt from pause in its middle. (It once stayed 276 pt wide there.)
    controller.model.sidebar.width = SidebarState.widthRange.upperBound
    browser.window.setContentSize(NSSize(width: 1400, height: 800))
    settle()
    let wide = frame(card)
    #expect(wide.minX == 8 && wide.maxX == sidebar.bounds.width - 8 && wide.width > 400)
    #expect(card.playButton.frame.midX - card.previousButton.frame.midX == 58)
    #expect(card.muteButton.frame.midX == card.bounds.width - 22)
  }

  /// "Several players": at rest the newest card, with 7 pt of the next one
  /// behind its top, 4 pt narrower on each side; under the pointer, one
  /// card per tab with its title, 5 pt apart, the newest at the bottom. Of
  /// four at rest, one more shows behind those.
  @Test func twoCardsStackAndFanOut() throws {
    let newest = addPlaying(1)[0]
    let footer = try #require(first(SidebarFooterView.self))
    let pager = try #require(first(SpacePagerView.self))
    #expect(players.cards.map(\.tabID) == [newest.tabID, playing.tabID])
    var front = frame(players.cards[0])
    var behind = frame(players.cards[1])
    #expect(front.maxY == frame(footer).minY && front.height == 33)
    #expect(behind.minY == front.minY - 7)
    #expect(behind.minX == front.minX + 4 && behind.maxX == front.maxX - 4)
    #expect(players.cards[1].isBehind && players.cards[1].hitTest(NSPoint(x: behind.midX, y: 2)) == nil)
    #expect(frame(pager).maxY == behind.minY - 8)

    players.area.takePointer()
    players.area.hover.update()
    settle()
    #expect(players.isFanned)
    front = frame(players.cards[0])
    behind = frame(players.cards[1])
    #expect(front.maxY == frame(footer).minY && front.height == 66)
    #expect(behind.maxY == front.minY - 5 && behind.height == 66)
    #expect(behind.minX == front.minX && behind.width == front.width)
    #expect(players.cards.allSatisfy { $0.isExpanded && !$0.isBehind && $0.alphaValue == 1 })
    #expect(frame(pager).maxY == behind.minY - 8)

    players.area.losePointer()
    players.area.hover.update()
    settle()
    #expect(!players.isFanned)
    #expect(frame(players.cards[0]).height == 33)

    addPlaying(2)
    front = frame(players.cards[0])
    let third = frame(players.cards[2])
    #expect(third.minY == front.minY - 14 && third.minX == front.minX + 8)
    #expect(players.cards.map(\.alphaValue) == [1, 1, 1, 0])
    #expect(frame(pager).maxY == third.minY - 8)
  }

  /// "More cards than fit": the fan shows the newest cards the sidebar has
  /// room for, the list keeps its least height, and no card leaves the
  /// sidebar.
  @Test func aFanTooTallShowsTheNewestCardsThatFit() throws {
    addPlaying(8)
    browser.window.setContentSize(NSSize(width: 900, height: 420))
    settle()
    players.setFanned(true, animated: false)
    settle()
    let showing = players.cards.filter { $0.alphaValue == 1 }
    #expect(showing.count >= 1 && showing.count < 9)
    #expect(showing.map(\.tabID) == Array(players.cards.prefix(showing.count)).map(\.tabID))
    let top = try #require(showing.last)
    #expect(frame(top).minY >= 0)
    let pager = try #require(first(SpacePagerView.self))
    #expect(frame(pager).maxY == frame(top).minY - 8)
    #expect(players.cards.dropFirst(showing.count).allSatisfy { $0.isBehind })
  }

  /// The stack follows the window's cards, with nothing telling it. Out of
  /// sight, each comes and goes at once.
  @Test func theStackFollowsTheCards() {
    #expect(players.cards.map(\.tabID) == [playing.tabID])
    #expect(players.frame.height == 41)
    let other = browser.addTab(title: "Other", activate: false)
    browser.change(other.with(mediaPlayback: .playing))
    settle()
    #expect(players.cards.map(\.tabID) == [other.tabID, playing.tabID])
    #expect(players.frame.height == 48)
    browser.closeTabNow(other.tabID)
    browser.activate(tab: playing.tabID)
    settle()
    #expect(players.cards.isEmpty)
    #expect(players.frame.height == 0)
    #expect(!players.subviews.contains { $0 is MediaPlayerCardView })
  }

  // MARK: Above the update banner

  /// The card sits 8 pt above the pill. When the pill opens, the card has
  /// its higher place in the same layout pass, while the update card still
  /// grows; and it comes back down once that has closed.
  @Test func theCardsJumpAsTheUpdateCardOpens() throws {
    sidebar.reducesMotion = { false }
    // Before the window shows, so that the pill comes in at once, and the
    // pointer goes to it where it rests.
    banner.banner = .waiting(version: "9.9")
    settle()
    // On the screen: a display link grows the update card.
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    let bannerView = try #require(first(UpdateBannerView.self))
    bannerView.reducesMotion = { false }
    let waiting = try #require(bannerView.shownCard as? WaitingCardView)
    let footer = try #require(first(SidebarFooterView.self))
    let card = try #require(players.cards.first)
    let pill = UpdateBannerView.pillHeight
    #expect(frame(card).maxY == frame(footer).minY - 8 - pill - 8)

    waiting.region.takePointer()
    waiting.region.hover.update()
    layOut()
    #expect(waiting.isOpen)
    // The update card has only begun to grow.
    #expect(waiting.shownHeight < WaitingCardView.openHeight)
    #expect(frame(card).maxY == frame(footer).minY - 8 - WaitingCardView.openHeight - 8)

    // Once some of the open card is drawn, the pointer leaves.
    let deadline = Date.now + 5
    while waiting.shownHeight == pill, Date.now < deadline { RunLoop.main.run(until: .now + 0.02) }
    layOut()
    #expect(waiting.shownHeight > pill)
    waiting.region.losePointer()
    waiting.region.hover.update()
    layOut()
    // Still up while the update card closes under it.
    #expect(frame(card).maxY == frame(footer).minY - 8 - WaitingCardView.openHeight - 8)
    let closed = Date.now + 5
    while waiting.shownHeight > pill, Date.now < closed { RunLoop.main.run(until: .now + 0.02) }
    layOut()
    #expect(frame(card).maxY == frame(footer).minY - 8 - pill - 8)
  }

  // MARK: The room above and the line

  /// With no player, the list ends 8 pt above the pill, the open waiting
  /// card and the complete card.
  @Test(arguments: [UpdateBanner.waiting(version: "9.9"), .complete(version: "9.9")], [false, true])
  func theListEndsEightPointsAboveTheBanner(shown: UpdateBanner, open: Bool) throws {
    browser.activate(tab: playing.tabID)
    banner.banner = shown
    settle()
    let bannerView = try #require(first(UpdateBannerView.self))
    if let waiting = bannerView.shownCard as? WaitingCardView {
      if open { waiting.region.takePointer() } else { waiting.region.losePointer() }
      waiting.region.hover.update()
      settle()
      #expect(waiting.isOpen == open)
    }
    let card = try #require(bannerView.shownCard as? any UpdateBannerCard)
    let footer = try #require(first(SidebarFooterView.self))
    let pager = try #require(first(SpacePagerView.self))
    let cardTop = frame(footer).minY - 8 - card.shownHeight
    #expect(frame(pager).maxY == cardTop - 8)
  }

  // MARK: The notes on a card

  /// "Music notes on a music site's card": while its tab plays, at rest;
  /// none while it's paused, under the pointer, or for another site. The
  /// stack follows the tab with nothing telling it.
  @Test func aMusicSitesCardShowsTheNotesWhileItPlaysAtRest() {
    sidebar.reducesMotion = { false }
    // The front card is a site that isn't a music site.
    #expect(players.notes.isHidden && !players.notes.isAnimating)
    let music = browser.addTab(title: "Music", url: "https://music.youtube.com/watch", activate: false)
    browser.change(music.with(mediaPlayback: .playing))
    settle()
    #expect(players.cards.first?.tabID == music.tabID)
    #expect(!players.notes.isHidden && players.notes.isAnimating)
    // Behind the front card and over the one behind it, above the favicon.
    let front = players.cards[0]
    #expect(players.notes.frame.midX == front.frame.minX + Metrics.MediaPlayer.controlInset)
    #expect(players.notes.frame.maxY == front.frame.minY + MusicNotesView.hiddenBelow)
    let order = players.subviews
    #expect(order.firstIndex(of: players.notes)! < order.firstIndex(of: front)!)
    #expect(order.firstIndex(of: players.notes)! > order.firstIndex(of: players.cards[1])!)

    players.setFanned(true, animated: false)
    layOut()
    #expect(players.notes.isHidden && !players.notes.isAnimating)
    players.setFanned(false, animated: false)
    layOut()
    #expect(!players.notes.isHidden && players.notes.isAnimating)

    // Behind a newer card of another site, they rise from its own edge.
    let newer = browser.addTab(title: "Newer", url: "https://radio2.example/", activate: false)
    browser.change(newer.with(mediaPlayback: .playing))
    settle()
    #expect(players.cards.map(\.tabID).prefix(2) == [newer.tabID, music.tabID])
    #expect(!players.notes.isHidden)
    #expect(players.notes.frame.maxY == players.cards[1].frame.minY + MusicNotesView.hiddenBelow)
    browser.closeTabNow(newer.tabID)
    settle()

    browser.change(music.with(mediaPlayback: .paused))
    layOut()
    layOut()
    #expect(players.notes.isHidden && !players.notes.isAnimating)
    // Playing again, after its page left for a site that isn't a music site.
    browser.change(music.with(url: "https://www.youtube.com/watch", mediaPlayback: .playing))
    layOut()
    layOut()
    #expect(players.notes.isHidden && !players.notes.isAnimating)
  }

  // MARK: Motion

  /// Bug: the pointer entering the sidebar over the cards showed the URL
  /// field's buttons and fanned the cards out at once, and the fan's animation
  /// took the buttons' places with it: they slid in from the field's start.
  @Test func theURLFieldsButtonsDontMoveWithTheFan() throws {
    sidebar.reducesMotion = { false }
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    controller.model.isWindowKey = true
    settle()
    let top = try #require(first(SidebarTopView.self))
    let copy = try #require(first(CopyURLButton.self, in: top))
    #expect(copy.isHidden)
    top.isSidebarHovered = true
    players.setFanned(true, animated: true)
    #expect(!copy.isHidden && copy.frame.minX > 0)
    let keys = copy.layer?.animationKeys() ?? []
    #expect(!keys.contains { $0.hasPrefix("position") || $0.hasPrefix("bounds") }, "\(keys)")
    #expect(players.cards[0].layer?.animationKeys()?.isEmpty == false || players.layer?.animationKeys()?.isEmpty == false)
  }

  /// In a window on screen, a card fades in and out and the fan opens; with
  /// Reduce Motion each is in place at once.
  @Test(arguments: [false, true])
  func theCardsAnimateUnlessMotionIsReduced(reduced: Bool) throws {
    func opacity(_ card: MediaPlayerCardView) -> CAAnimation? { card.layer?.animation(forKey: "opacity") }
    sidebar.reducesMotion = { reduced }
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    settle()
    let duration = MediaPlayerStackView.openDuration
    MediaPlayerStackView.openDuration = 5
    defer { MediaPlayerStackView.openDuration = duration }
    addPlaying(2)
    let coming = players.cards[0]
    #expect(coming.alphaValue == 1 && opacity(coming)?.duration == (reduced ? nil : 5))
    browser.closeTabNow(coming.tabID)
    settle()
    // One that goes takes no clicks as it fades, over the one in its place.
    #expect(coming.superview === (reduced ? nil : players))
    if !reduced {
      #expect(coming.isLeaving && coming.hitTest(NSPoint(x: coming.frame.midX, y: coming.frame.midY)) == nil)
      #expect(players.subviews.last === coming)
      let deadline = Date.now + 5
      while coming.superview != nil, Date.now < deadline { RunLoop.main.run(until: .now + 0.02) }
      #expect(coming.superview == nil)
    }

    players.area.takePointer()
    players.area.hover.update()
    #expect(players.isFanned)
    layOut()
    let behind = players.cards[1]
    let durations = (behind.layer?.animationKeys() ?? []).compactMap { behind.layer?.animation(forKey: $0)?.duration }
    if reduced {
      #expect(durations.isEmpty)
    } else {
      #expect(!durations.isEmpty && durations.allSatisfy { $0 == 5 })
    }
    // Its frame is the final one either way; only what's drawn moves.
    #expect(behind.frame.height == 66)
    // The title row fades on its own time.
    let fade = behind.subviews.compactMap { $0.layer?.animation(forKey: "opacity") as? CABasicAnimation }
      .first { $0.duration == Metrics.MediaPlayer.titleFadeInDuration }
    #expect((fade == nil) == reduced)
  }
}
