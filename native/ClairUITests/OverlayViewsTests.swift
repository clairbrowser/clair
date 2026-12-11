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
  layOut(view)
  return window
}

/// Lays `view` out until it settles: text that wraps works its height out
/// in the pass after its width changes.
@MainActor
private func layOut(_ view: NSView) {
  for _ in 0..<4 { view.layoutSubtreeIfNeeded() }
}

extension NSView {
  /// The first view inside this one, at any depth, that `matches`.
  fileprivate func firstDescendant(where matches: (NSView) -> Bool) -> NSView? {
    for view in subviews {
      if matches(view) { return view }
      if let found = view.firstDescendant(where: matches) { return found }
    }
    return nil
  }

  /// `view`'s frame in this view's coordinates.
  fileprivate func frame(of view: NSView) -> CGRect {
    convert(view.bounds, from: view)
  }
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
    try #require(
      bar.firstDescendant { ($0 as? NSButton).map { $0.title == title || $0.attributedTitle.string == title } ?? false }
        as? NSButton)
  }

  private func message(_ bar: InfobarView) throws -> WrappingLabel {
    try #require(bar.firstDescendant { $0 is WrappingLabel } as? WrappingLabel)
  }

  @Test func eachBarIs40PointsHighAndAGroup() throws {
    let infobars = [FakeInfobar(id: 1, message: "One"), FakeInfobar(id: 2, message: "Two", ok: "OK")]
    let window = window(for: card)
    defer { window.close() }
    card.showOverlays(of: tab(7, infobars: infobars), actions: log)
    layOut(card)
    let view = try #require(card.infobarView)
    #expect(view.frame.height == 80)
    let rows = bars(view)
    #expect(rows.count == 2)
    #expect(rows.allSatisfy { $0.accessibilityIdentifier() == "clair.infobar" && $0.accessibilityRole() == .group })
    #expect(rows.map { view.frame(of: $0).minY } == [0, 40])
    // The message's text 12 pt in, its frame 2 pt wider, and in the middle
    // of the bar's height.
    let message = try message(rows[0])
    // A label's alignment rectangle is its text's.
    let frame = rows[0].convert(message.alignmentRect(forFrame: message.frame), from: message.superview)
    let size = TextSize.of("One", font: InfobarView.Metrics.font)
    #expect(nearly(frame.minX, 12, in: message))
    #expect(frame.width >= size.width - 0.5)
    #expect(nearly(frame.midY, 20, in: message))
  }

  /// A message too long for its room wraps onto two lines, and the bar grows
  /// with it; the room of a wider window takes it back onto one.
  @Test func aLongMessageWrapsOntoTwoLines() throws {
    let text = String(repeating: "Something long to say about this page. ", count: 6)
    let window = window(for: card, size: CGSize(width: 600, height: 400))
    defer { window.close() }
    card.showOverlays(of: tab(7, infobars: [FakeInfobar(id: 1, message: text, ok: "OK")]), actions: log)
    layOut(card)
    let bar = try #require(bars(card.infobarView).first)
    let message = try message(bar)
    let line = NSLayoutManager().defaultLineHeight(for: InfobarView.Metrics.font)
    #expect(message.frame.height > line * 1.5, "\(message.frame)")
    #expect(message.frame.height < line * 2.5, "More than two lines: \(message.frame)")
    #expect(bar.frame.height >= message.frame.height)
    #expect(bar.frame(of: message).maxX <= bar.frame(of: try button(bar, titled: "OK")).minX)
    window.setContentSize(CGSize(width: 4000, height: 400))
    card.frame.size = CGSize(width: 4000, height: 400)
    layOut(card)
    #expect(message.frame.height < line * 1.5, "\(message.frame)")
    #expect(bar.frame.height == InfobarView.Metrics.minimumHeight)
  }

  /// The infobars and the crashed page in a card from a 120-point pane to a
  /// full window, with and without a header (D12).
  @Test func theInfobarsAndTheCrashedPageLayOutSoundly() {
    let header = PaneCardTests.header()
    let card = PageCardView()
    card.toolbar = header
    card.showsToolbar = true
    card.showOverlays(
      of: tab(
        3, infobars: [FakeInfobar(id: 1, message: "Save password?", linkText: "Learn more", ok: "Save", cancel: "Never")],
        isCrashed: true), actions: log)
    expectSoundLayout(of: card, sizes: [NSSize(width: 120, height: 200), NSSize(width: 2000, height: 1400)])
    card.showOverlays(of: tab(3, infobars: [FakeInfobar(id: 1, message: "One"), FakeInfobar(id: 2, message: "Two")]), actions: log)
    expectSoundLayout(of: card, sizes: [NSSize(width: 120, height: 200), NSSize(width: 2000, height: 1400)])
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
    let dismiss = try #require(bar.firstDescendant { $0 is IconButton } as? IconButton)
    #expect(dismiss.accessibilityLabel() == "Dismiss")
    _ = dismiss.accessibilityPerformPress()
    #expect(
      log.calls == [
        "infobar 3 9 \(InfobarAction.OK.rawValue)", "infobar 3 9 \(InfobarAction.cancel.rawValue)",
        "infobar 3 9 \(InfobarAction.link.rawValue)", "infobar 3 9 \(InfobarAction.dismiss.rawValue)",
      ])
    #expect(try button(bar, titled: "Save").keyEquivalent == "\r")
    #expect(try message(bar).accessibilityValue() == "Save password?")
  }

  /// A message with a word longer than its room stays in its room, before
  /// the bar's buttons.
  @Test func aLongWordStaysBeforeTheButtons() throws {
    let word = String(repeating: "W", count: 120)
    let infobar = FakeInfobar(id: 5, message: word, linkText: "Learn more", ok: "Save", cancel: "Never")
    let window = window(for: card, size: CGSize(width: 600, height: 400))
    defer { window.close() }
    card.showOverlays(of: tab(9, infobars: [infobar]), actions: log)
    layOut(card)
    let bar = try #require(bars(card.infobarView).first)
    let message = bar.frame(of: try message(bar))
    let link = bar.frame(of: try button(bar, titled: "Learn more"))
    let cancel = try button(bar, titled: "Never")
    #expect(message.maxX <= link.minX, "\(message) runs under \(link)")
    #expect(link.maxX <= bar.convert(cancel.alignmentRect(forFrame: cancel.frame), from: cancel.superview).minX)
    #expect(message.minX >= 0)
  }

  /// A press on an infobar's × outlasts an update: the bar, and its ×, stay
  /// the same views, in the window and in place, as the infobars change
  /// around them.
  @Test func anUpdateKeepsTheBarsXWhereItIs() throws {
    let window = window(for: card)
    defer { window.close() }
    card.showOverlays(of: tab(1, infobars: [FakeInfobar(id: 1, message: "One")]), actions: log)
    layOut(card)
    let bar = try #require(bars(card.infobarView).first)
    let dismiss = try #require(bar.firstDescendant { $0 is IconButton })
    let frame = card.frame(of: dismiss)
    card.showOverlays(of: tab(1, infobars: [FakeInfobar(id: 1, message: "One, again")]), actions: log)
    layOut(card)
    #expect(bars(card.infobarView).first === bar)
    #expect(bar.firstDescendant { $0 is IconButton } === dismiss)
    #expect(dismiss.window === window)
    #expect(card.frame(of: dismiss) == frame)
    // A bar shown after it leaves it where it is too.
    card.showOverlays(
      of: tab(1, infobars: [FakeInfobar(id: 1, message: "One, again"), FakeInfobar(id: 2, message: "Two")]), actions: log)
    layOut(card)
    #expect(bars(card.infobarView).first === bar)
    #expect(dismiss.window === window && card.frame(of: dismiss) == frame)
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

  /// Its message wraps in a pane too narrow for it, inside the pane, in a
  /// column in the middle of the pane: the warning, the title, the message
  /// and Reload, which Return presses.
  @Test func theMessageWrapsInANarrowPane() throws {
    let crashed = CrashedPageView(tabID: 1, actions: log)
    let window = window(for: crashed, size: CGSize(width: 200, height: 600))
    defer { window.close() }
    let message = try #require(crashed.firstDescendant { $0 is WrappingLabel })
    #expect((message as? NSTextField)?.accessibilityValue() == "Something went wrong while showing this page.")
    // Its text, its alignment rectangle, in the pane.
    let frame = crashed.convert(message.alignmentRect(forFrame: message.frame), from: message.superview)
    #expect(frame.minX >= 0)
    #expect(frame.maxX <= 200)
    #expect(frame.height > 16, "The message didn't wrap: \(frame)")
    crashed.frame.size.width = 800
    layOut(crashed)
    #expect(message.frame.height == 16)
    let symbol = try #require(crashed.firstDescendant { $0.accessibilityIdentifier() == "exclamationmark.triangle" })
    let order = [symbol, message, crashed.reloadButton].map { crashed.frame(of: $0) }
    #expect(order[0].maxY < order[1].minY && order[1].maxY < order[2].minY)
    #expect(order.allSatisfy { nearly($0.midX, 400, in: crashed) })
    #expect(crashed.reloadButton.keyEquivalent == "\r")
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

  /// The popup's size, laid out: its text 13 pt from each end, or the share
  /// button 13 pt after it and 8 pt from the end, 46 pt high; a key 4 pt
  /// after the words.
  @Test func thePopupsSizeWithAndWithoutTheShareButton() {
    func laidOut(_ notice: Notice) -> CGSize {
      let bubble = NoticeBubbleView(notice: notice)
      let holder = FlippedView()
      holder.addSubview(constrained: bubble)
      NSLayoutConstraint.activate([
        bubble.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
        bubble.topAnchor.constraint(equalTo: holder.topAnchor),
      ])
      let window = window(for: holder)
      defer { window.close() }
      return bubble.frame.size
    }
    let text = TextSize.of("Copied Current URL", font: NoticeBubbleView.Metrics.font)
    let plain = laidOut(Notice(text: "Copied Current URL", identifier: "clair.copiedURL"))
    #expect(abs(plain.width - (13 + text.width + 13)) <= 1, "\(plain)")
    #expect(plain.height == 46)
    let shared = laidOut(
      Notice(text: "Copied Current URL", shareURL: URL(string: "https://a.example/"), identifier: "clair.copiedURL"))
    #expect(abs(shared.width - (13 + text.width + 13 + 31 + 8)) <= 1, "\(shared)")
    let key = KeyCapView(key: "esc").intrinsicContentSize
    let words = TextSize.of("Press", font: NoticeBubbleView.Metrics.font)
    let keyed = laidOut(Notice(text: "Press |esc|", identifier: "x"))
    #expect(abs(keyed.width - (13 + words.width + 4 + key.width + 13)) <= 1, "\(keyed)")
  }

  /// Puts `view` at (100, 100) in the root, by constraints, as the overlays
  /// pin it to the pane's corner.
  private func place(_ view: NSView) {
    root.addSubview(constrained: view)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 100),
      view.topAnchor.constraint(equalTo: root.topAnchor, constant: 100),
    ])
  }

  /// The view's message element: a static text, among the popup's views.
  private func message(in bubble: NoticeBubbleView) throws -> NSView {
    try #require(bubble.firstDescendant { $0.accessibilityRole() == .staticText && $0.isAccessibilityElement() })
  }

  @Test func theViewStaysInTheWindowAndHoldsThePopupOnlyWhileANoticeShows() async throws {
    let view = NoticePopupView(state: state)
    place(view)
    let window = window(for: root)
    defer { window.close() }
    #expect(view.frame.size == .zero)
    #expect(!view.isAccessibilityElement(), "The empty popup is a group for VoiceOver")
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    state.show(Notice(text: "Copied Current URL", shareURL: URL(string: "https://a.example/"), identifier: "clair.copiedURL"))
    await settle { view.bubble != nil }
    let bubble = try #require(view.bubble)
    layOut(root)
    #expect(view.isAccessibilityElement())
    #expect(view.frame.size == CGSize(width: bubble.frame.width + 24, height: 70))
    #expect(bubble.frame.origin == CGPoint(x: 12, y: 12))
    let message = try message(in: bubble)
    #expect(message.accessibilityIdentifier() == "clair.copiedURL")
    #expect(message.accessibilityValue() as? String == "Copied Current URL")
    let share = try #require(bubble.firstDescendant { $0 is NoticeShareButton } as? NoticeShareButton)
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
    layOut(root)
    #expect(view.frame.size == .zero)
    #expect(!view.isAccessibilityElement())
  }

  /// In with a spring of response 0.28 s and damping fraction 0.72, from
  /// a tenth of its size about its top centre and transparent; out over
  /// 0.17 s, easing in, back there (migrate-window-to-appkit D6).
  @Test func itSpringsInAndShrinksAway() throws {
    // The animations as they're added: a window that isn't on screen runs
    // them to their end at once.
    let bubble = NoticeBubbleView(notice: Notice(text: "110%", identifier: "clair.zoomNotice"))
    place(bubble)
    let window = window(for: root)
    defer { window.close() }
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
    place(view)
    let window = window(for: root)
    defer { window.close() }
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    #expect(view.hitTest(NSPoint(x: 5, y: 5)) == nil)
    state.show(Notice(text: "110%", identifier: "clair.zoomNotice"))
    await settle { view.bubble != nil }
    layOut(root)
    #expect(view.frame.origin == CGPoint(x: 100, y: 100))
    // In the superview's coordinates: the margin, then the popup.
    #expect(view.hitTest(NSPoint(x: 105, y: 105)) == nil)
    #expect(view.hitTest(NSPoint(x: 100 + view.frame.width - 6, y: 130)) == nil)
    #expect(view.hitTest(NSPoint(x: 100 + 12 + 2, y: 100 + 12 + 2)) != nil)
  }

  @Test func theShareButtonSharesTheNoticesURL() async throws {
    let view = NoticePopupView(state: state)
    place(view)
    let window = window(for: root)
    defer { window.close() }
    var shared: [URL] = []
    view.share = { shared.append($0) }
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    let url = try #require(URL(string: "https://a.example/"))
    state.show(Notice(text: "Copied Current URL", shareURL: url, identifier: "clair.copiedURL"))
    await settle { view.bubble != nil }
    let share = try #require(view.bubble?.firstDescendant { $0 is NoticeShareButton } as? NoticeShareButton)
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
    place(view)
    let window = window(for: root)
    defer { window.close() }
    var shared: [URL] = []
    view.share = { shared.append($0) }
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    state.show(Notice(text: "Copied Current URL", shareURL: URL(string: "https://a.example/"), identifier: "clair.copiedURL"))
    await settle { view.bubble != nil }
    layOut(root)
    let share = try #require(view.bubble?.firstDescendant { $0 is NoticeShareButton } as? NoticeShareButton)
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
    let root = controller.overlays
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
