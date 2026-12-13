// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The footer's views in a window, with the window's model, laid out by
/// constraints as the sidebar lays it out (sidebar spec, "Sidebar footer";
/// adopt-idiomatic-appkit-window D7).
@MainActor
@Suite(.serialized)
struct SidebarFooterTests {
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "SidebarFooterTests")
  private let window: NSWindow
  private let footer: SidebarFooterView
  private let width: NSLayoutConstraint

  init() {
    footer = SidebarFooterView(model: w.model, actions: w.controller)
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    let content = NSView()
    window.contentView = content
    content.addSubview(constrained: footer)
    // As the sidebar places it: across its bottom, as wide as the sidebar.
    width = footer.widthAnchor.constraint(equalToConstant: SidebarState.defaultWidth)
    NSLayoutConstraint.activate([
      footer.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      footer.bottomAnchor.constraint(equalTo: content.bottomAnchor), width,
    ])
    Self.windows.append(window)
    settle()
  }

  /// A turn for the model, then a layout pass, with nothing telling the
  /// footer what changed.
  private func settle() {
    RunLoop.main.run(until: .now + 0.05)
    window.layoutIfNeeded()
  }

  private func view(_ identifier: String) -> NSView? {
    func find(in view: NSView) -> NSView? {
      if view.accessibilityIdentifier() == identifier { return view }
      for child in view.subviews { if let found = find(in: child) { return found } }
      return nil
    }
    return find(in: footer)
  }

  /// Where `identifier`'s view is, in the footer's coordinates.
  private func frame(_ identifier: String) throws -> NSRect {
    let view = try #require(self.view(identifier))
    return view.convert(view.bounds, to: footer)
  }

  private var downloads: NSRect { get throws { try frame("clair.downloads") } }
  private var plus: NSRect { get throws { try frame("clair.footerNew") } }
  private var switcher: NSRect { get throws { try frame("clair.spaceSwitcher") } }

  private func setWidth(_ points: CGFloat) {
    width.constant = points
    settle()
  }

  // MARK: Order, alignment and visibility

  @Test func theFooterIsABandAcrossTheSidebar() {
    #expect(footer.frame.height == Metrics.Footer.height)
    #expect(footer.frame.width == SidebarState.defaultWidth)
  }

  @Test func oneSpaceHasNoSwitcher() throws {
    #expect(view("clair.spaceSwitcher")?.isHidden ?? true)
    // The downloads button leading and the plus trailing, as far in from
    // each side, both centred on the band.
    #expect(try downloads.minX == Metrics.Footer.inset)
    #expect(try footer.bounds.maxX - plus.maxX == Metrics.Footer.inset)
    #expect(try downloads.size == NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
    #expect(try plus.size == downloads.size)
    #expect(try downloads.midY == footer.bounds.midY)
    #expect(try plus.midY == footer.bounds.midY)
  }

  @Test func eachSpaceHasAnItemBetweenTheButtons() throws {
    w.host.addSpaces("Work")
    settle()
    let strip = try switcher
    #expect(!(try #require(view("clair.spaceSwitcher"))).isHidden)
    // In the middle, between the buttons, at its items' full width.
    #expect(try downloads.maxX < strip.minX && strip.maxX < plus.minX)
    #expect(try nearly(strip.midX, (downloads.maxX + plus.minX) / 2, in: footer))
    // Two 36 pt items, overlapping by 2 pt.
    #expect(strip.width == 2 * SpaceSwitcherView.itemWidth + SpaceSwitcherView.spacing)
    #expect(nearly(strip.midY, footer.bounds.midY, in: footer))
    let first = try #require(view("clair.space.1"))
    let second = try #require(view("clair.space.2"))
    #expect(first.frame.width == SpaceSwitcherView.itemWidth)
    #expect(first.frame.minX < second.frame.minX)
    #expect(first.isAccessibilitySelected())
    #expect(!second.isAccessibilitySelected())
    #expect(second.accessibilityLabel() == "Work")
  }

  /// Too many Spaces for the room: the items narrow, and the strip fills the
  /// room, 1 pt clear of the downloads button and up to the plus, as Arc's.
  @Test func theStripNarrowsBetweenTheButtons() throws {
    w.host.addSpaces("Work", "Travel")
    setWidth(180)
    let strip = try switcher
    #expect(try strip.minX - downloads.maxX == Metrics.Footer.switcherLeadingGap)
    #expect(try plus.minX - strip.maxX == Metrics.Footer.switcherTrailingGap)
    #expect(try footer.bounds.maxX - plus.maxX == Metrics.Footer.inset)
    #expect(strip.width < 3 * SpaceSwitcherView.itemWidth + 2 * SpaceSwitcherView.spacing)
    // Evenly spaced, each as wide as the others within the backing pixel
    // their edges are rounded to, inside the strip.
    try expectEvenlySpaced(items(3), in: strip)
  }

  /// The items alike and evenly spaced, each overlapping the next by the
  /// strip's spacing, within one backing pixel, and none outside the strip
  /// or the footer. The current Space's item, at `current`, may be wider.
  private func expectEvenlySpaced(
    _ items: [NSRect], in strip: NSRect, current: Int? = nil, sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    let others = items.enumerated().filter { $0.offset != current }.map(\.element)
    let first = try #require(others.first, sourceLocation: sourceLocation)
    for (index, item) in items.enumerated() {
      if index == current {
        #expect(item.width >= first.width, "\(items)", sourceLocation: sourceLocation)
      } else {
        #expect(nearly(item.width, first.width, in: footer), "\(items)", sourceLocation: sourceLocation)
      }
      #expect(item.minX >= strip.minX && item.maxX <= strip.maxX, "\(items) in \(strip)", sourceLocation: sourceLocation)
      #expect(item.maxX <= footer.bounds.maxX, sourceLocation: sourceLocation)
    }
    for (item, next) in zip(items, items.dropFirst()) {
      #expect(
        nearly(next.minX - item.maxX, SpaceSwitcherView.spacing, in: footer), "\(items)", sourceLocation: sourceLocation)
    }
  }

  /// The items' frames, left to right.
  private func items(_ count: Int) throws -> [NSRect] {
    try (1...count).map { try frame("clair.space.\($0)") }
  }

  /// Nine Spaces fit between the buttons in the narrowest sidebar, their
  /// items narrowed alike, none narrower than its least, and the current
  /// Space's, the first, at a compact strip's width. In the narrowest the
  /// plus moves a few points towards the edge to make room.
  @Test(arguments: [164, 180] as [CGFloat])
  func nineSpacesFitBetweenTheButtons(width: CGFloat) throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    setWidth(width)
    let strip = try switcher
    #expect(try strip.minX - downloads.maxX >= Metrics.Footer.switcherLeadingGap)
    #expect(try plus.minX - strip.maxX >= Metrics.Footer.switcherTrailingGap)
    let items = try items(9)
    try expectEvenlySpaced(items, in: strip, current: 0)
    // The plus stays inside the sidebar.
    #expect(try plus.maxX <= footer.bounds.maxX)
    #expect(items[0].width == SpaceSwitcherView.compactItemWidth)
    #expect(items[1].width >= SpaceSwitcherView.minimumItemWidth)
    #expect(items[1].width < SpaceSwitcherView.compactItemWidth)
    #expect(zip(items, items.dropFirst()).allSatisfy { $0.minX < $1.minX })
  }

  private var itemViews: [SpaceSwitcherItemView] {
    func find(in view: NSView) -> [SpaceSwitcherItemView] {
      ((view as? SpaceSwitcherItemView).map { [$0] } ?? []) + view.subviews.flatMap(find)
    }
    return find(in: footer).filter { $0.item != nil }.sorted { $0.frame.minX < $1.frame.minX }
  }

  /// As in Arc, nine Spaces' items turn compact once they narrow to 24 pt,
  /// at a 281 pt sidebar, and not in a wider one: the others then show a
  /// small dot, and the current one keeps its 24 pt.
  @Test(arguments: [(164, true), (228, true), (281, true), (284, false), (400, false)] as [(CGFloat, Bool)])
  func nineSpacesTurnCompactInANarrowSidebar(width: CGFloat, compact: Bool) throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    setWidth(width)
    let views = itemViews
    #expect(views.count == 9)
    #expect(!views[0].isCompact)
    #expect(views.dropFirst().allSatisfy { $0.isCompact == compact })
    #expect(views[0].frame.width >= SpaceSwitcherView.compactItemWidth)
    if !compact { #expect(views.allSatisfy { nearly($0.frame.width, views[0].frame.width, in: footer) }) }
  }

  /// The strip is compact from its room, not from its items' rounded
  /// frames: nine Spaces in a 281 pt sidebar's 200 pt are 24 pt each, and
  /// in a 284 pt sidebar's 203 pt 24.3 pt, which a 1x display rounds to 24.
  @Test func compactnessComesFromTheRoom() {
    #expect(SpaceSwitcherView.isCompact(stripWidth: 200, items: 9))
    #expect(!SpaceSwitcherView.isCompact(stripWidth: 203, items: 9))
    #expect(SpaceSwitcherView.isCompact(stripWidth: 112, items: 5))
    #expect(!SpaceSwitcherView.isCompact(stripWidth: 114, items: 5))
    #expect(!SpaceSwitcherView.isCompact(stripWidth: 0, items: 0))
  }

  /// Three Spaces never turn compact, even in the narrowest sidebar.
  @Test func threeSpacesStayWhole() throws {
    w.host.addSpaces("2", "3")
    setWidth(SidebarState.widthRange.lowerBound)
    #expect(itemViews.allSatisfy { !$0.isCompact })
  }

  /// Showing another Space in a compact strip: its item widens to 24 pt and
  /// shows itself whole, and the one it leaves narrows to a dot, after a
  /// layout pass, with nothing telling the switcher.
  @Test func anotherSpaceShownInACompactStripTakesTheWideItem() throws {
    let ids = w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    setWidth(SidebarState.defaultWidth)
    w.controller.showSpace(ids[3])
    settle()
    let views = itemViews
    #expect(views[4].item?.isCurrent == true)
    #expect(!views[4].isCompact)
    #expect(views[4].frame.width == SpaceSwitcherView.compactItemWidth)
    #expect(views[0].isCompact)
    #expect(views[0].frame.width < SpaceSwitcherView.compactItemWidth)
  }

  /// More than fit at their narrowest: the plus button goes out past the
  /// sidebar's edge, rather than an item narrowing further.
  @Test func moreThanFitPushThePlusOut() throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9", "10", "11")
    setWidth(SidebarState.widthRange.lowerBound)
    let strip = try switcher
    #expect(try items(11).dropFirst().allSatisfy { nearly($0.width, SpaceSwitcherView.minimumItemWidth, in: footer) })
    #expect(try strip.minX - downloads.maxX == Metrics.Footer.switcherLeadingGap)
    #expect(try plus.minX - strip.maxX == Metrics.Footer.switcherTrailingGap)
    #expect(try plus.maxX > footer.bounds.maxX - Metrics.Footer.inset)
    #expect(footer.frame.width == SidebarState.widthRange.lowerBound)
  }

  /// The New Space form's dot after the items keeps its 36 pt, also where
  /// the items narrow.
  @Test(arguments: [228, 164] as [CGFloat])
  func theNewSpaceDotKeepsItsWidth(width: CGFloat) throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7")
    setWidth(width)
    w.model.newSpaceForm = NewSpaceFormState()
    settle()
    let dot = try frame("clair.space.new")
    #expect(dot.width == SpaceSwitcherView.itemWidth)
    #expect(try dot.minX > items(7).last!.minX)
  }

  /// The New Space form hides the buttons, which keep their places, and
  /// shows a dot after the Spaces.
  @Test func theNewSpaceFormHidesTheButtons() throws {
    let before = try plus
    w.model.newSpaceForm = NewSpaceFormState()
    settle()
    #expect(view("clair.downloads")?.isHidden == true)
    #expect(view("clair.footerNew")?.isHidden == true)
    #expect(view("clair.spaceSwitcher")?.isHidden == false)
    #expect(view("clair.space.new") != nil)
    #expect(try plus == before)
  }

  /// VoiceOver reads the downloads button, the switcher and the plus, in
  /// that order.
  @Test func theControlsReadInOrder() throws {
    w.host.addSpaces("Work")
    settle()
    func elements(_ element: Any) -> [String] {
      guard let view = element as? NSView else { return [] }
      let identifier = view.accessibilityIdentifier()
      let mine = identifier.hasPrefix("clair.") && view.isAccessibilityElement() ? [identifier] : []
      return mine + (view.accessibilityChildren() ?? []).flatMap(elements)
    }
    #expect(elements(footer) == ["clair.downloads", "clair.spaceSwitcher", "clair.space.1", "clair.space.2", "clair.footerNew"])
  }

  /// With one Space, three and nine, at both sidebar limits.
  @Test(arguments: [1, 3, 9])
  func theLayoutIsSoundAtEachSidebarWidth(spaces: Int) {
    if spaces > 1 { _ = w.host.addSpaces(Array((2...spaces).map(String.init))) }
    settle()
    width.isActive = false
    footer.removeFromSuperview()
    let sizes = [SidebarState.widthRange.lowerBound, SidebarState.widthRange.upperBound].map {
      NSSize(width: $0, height: Metrics.Footer.height)
    }
    expectSoundLayout(of: footer, sizes: sizes)
  }

  // MARK: Following the model

  @Test func theDownloadsButtonReadsItsProgressAndTheUnseenDownloads() throws {
    let button = try #require(view("clair.downloads"))
    #expect(button.accessibilityValue() as? String == "")
    w.browser.setDownloads(
      [FakeDownload(id: "a", fileName: "a.txt", received: 50, total: 100)],
      progress: DownloadProgress(count: 1, isIndeterminate: false, fraction: 0.5))
    settle()
    #expect(button.accessibilityValue() as? String == 0.5.formatted(.percent))
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", state: .complete, received: 100, total: 100)])
    settle()
    #expect(button.accessibilityValue() as? String == "New")
  }

  @Test func theDownloadsButtonOpensTheList() throws {
    let button = try #require(view("clair.downloads") as? IconButton)
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    button.onClick()
    settle()
    #expect(w.model.isDownloadsListOpen)
    #expect(footer.popover?.isShown == true)
    // A click while it's open goes to the popover, which closes.
    #expect(button.ignoresClicks)
    footer.popover?.performClose(nil)
    // After the popover's closing animation.
    RunLoop.main.run(until: .now + 0.8)
    settle()
    #expect(!w.model.isDownloadsListOpen)
    #expect(footer.popover == nil)
    #expect(!button.ignoresClicks)
  }

  /// The line shows while the list scrolls, and goes while the update
  /// banner shows its own.
  @Test func theLineFollowsTheListAndTheBanner() {
    let line = footer.layer?.sublayers?.first
    #expect(line?.isHidden ?? false)
    w.model.tabListOverflows = true
    settle()
    #expect(line?.isHidden == false)
    w.model.updateBanner.banner = .complete(version: "1.2.3")
    settle()
    #expect(line?.isHidden == true)
    w.model.updateBanner.banner = .none
    settle()
    #expect(line?.isHidden == false)
  }

  @Test func theButtonsDimWhileTheWindowIsntKey() throws {
    let button = try #require(view("clair.footerNew") as? IconButton)
    w.model.isWindowKey = true
    settle()
    #expect(button.isWindowKey)
    w.model.isWindowKey = false
    settle()
    #expect(!button.isWindowKey)
  }

  /// The downloads button's frame, which Chromium's bubbles may hang from,
  /// as it's laid out when asked.
  @Test func answersTheDownloadsButtonsFrame() throws {
    let other = SidebarFooterView(model: w.model, actions: w.controller)
    other.frame = NSRect(x: 0, y: 0, width: 300, height: Metrics.Footer.height)
    window.contentView?.addSubview(other)
    settle()
    let button = try #require(other.subviews.lazy.compactMap { $0.firstSubview(identifier: "clair.downloads") }.first)
    let frames = other.controlFrames()
    #expect(frames[.downloads] == button.convert(button.bounds, to: other))
    #expect(frames[.downloads]?.minX == Metrics.Footer.inset)
  }
}

