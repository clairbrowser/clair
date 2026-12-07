// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import Testing

@testable import ClairUI

/// Records what the overlays ask the window to do.
@MainActor
final class OverlayActionLog: OverlayActions {
  var calls: [String] = []

  func find(_ text: String, forward: Bool) { calls.append("find \(text) \(forward)") }
  func closeFind() { calls.append("closeFind") }
  func infobar(_ infobarID: Int, of tabID: TabID, didChoose action: InfobarAction) {
    calls.append("infobar \(infobarID) \(tabID) \(action.rawValue)")
  }
  func reloadCrashedPage(of tabID: TabID) { calls.append("reload \(tabID)") }
}

/// A borderless window for a view, so it lays out at the screen's scale.
@MainActor
private func window(for view: NSView, size: CGSize = CGSize(width: 800, height: 600)) -> NSWindow {
  let window = NSWindow(
    contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
  window.isReleasedWhenClosed = false
  window.contentView = view
  view.frame = CGRect(origin: .zero, size: size)
  view.layoutSubtreeIfNeeded()
  return window
}

/// The infobars and the crashed page (migrate-window-to-appkit D15).
@MainActor
struct InfobarAndCrashedPageTests {
  private let card = PageCardView()
  private let log = OverlayActionLog()

  private func tab(_ id: TabID, infobars: [any ClairInfobar] = [], isCrashed: Bool = false) -> FakeTab {
    FakeTab(id: id, title: "Tab", url: "https://a.example/", isCrashed: isCrashed, infobars: infobars)
  }

  private func bars(_ view: InfobarsView?) -> [InfobarView] { view?.bars ?? [] }

  private func button(_ bar: InfobarView, titled title: String) throws -> NSButton {
    try #require(bar.subviews.compactMap { $0 as? NSButton }.first { $0.title == title || $0.attributedTitle.string == title })
  }

  @Test func eachBarIs40PointsHighAndAGroup() throws {
    let infobars = [FakeInfobar(id: 1, message: "One"), FakeInfobar(id: 2, message: "Two", ok: "OK")]
    let window = window(for: card)
    defer { window.close() }
    card.showOverlays(of: tab(7, infobars: infobars), actions: log)
    card.layoutSubtreeIfNeeded()
    let view = try #require(card.infobarView)
    #expect(view.height(forWidth: 800) == 80)
    #expect(view.frame.height == 80)
    let rows = bars(view)
    #expect(rows.count == 2)
    #expect(rows.allSatisfy { $0.accessibilityIdentifier() == "clair.infobar" && $0.accessibilityRole() == .group })
    #expect(rows.map(\.frame.minY) == [0, 40])
    // The message, 12 pt in and in the middle of the bar's height.
    let message = try #require(rows[0].subviews.compactMap { $0 as? WrappingLabel }.first)
    let size = TextSize.of("One", font: InfobarView.Metrics.font)
    #expect(message.frame.minX == 12)
    #expect(message.frame.width >= size.width - 0.5)
    #expect(message.frame.height == size.height)
    #expect(message.frame.midY == 20)
  }

  @Test func eachButtonSendsItsActionForTheTab() throws {
    let infobar = FakeInfobar(id: 3, message: "Save password?", linkText: "Learn more", ok: "Save", cancel: "Never")
    let window = window(for: card)
    defer { window.close() }
    card.showOverlays(of: tab(9, infobars: [infobar]), actions: log)
    let bar = try #require(bars(card.infobarView).first)
    try button(bar, titled: "Save").performClick(nil)
    try button(bar, titled: "Never").performClick(nil)
    try button(bar, titled: "Learn more").performClick(nil)
    let dismiss = try #require(bar.subviews.compactMap { $0 as? IconButtonView }.first)
    #expect(dismiss.accessibilityLabel() == "Dismiss")
    _ = dismiss.accessibilityPerformPress()
    #expect(
      log.calls == [
        "infobar 3 9 \(InfobarAction.OK.rawValue)", "infobar 3 9 \(InfobarAction.cancel.rawValue)",
        "infobar 3 9 \(InfobarAction.link.rawValue)", "infobar 3 9 \(InfobarAction.dismiss.rawValue)",
      ])
    #expect(try button(bar, titled: "Save").keyEquivalent == "\r")
    let message = try #require(bar.subviews.compactMap { $0 as? WrappingLabel }.first)
    #expect(message.accessibilityValue() as? String == "Save password?")
  }

  /// A message with a word longer than its room stays in its room, before
  /// the bar's buttons.
  @Test func aLongWordStaysBeforeTheButtons() throws {
    let word = String(repeating: "W", count: 120)
    let infobar = FakeInfobar(id: 5, message: word, linkText: "Learn more", ok: "Save", cancel: "Never")
    let window = window(for: card, size: CGSize(width: 600, height: 400))
    defer { window.close() }
    card.showOverlays(of: tab(9, infobars: [infobar]), actions: log)
    card.layoutSubtreeIfNeeded()
    let bar = try #require(bars(card.infobarView).first)
    let message = try #require(bar.subviews.compactMap { $0 as? WrappingLabel }.first)
    let link = try button(bar, titled: "Learn more")
    let cancel = try button(bar, titled: "Never")
    #expect(message.frame.maxX <= link.frame.minX, "\(message.frame) runs under \(link.frame)")
    #expect(link.frame.maxX <= cancel.alignmentRect(forFrame: cancel.frame).minX)
    #expect(message.frame.width <= message.size(maxWidth: message.frame.width).width)
  }

  @Test func anUpdateKeepsTheBarsItStillShows() throws {
    let window = window(for: card)
    defer { window.close() }
    card.showOverlays(of: tab(1, infobars: [FakeInfobar(id: 1, message: "One"), FakeInfobar(id: 2, message: "Two")]), actions: log)
    let view = try #require(card.infobarView)
    let before = bars(view)
    card.showOverlays(of: tab(1, infobars: [FakeInfobar(id: 2, message: "Two, again")]), actions: log)
    #expect(card.infobarView === view)
    #expect(bars(view).count == 1)
    #expect(bars(view).first === before[1])
    #expect(before[0].superview == nil)
    card.showOverlays(of: tab(1), actions: log)
    #expect(card.infobarView == nil)
    #expect(view.superview == nil)
  }

  @Test func reloadReloadsTheTabTheViewShowsNow() throws {
    let window = window(for: card)
    defer { window.close() }
    card.showOverlays(of: tab(4, isCrashed: true), actions: log)
    let crashed = try #require(card.crashedView)
    #expect(crashed.accessibilityIdentifier() == "clair.crashedPage")
    #expect(crashed.accessibilityRole() == .group)
    #expect(crashed.reloadButton.accessibilityIdentifier() == "clair.crashedReload")
    crashed.reloadButton.performClick(nil)
    card.showOverlays(of: tab(5, isCrashed: true), actions: log)
    #expect(card.crashedView === crashed, "The crashed page was made anew for another tab")
    crashed.reloadButton.performClick(nil)
    #expect(log.calls == ["reload 4", "reload 5"])
    card.showOverlays(of: tab(5), actions: log)
    #expect(card.crashedView == nil)
    #expect(crashed.superview == nil)
  }

  /// Its message wraps in a pane too narrow for it, inside the pane, as
  /// SwiftUI's text did.
  @Test func theMessageWrapsInANarrowPane() throws {
    let crashed = CrashedPageView(tabID: 1, actions: log)
    let window = window(for: crashed, size: CGSize(width: 200, height: 600))
    defer { window.close() }
    let message = try #require(crashed.subviews.compactMap { $0 as? WrappingLabel }.first)
    #expect(message.accessibilityValue() as? String == "Something went wrong while showing this page.")
    #expect(message.frame.minX >= 0)
    #expect(message.frame.maxX <= 200)
    #expect(message.frame.height > 16, "The message didn't wrap: \(message.frame)")
    crashed.frame.size.width = 800
    crashed.layoutSubtreeIfNeeded()
    #expect(message.frame.height == 16)
  }
}

