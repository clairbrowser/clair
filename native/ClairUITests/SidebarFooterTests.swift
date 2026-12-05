// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// Where the Space switcher's strip goes between the footer's buttons, as
/// SwiftUI's stack put it on `main` (migrate-sidebar-to-appkit D21). The room
/// is between the downloads button and the plus button: 40 pt in from each
/// side of the sidebar.
struct SpaceSwitcherLayoutTests {
  /// The strip's x and width, as measured on `main` for that many Spaces in a
  /// sidebar that wide.
  @Test(arguments: [
    // In the middle, with its items at 36 pt.
    (2, 228.0, 79.0, 70.0), (3, 228.0, 62.0, 104.0), (2, 180.0, 55.0, 70.0),
    // Narrower items, 2 pt clear of each button.
    (3, 180.0, 42.0, 96.0), (6, 228.0, 42.0, 144.0), (9, 228.0, 42.0, 144.0),
    // At 14 pt, too long for the room: the plus button moves out.
    (9, 180.0, 42.0, 110.0),
  ])
  func theStrip(spaces: Int, width: CGFloat, x: CGFloat, stripWidth: CGFloat) {
    let room = CGRect(x: 40, y: 0, width: width - 80, height: Metrics.Footer.height)
    let strip = SpaceSwitcherView.frame(items: spaces, dot: false, in: room)
    #expect(strip.minX == x)
    #expect(strip.width == stripWidth)
    #expect(strip.minY == 8)
    #expect(strip.height == SpaceSwitcherView.itemHeight)
  }

  /// The New Space form's dot is 36 pt however narrow the items are.
  @Test func theNewSpaceDotKeepsItsWidth() {
    let room = CGRect(x: 40, y: 0, width: 148, height: Metrics.Footer.height)
    #expect(SpaceSwitcherView.width(items: 1, dot: true, in: 144) == 70)
    let least: CGFloat = 9 * 14 + 36 - 9 * 2
    #expect(SpaceSwitcherView.width(items: 9, dot: true, in: 100) == least)
    #expect(SpaceSwitcherView.frame(items: 1, dot: true, in: room).minX == 79)
  }
}

/// The footer's views in a window, with the window's model.
@MainActor
@Suite(.serialized)
struct SidebarFooterTests {
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "SidebarFooterTests")
  private let window: NSWindow
  private let footer: SidebarFooterView

  init() {
    footer = SidebarFooterView(model: w.model, actions: w.controller)
    footer.frame = NSRect(x: 0, y: 0, width: 228, height: Metrics.Footer.height)
    window = NSWindow(contentRect: footer.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(footer)
    Self.windows.append(window)
    settle()
  }

  private func settle() {
    RunLoop.main.run(until: .now + 0.05)
    footer.layoutSubtreeIfNeeded()
  }

  private func view(_ identifier: String) -> NSView? {
    func find(in view: NSView) -> NSView? {
      if view.accessibilityIdentifier() == identifier { return view }
      for child in view.subviews { if let found = find(in: child) { return found } }
      return nil
    }
    return find(in: footer)
  }

  @Test func oneSpaceHasNoSwitcher() {
    #expect(view("clair.spaceSwitcher")?.isHidden ?? true)
    #expect(view("clair.downloads")?.frame == NSRect(x: 8, y: 9, width: 32, height: 32))
    #expect(view("clair.footerNew")?.frame == NSRect(x: 188, y: 9, width: 32, height: 32))
  }

  @Test func eachSpaceHasAnItem() throws {
    w.host.addSpaces("Work")
    settle()
    let switcher = try #require(view("clair.spaceSwitcher"))
    #expect(!switcher.isHidden)
    #expect(switcher.frame == NSRect(x: 79, y: 8, width: 70, height: 34))
    let first = try #require(view("clair.space.1"))
    let second = try #require(view("clair.space.2"))
    #expect(first.frame == NSRect(x: 0, y: 0, width: 36, height: 34))
    #expect(second.frame == NSRect(x: 34, y: 0, width: 36, height: 34))
    #expect(first.isAccessibilitySelected())
    #expect(!second.isAccessibilitySelected())
    #expect(second.accessibilityLabel() == "Work")
  }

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
    let button = try #require(view("clair.downloads") as? IconButtonView)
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

  @Test func theLineShowsWhileTheListScrolls() {
    let line = footer.layer?.sublayers?.first
    #expect(line?.isHidden ?? false)
    w.model.tabListOverflows = true
    settle()
    #expect(line?.isHidden == false)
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

  /// A banner laid out before it has a width, as SwiftUI may, lays its cards
  /// out without room for their text.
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
    let card = try #require(banner.subviews.first)
    #expect(card.frame.height == 59)
    banner.show(.complete(version: "dev"))
    banner.layoutSubtreeIfNeeded()
    #expect(card.frame.height == 24)
  }
}