extension NSView {
  /// The first view inside this one with the accessibility identifier.
  fileprivate func firstSubview(identifier: String) -> NSView? {
    if accessibilityIdentifier() == identifier { return self }
    return subviews.lazy.compactMap { $0.firstSubview(identifier: identifier) }.first
  }
}

/// The update banner's view (add-update-banners D4).
@MainActor
@Suite(.serialized)
struct UpdateBannerViewTests {
  private let banner = UpdateBannerView(actions: nil)
  /// The banner's superview, flipped as the sidebar is, whose coordinates
  /// `hitTest` takes.
  private let sidebar = Flipped()

  init() {
    sidebar.frame = NSRect(x: 0, y: 0, width: 228, height: UpdateBannerView.height)
    banner.frame = sidebar.bounds
    sidebar.addSubview(banner)
    banner.layoutSubtreeIfNeeded()
  }

  private final class Flipped: NSView {
    override var isFlipped: Bool { true }
  }

  private func identifiers() -> [String] {
    banner.subviews.map { $0.accessibilityIdentifier() }
  }

  @Test func eachBannerHasItsCard() {
    banner.show(.waiting(version: "1.2.3"))
    #expect(identifiers() == ["clair.updateBanner"])
    banner.show(.complete(version: "1.2.3"))
    #expect(identifiers() == ["clair.updateComplete"])
    banner.show(.none)
    #expect(identifiers().isEmpty)
  }