/// The notice popup (browser-window spec, "Notice popup";
/// migrate-window-to-appkit D6, D15).
@MainActor
struct NoticePopupViewTests {
  private let state = NoticeState()
  private let root = FlippedView()

  /// Waits for the popup's observation, a turn or two later.
  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<100 where !condition() {
      try? await Task.sleep(for: .milliseconds(10))
    }
  }

  @Test func aMessagesPartsAreItsWordsAndItsKeys() {
    #expect(NoticePopupView.parts(of: "110%") == [.text("110%")])
    #expect(
      NoticePopupView.parts(of: "To exit full screen, press |esc|") == [.text("To exit full screen, press"), .key("esc")])
    #expect(NoticePopupView.parts(of: "|esc| again to exit") == [.key("esc"), .text("again to exit")])
    #expect(NoticePopupView.parts(of: "Press Esc to show your cursor") == [.text("Press"), .key("esc"), .text("to show your cursor")])
  }

  @Test func thePopupsSizeWithAndWithoutTheShareButton() {
    let text = TextSize.of("Copied Current URL", font: NoticeBubbleView.Metrics.font)
    let plain = NoticeBubbleView.size(of: Notice(text: "Copied Current URL", identifier: "clair.copiedURL"))
    #expect(plain == CGSize(width: 13 + text.width + 13, height: 46))
    let shared = NoticeBubbleView.size(
      of: Notice(text: "Copied Current URL", shareURL: URL(string: "https://a.example/"), identifier: "clair.copiedURL"))
    #expect(shared == CGSize(width: 13 + text.width + 13 + 31 + 8, height: 46))
    let key = KeyCapView.size(for: "esc")
    let words = TextSize.of("Press", font: NoticeBubbleView.Metrics.font)
    #expect(NoticeBubbleView.size(of: Notice(text: "Press |esc|", identifier: "x")).width == 13 + words.width + 4 + key.width + 13)
  }

  @Test func theViewStaysInTheWindowAndHoldsThePopupOnlyWhileANoticeShows() async throws {
    let view = NoticePopupView(state: state)
    root.addSubview(view)
    let window = window(for: root)
    defer { window.close() }
    #expect(view.size() == .zero)
    #expect(!view.isAccessibilityElement(), "The empty popup is a group for VoiceOver")
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    state.show(Notice(text: "Copied Current URL", shareURL: URL(string: "https://a.example/"), identifier: "clair.copiedURL"))
    await settle { view.bubble != nil }
    let bubble = try #require(view.bubble)
    #expect(view.isAccessibilityElement())
    #expect(view.size() == CGSize(width: bubble.size.width + 24, height: 70))
    let message = try #require(bubble.subviews.compactMap { $0 as? ElementView }.first { $0.accessibilityRole() == .staticText })
    #expect(message.accessibilityIdentifier() == "clair.copiedURL")
    #expect(message.accessibilityValue() as? String == "Copied Current URL")
    let share = try #require(bubble.subviews.compactMap { $0 as? NoticeShareButton }.first)
    #expect(!share.isHidden)
    #expect(share.accessibilityLabel() == "Share")
    #expect(share.accessibilityIdentifier().isEmpty)

    // A notice that replaces it takes the same popup, in place.
    state.show(Notice(text: "To exit full screen, press |esc|", identifier: "clair.fullscreenNotice"))
    await settle { bubble.notice.identifier == "clair.fullscreenNotice" }
    #expect(view.bubble === bubble)
    #expect(message.accessibilityValue() as? String == "To exit full screen, press esc")
    #expect(share.isHidden, "A notice without a URL has a share button")

    state.hide()
    await settle { view.bubble == nil }
    #expect(view.bubble == nil)
    #expect(bubble.superview == nil)
    #expect(view.superview === root, "The empty popup left the window, and stopped observing")
    #expect(view.size() == .zero)
    #expect(!view.isAccessibilityElement())
  }

  /// In with SwiftUI's spring(response: 0.28, dampingFraction: 0.72), from
  /// a tenth of its size about its top centre and transparent; out over
  /// 0.17 s, easing in, back there (migrate-window-to-appkit D6).
  @Test func itSpringsInAndShrinksAwayAsSwiftUIsDid() throws {
    // The animations as they're added: a window that isn't on screen runs
    // them to their end at once.
    let bubble = NoticeBubbleView(notice: Notice(text: "110%", identifier: "clair.zoomNotice"))
    root.addSubview(bubble)
    let window = window(for: root)
    defer { window.close() }
    bubble.frame = CGRect(origin: CGPoint(x: 100, y: 12), size: bubble.size)
    let layer = try #require(bubble.layer)
    bubble.springIn()
    let spring = try #require(layer.animation(forKey: "noticeIn.transform") as? CASpringAnimation)
    let swiftUI = Spring(response: 0.28, dampingRatio: 0.72)
    #expect(abs(spring.mass - 1) < 1e-9)
    #expect(abs(spring.stiffness - swiftUI.stiffness) < 1e-6)
    #expect(abs(spring.damping - swiftUI.damping) < 1e-6)
    #expect(abs(spring.duration - spring.settlingDuration) < 1e-9)
    let from = try #require((spring.fromValue as? NSValue)?.caTransform3DValue)
    #expect(abs(from.m11 - 0.1) < 1e-9)
    #expect(abs(from.m22 - 0.1) < 1e-9)
    // The top centre stays where it is.
    let top = CGPoint(x: bubble.frame.midX - layer.position.x, y: bubble.frame.minY - layer.position.y)
    #expect(abs(top.x * from.m11 + from.m41 - top.x) < 1e-6)
    #expect(abs(top.y * from.m22 + from.m42 - top.y) < 1e-6)
    let fade = try #require(layer.animation(forKey: "noticeIn.opacity") as? CASpringAnimation)
    #expect(fade.fromValue as? Float == 0)

    bubble.shrinkAway()
    let out = try #require(layer.animation(forKey: "noticeOut") as? CAAnimationGroup)
    #expect(abs(out.duration - 0.17) < 1e-9)
    var point: [Float] = [0, 0]
    out.timingFunction?.getControlPoint(at: 1, values: &point)
    #expect(point == [0.42, 0])
    out.timingFunction?.getControlPoint(at: 2, values: &point)
    #expect(point == [1, 1])
    #expect(layer.animation(forKey: "noticeIn.transform") == nil)
  }

  @Test func theMarginTakesNoClicks() async throws {
    let view = NoticePopupView(state: state)
    root.addSubview(view)
    let window = window(for: root)
    defer { window.close() }
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    #expect(view.hitTest(NSPoint(x: 5, y: 5)) == nil)
    state.show(Notice(text: "110%", identifier: "clair.zoomNotice"))
    await settle { view.bubble != nil }
    view.frame = CGRect(origin: CGPoint(x: 100, y: 100), size: view.size())
    view.layoutSubtreeIfNeeded()
    // In the superview's coordinates: the margin, then the popup.
    #expect(view.hitTest(NSPoint(x: 105, y: 105)) == nil)
    #expect(view.hitTest(NSPoint(x: 100 + view.frame.width - 6, y: 130)) == nil)
    #expect(view.hitTest(NSPoint(x: 100 + 12 + 2, y: 100 + 12 + 2)) != nil)
  }

  @Test func theShareButtonSharesTheNoticesURL() async throws {
    let view = NoticePopupView(state: state)
    root.addSubview(view)
    let window = window(for: root)
    defer { window.close() }
    var shared: [URL] = []
    view.share = { shared.append($0) }
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    let url = try #require(URL(string: "https://a.example/"))
    state.show(Notice(text: "Copied Current URL", shareURL: url, identifier: "clair.copiedURL"))
    await settle { view.bubble != nil }
    let share = try #require(view.bubble?.subviews.compactMap { $0 as? NoticeShareButton }.first)
    _ = share.accessibilityPerformPress()
    #expect(shared == [url])
    // Space presses it, for full keyboard access.
    let space = try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
        context: nil, characters: " ", charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49))
    share.keyDown(with: space)
    #expect(shared == [url, url])
  }

  /// A press on Share that a new notice interrupts shares nothing when it
  /// ends: it began on another page's notice.
  @Test func aNewNoticeCancelsAPressOnShare() async throws {
    let view = NoticePopupView(state: state)
    root.addSubview(view)
    let window = window(for: root)
    defer { window.close() }
    var shared: [URL] = []
    view.share = { shared.append($0) }
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    state.show(Notice(text: "Copied Current URL", shareURL: URL(string: "https://a.example/"), identifier: "clair.copiedURL"))
    await settle { view.bubble != nil }
    view.frame = CGRect(origin: .zero, size: view.size())
    view.layoutSubtreeIfNeeded()
    let share = try #require(view.bubble?.subviews.compactMap { $0 as? NoticeShareButton }.first)
    let centre = share.convert(CGPoint(x: share.bounds.midX, y: share.bounds.midY), to: nil)
    func mouse(_ type: NSEvent.EventType) -> NSEvent? {
      NSEvent.mouseEvent(
        with: type, location: centre, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
        eventNumber: 0, clickCount: 1, pressure: 1)
    }
    share.mouseDown(with: try #require(mouse(.leftMouseDown)))
    state.show(Notice(text: "Copied Current URL", shareURL: URL(string: "https://b.example/"), identifier: "clair.copiedURL"))
    await settle { view.bubble?.notice.shareURL?.host() == "b.example" }
    share.mouseUp(with: try #require(mouse(.leftMouseUp)))
    #expect(shared.isEmpty, "The press that began on a.example's notice shared \(shared)")
    share.mouseDown(with: try #require(mouse(.leftMouseDown)))
    share.mouseUp(with: try #require(mouse(.leftMouseUp)))
    #expect(shared.map(\.host) == ["b.example"])
  }
}

/// The toast and the link status in the window (browser-window spec,
/// "Toasts"; migrate-window-to-appkit D15).
@MainActor
struct ToastViewTests {
  private func settle(_ condition: () -> Bool) async {
    for _ in 0..<100 where !condition() {
      await Task.yield()
    }
  }

  @Test func theToastIsOneCapsuleThatLeavesTheTreeWithoutAToast() async {
    let (_, _, controller) = spacesWindow()
    controller.toastWait = { _ in try? await Task.sleep(for: .seconds(60)) }
    let root = controller.rootView
    #expect(root.toastView == nil)
    controller.showToast("Copied Link")
    await settle { root.toastView != nil }
    let toast = root.toastView
    #expect(toast?.superview === root)
    #expect(toast?.accessibilityIdentifier() == "clair.toast")
    #expect(toast?.accessibilityValue() as? String == "Copied Link")
    controller.showToast("Image copied")
    await settle { root.toastView?.text == "Image copied" }
    #expect(root.toastView === toast, "A newer toast made a new capsule")
    #expect(toast?.text == "Image copied")
    #expect(toast?.accessibilityValue() as? String == "Image copied")
    controller.model.toast = nil
    await settle { root.toastView == nil }
    #expect(root.toastView == nil)
    #expect(toast?.superview == nil)
    #expect(!root.subviews.contains { $0.accessibilityIdentifier() == "clair.toast" })
  }
}