  /// The card sits on the slot's pill, 8 pt in from each side and above the
  /// bottom, and the room above it is the list's.
  @Test func onlyTheCardTakesClicks() throws {
    banner.show(.waiting(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    let pill = CGPoint(x: 114, y: UpdateBannerView.height - 8 - 12)
    #expect(banner.hitTest(pill) != nil)
    #expect(banner.hitTest(CGPoint(x: 114, y: 10)) == nil)
    #expect(banner.hitTest(CGPoint(x: 114, y: UpdateBannerView.height - 4)) == nil)
    #expect(banner.hitTest(CGPoint(x: 4, y: UpdateBannerView.height - 8 - 12)) == nil)
  }

  /// A banner laid out before it has a width lays its cards out without room
  /// for their text.
  @Test func aBannerWithoutAWidthLaysOut() {
    banner.frame.size.width = 0
    banner.show(.waiting(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    #expect(banner.subviews.first?.frame.width == 0)
    banner.show(.complete(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    #expect(identifiers() == ["clair.updateComplete"])
    #expect(banner.subviews.first?.frame.width == 0)
    // No view in the card gets a negative width either.
    func views(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(views) }
    #expect(views(banner).allSatisfy { $0.frame.width >= 0 })
  }

  @Test func theCompleteCardHasWhatsNewOnlyForAReleasedVersion() throws {
    banner.show(.complete(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    let card = try #require(banner.subviews.first)
    #expect(card.frame.height == 59)
    banner.show(.complete(version: "dev"))
    banner.layoutSubtreeIfNeeded()
    #expect(card.frame.height == 24)
    #expect(card.frame.maxY == UpdateBannerView.height - UpdateBannerView.inset)
  }

  /// The cards stand on the slot's pill, 8 pt in from each side, as wide as
  /// the sidebar leaves them.
  @Test(arguments: [164, 228, 500] as [CGFloat])
  func theCardsStandOnTheSlot(width: CGFloat) throws {
    sidebar.frame.size.width = width
    banner.frame = sidebar.bounds
    for shown in [UpdateBanner.waiting(version: "1.2.3"), .complete(version: "1.2.3")] {
      banner.show(shown)
      banner.layoutSubtreeIfNeeded()
      let card = try #require(banner.shownCard)
      #expect(card.frame.minX == UpdateBannerView.inset)
      #expect(card.frame.maxX == width - UpdateBannerView.inset)
      #expect(card.frame.maxY == UpdateBannerView.height - UpdateBannerView.inset)
    }
  }

  /// In the narrowest sidebar the pill is 148 pt wide: its title shrinks to
  /// 85% and is then cut short with an ellipsis, inside its room, rather
  /// than clipped by the card; in the default sidebar it's whole.
  @Test func theTitleIsCutWithAnEllipsisInTheNarrowestSidebar() throws {
    sidebar.frame.size.width = SidebarState.widthRange.lowerBound
    banner.frame = sidebar.bounds
    banner.show(.waiting(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    let card = try #require(banner.shownCard as? WaitingCardView)
    #expect(card.frame.width == 148)
    let title = card.titleText
    #expect(title.stringValue == WaitingCardView.title)
    #expect(title.lineBreakMode == .byTruncatingTail)
    #expect(abs((title.font?.pointSize ?? 0) - 13 * 0.85) < 0.01)
    // Its text, the label's alignment rectangle, is inside its room.
    let text = title.alignmentRect(forFrame: title.frame)
    #expect(text.minX >= WaitingCardView.titleInset)
    #expect(text.maxX <= card.bounds.width - WaitingCardView.titleInset)
    // Narrower than its text, so cut short.
    #expect(title.frame.width < title.intrinsicContentSize.width)
    #expect(text.width > 0)
    // On the pill, in the card's bottom row.
    #expect(nearly(title.frame.midY, card.bounds.height - UpdateBannerView.pillHeight / 2, in: card))

    sidebar.frame.size.width = SidebarState.defaultWidth
    banner.frame = sidebar.bounds
    banner.layoutSubtreeIfNeeded()
    banner.layoutSubtreeIfNeeded()
    #expect(title.frame.width >= title.intrinsicContentSize.width)
    #expect(nearly(title.frame.midX, card.bounds.midX, in: card))
  }

  /// "Update Complete!" keeps clear of its ×, and is cut short before it.
  @Test func theCompleteTitleKeepsClearOfItsCloseButton() throws {
    sidebar.frame.size.width = SidebarState.widthRange.lowerBound
    banner.frame = sidebar.bounds
    banner.show(.complete(version: "1.2.3"))
    banner.layoutSubtreeIfNeeded()
    let card = try #require(banner.shownCard as? CompleteCardView)
    let close = try #require(card.subviews.first { $0.accessibilityIdentifier() == "clair.updateComplete.close" })
    #expect(card.titleText.alignmentRect(forFrame: card.titleText.frame).maxX <= close.frame.minX)
    #expect(close.frame.maxX == card.bounds.width - 2)
  }
}

/// The banner's cards laid out by constraints, in a window, at the
/// narrowest and the widest sidebar (adopt-idiomatic-appkit-window D12).
@MainActor
@Suite(.serialized)
struct UpdateBannerLayoutTests {
  private static let sizes = [
    NSSize(width: SidebarState.widthRange.lowerBound, height: UpdateBannerView.height),
    NSSize(width: SidebarState.widthRange.upperBound, height: UpdateBannerView.height),
  ]

  /// A banner showing `shown`, with the Reduce Motion the test gives.
  private func banner(_ shown: UpdateBanner, reducesMotion: Bool = false) -> UpdateBannerView {
    let banner = UpdateBannerView(actions: nil)
    banner.reducesMotion = { reducesMotion }
    banner.show(shown)
    return banner
  }

  @Test func theClosedPill() {
    expectSoundLayout(of: banner(.waiting(version: "1.2.3")), sizes: Self.sizes)
  }

  @Test func theCompleteCardWithWhatsNew() {
    expectSoundLayout(of: banner(.complete(version: "1.2.3")), sizes: Self.sizes)
  }

  @Test func theCompleteCardWithoutWhatsNew() {
    expectSoundLayout(of: banner(.complete(version: "dev")), sizes: Self.sizes)
  }

  /// The pointer resting on the pill opens the card, as the hover does, and
  /// it lays out soundly open, with and without Reduce Motion; its Restart
  /// and Update shows then. In a window out of sight it opens and closes at
  /// once, as nothing draws the frames that would end it.
  @Test(arguments: [false, true])
  func theOpenCard(reducesMotion: Bool) async throws {
    let banner = banner(.waiting(version: "1.2.3"), reducesMotion: reducesMotion)
    let card = try #require(banner.shownCard as? WaitingCardView)
    card.region.hover.pointerIsOverForTests = { true }
    expectSoundLayout(of: banner, sizes: Self.sizes)
    // Open again, in a window that stays for the opening to finish.
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: Self.sizes[1]), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = banner
    defer { window.contentView = nil }
    banner.layoutSubtreeIfNeeded()
    #expect(card.isOpen)
    let restart = try #require(card.subviews.first { $0.accessibilityIdentifier() == "clair.updateBanner.restart" })
    let deadline = Date.now + 3
    while restart.alphaValue < 1 && Date.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
      banner.layoutSubtreeIfNeeded()
    }
    #expect(restart.alphaValue == 1 && !restart.isHidden)
    #expect(card.accessibilityChildren()?.count == 2)
    #expect(restart.frame.minX == 8 && restart.frame.maxX == card.bounds.width - 8)
    // Its title on the card's top row, whichever way it got there.
    let title = reducesMotion ? card.openTitleText : card.titleText
    #expect(nearly(title.frame.midY, UpdateBannerView.pillHeight / 2, in: card))
    // The pointer leaves: it closes, and the button hides once it has.
    card.region.hover.pointerIsOverForTests = { false }
    card.region.hover.update()
    #expect(!card.isOpen)
    let closing = Date.now + 3
    while !restart.isHidden && Date.now < closing {
      try await Task.sleep(for: .milliseconds(20))
      banner.layoutSubtreeIfNeeded()
    }
    #expect(restart.isHidden)
  }

  /// A card that leaves its window as it opens loses the pointer: it ends
  /// closed at once, with nothing left moving and its button hidden.
  @Test func aCardLeavingItsWindowAsItOpensEndsClosed() throws {
    let banner = banner(.waiting(version: "1.2.3"))
    let card = try #require(banner.shownCard as? WaitingCardView)
    card.region.hover.pointerIsOverForTests = { true }
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: Self.sizes[0]), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = banner
    banner.layoutSubtreeIfNeeded()
    #expect(card.isOpen)
    window.contentView = nil
    banner.layoutSubtreeIfNeeded()
    #expect(!card.isOpen)
    let restart = try #require(card.subviews.first { $0.accessibilityIdentifier() == "clair.updateBanner.restart" })
    #expect(restart.isHidden && restart.alphaValue == 0)
  }

  /// A banner replaced while the last one fades out keeps only the new card
  /// once the swap ends.
  @Test func aCardReplacedMidSwapLeavesOnlyTheNewOne() async throws {
    let banner = banner(.waiting(version: "1.2.3"))
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: Self.sizes[1]), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = banner
    defer { window.contentView = nil }
    banner.layoutSubtreeIfNeeded()
    banner.show(.complete(version: "1.2.3"))
    banner.show(.none)
    banner.show(.complete(version: "dev"))
    let deadline = Date.now + 3
    while banner.subviews.count > 1 && Date.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }
    #expect(banner.subviews.map { $0.accessibilityIdentifier() } == ["clair.updateComplete"])
    #expect(banner.shownCard === banner.subviews.first)
  }
}

/// Dragging a Space's item along the switcher, and clicking one while the
/// command bar shows, in a window on the fake host (spaces spec, "Reordering
/// Spaces" and "Switching Spaces").
@MainActor
@Suite(.serialized)
struct SpaceSwitcherPressTests {
  private let host: FakeHost
  private let browser: FakeBrowser
  private let controller: BrowserWindowController

  init() {
    (host, browser, controller) = spacesWindow(["Work", "Travel"], suite: "SpaceSwitcherPressTests")
    settle()
  }

  private func settle() {
    RunLoop.main.run(until: .now + 0.05)
    controller.rootViewController.view.layoutSubtreeIfNeeded()
  }

  /// Lets the window's tasks run too, such as the one that shows the command
  /// bar once the model has it.
  private func settleTasks() async throws {
    try await Task.sleep(for: .milliseconds(200))
    settle()
  }

  /// The switcher's items, left to right.
  private var items: [SpaceSwitcherItemView] {
    func find(in view: NSView) -> [SpaceSwitcherItemView] {
      ((view as? SpaceSwitcherItemView).map { [$0] } ?? []) + view.subviews.flatMap(find)
    }
    return find(in: controller.rootViewController.view).filter { $0.item != nil }.sorted { $0.frame.minX < $1.frame.minX }
  }

  private var names: [String] { host.spaces.map(\.name) }

  /// A mouse event at `dx` points from the middle of `item`.
  private func mouse(_ type: NSEvent.EventType, _ item: NSView, dx: CGFloat = 0) throws -> NSEvent {
    let point = item.convert(NSPoint(x: item.bounds.midX + dx, y: item.bounds.midY), to: nil)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [], timestamp: 0,
        windowNumber: controller.browserWindow.windowNumber, context: nil, eventNumber: 7, clickCount: 1, pressure: 1))
  }

  private func key(
    _ type: NSEvent.EventType, code: UInt16, _ characters: String, isARepeat: Bool = false
  ) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: type, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: controller.browserWindow.windowNumber, context: nil, characters: characters,
        charactersIgnoringModifiers: characters, isARepeat: isARepeat, keyCode: code))
  }

  /// Drags Travel's item 70 pt to the left, past Home's, and lets go there,
  /// pressing Esc on the way when `escape` is set.
  private func dragTravelToTheFront(escape: Bool) throws {
    let travel = try #require(items.last)
    let start = travel.frame
    // Where the item is drawn: its drawing follows the pointer, while its
    // view keeps its place in the strip.
    func drawn() -> NSRect { travel.frame.offsetBy(dx: travel.dragOffset, dy: 0) }
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    settle()
    #expect(drawn().minX < start.minX - 60, "The item doesn't follow the pointer")
    if escape {
      // Esc goes no further; other keys do, and so does the repeat of an Esc
      // held since before the drag, which cancels nothing.
      #expect(travel.handleKey(try key(.keyDown, code: 0, "a")) != nil)
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) != nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
      settle()
      #expect(drawn().minX < start.minX - 60, "A repeat cancelled the drag")
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
      settle()
      #expect(drawn() == start, "Esc didn't put the item back")
      // The rest of the press does nothing.
      travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -80))
      settle()
      #expect(drawn() == start)
    }
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    settle()
    if escape {
      // Esc's repeats and release, after the mouse's, are the item's too;
      // the next Esc, after the press, isn't.
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) == nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) == nil)
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
    }
  }

  @Test func aDropMovesTheSpace() throws {
    try dragTravelToTheFront(escape: false)
    #expect(names == ["Travel", "Home", "Work"])
  }

  @Test func escCancelsTheDrag() throws {
    var ended = 0
    let observer = NotificationCenter.default.addObserver(
      forName: SidebarDragItem.dragEnded, object: nil, queue: nil) { _ in ended += 1 }
    defer { NotificationCenter.default.removeObserver(observer) }
    try dragTravelToTheFront(escape: true)
    #expect(names == ["Home", "Work", "Travel"])
    // Every sidebar drag says when it ends.
    #expect(ended == 1)
  }

  /// Once Esc has cancelled the drag and been released, another Esc before
  /// the mouse's release is the page's: there's no drag left to cancel.
  @Test func aSecondEscIsThePages() throws {
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) == nil)
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    #expect(names == ["Home", "Work", "Travel"])
  }

  /// The taken Esc let go in another app, unseen: the next Esc, its repeats
  /// and its release are the page's.
  @Test func anEscReleasedElsewhereIsLetGo() throws {
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) != nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
  }

  /// Esc during the drag goes through the window's key monitor and stops
  /// there: the view that has the keyboard, as a page would, never gets it
  /// or its release, while other keys reach it.
  @Test func escNeverReachesThePage() throws {
    let recorder = KeyRecorderView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    controller.pageArea.card.addSubview(recorder)
    controller.browserWindow.makeKeyAndOrderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    controller.browserWindow.makeFirstResponder(recorder)
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    NSApp.sendEvent(try key(.keyDown, code: 0, "a"))
    NSApp.sendEvent(try key(.keyUp, code: 0, "a"))
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}"))
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true))
    NSApp.sendEvent(try key(.keyUp, code: 53, "\u{1B}"))
    #expect(recorder.keys == ["down 0", "up 0"])
    #expect(names == ["Home", "Work", "Travel"])
    // After the press, Esc is the page's again.
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}"))
    #expect(recorder.keys.last == "down 53")
  }

  /// Switching to Work, which has no tab here, opens the command bar. The
  /// first click on Travel's item switches to Travel: the command bar's
  /// scrim doesn't take presses in the sidebar.
  @Test func theFirstClickOnASpaceUnderTheCommandBarSwitches() async throws {
    // On screen, so the press finds its window.
    controller.browserWindow.orderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    controller.showSpace(host.spaces[1].spaceID)
    try await settleTasks()
    #expect(controller.model.commandBar != nil)
    #expect(controller.overlays.commandBarView != nil)
    let travel = try #require(items.last)
    let down = try mouse(.leftMouseDown, travel)
    // The view AppKit gives the press to.
    let root = controller.rootViewController.view
    let hit = root.hitTest(try #require(root.superview).convert(down.locationInWindow, from: nil))
    #expect(hit === travel)
    // What the window's monitor does before the press reaches the item.
    controller.overlays.pressBegan(down)
    #expect(controller.model.commandBar == nil)
    travel.mouseDown(with: down)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel))
    #expect(browser.shownSpaceID == host.spaces[2].spaceID)
  }

  /// A press on the page beside the command bar still only closes it.
  @Test func aPressOnThePageOnlyClosesTheCommandBar() async throws {
    controller.newTab()
    try await settleTasks()
    #expect(controller.overlays.commandBarView != nil)
    let root = controller.rootViewController.view
    let card = controller.pageArea.card
    let point = card.convert(NSPoint(x: card.bounds.maxX - 20, y: card.bounds.maxY - 20), to: root.superview)
    let hit = try #require(root.hitTest(point))
    #expect(hit is ClickCatcherView)
    hit.mouseDown(with: try mouse(.leftMouseDown, hit))
    #expect(controller.model.commandBar == nil)
    #expect(browser.shownSpaceID == FakeHost.homeID)
  }
}

/// Records the keys that reach it, as the page would get them.
private final class KeyRecorderView: NSView {
  var keys: [String] = []
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) { keys.append("down \(event.keyCode)") }
  override func keyUp(with event: NSEvent) { keys.append("up \(event.keyCode)") }
}
