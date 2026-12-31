// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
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

/// The infobars and the crashed page.
@MainActor
@Suite(.readsTheLayoutLogAfterEachTest)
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
  /// full window, with and without a header.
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

/// The notice popup (browser-window spec, "Notice popup").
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
    #expect(view.holder?.frame.origin == CGPoint(x: 12, y: 12))
    #expect(view.holder?.frame.size == bubble.frame.size)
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

  /// A short confirmation is the capsule, a static text, and another notice
  /// takes its place in the same popup.
  @Test func aConfirmationIsACapsuleInThePopup() async throws {
    let view = NoticePopupView(state: state)
    place(view)
    let window = window(for: root)
    defer { window.close() }
    state.wait = { _ in try? await Task.sleep(for: .seconds(60)) }
    state.show(Notice(text: "Copied Link", look: .capsule, identifier: "clair.toast"))
    await settle { view.capsule != nil }
    let holder = view.holder, capsule = try #require(view.capsule)
    layOut(root)
    #expect(capsule.accessibilityIdentifier() == "clair.toast")
    #expect(capsule.accessibilityValue() as? String == "Copied Link")
    #expect(holder?.frame.size == capsule.frame.size && capsule.frame.height == 28)
    state.show(Notice(text: "Copied Links", look: .capsule, identifier: "clair.toast"))
    await settle { capsule.text == "Copied Links" }
    #expect(view.capsule === capsule, "A newer confirmation made a new capsule")
    state.show(Notice(text: "110%", identifier: "clair.zoomNotice"))
    await settle { view.bubble != nil }
    layOut(root)
    #expect(view.holder === holder && capsule.superview == nil)
    #expect(holder?.frame.height == 46)
  }

  /// It springs in with no fade, bumps for another notice, and shrinks and
  /// fades out; with Reduce Motion on it only fades.
  @Test(arguments: [false, true])
  func thePopupsMotion(reducesMotion: Bool) throws {
    let holder = NoticeHolderView(notice: Notice(text: "110%", identifier: "a"))
    let layer = try #require(holder.layer)
    holder.enter(reducesMotion: reducesMotion)
    let enter = try #require(layer.animation(forKey: "enter") as? CAPropertyAnimation)
    #expect(enter.keyPath == (reducesMotion ? "opacity" : "transform"))
    layer.removeAllAnimations()
    holder.bump(reducesMotion: reducesMotion)
    #expect((layer.animation(forKey: "enter") == nil) == reducesMotion)
    holder.leave(reducesMotion: reducesMotion)
    let leave = try #require(layer.animation(forKey: "leave") as? CAAnimationGroup)
    let paths = leave.animations?.compactMap { ($0 as? CAPropertyAnimation)?.keyPath }
    #expect(paths == (reducesMotion ? ["opacity"] : ["transform", "opacity"]))
  }

  /// A notice of something under way has no close button, and neither a drag
  /// nor a swipe sends it away: only its end does.
  @Test func aNoticeOfSomethingUnderWayCantBeSentAway() async throws {
    let view = NoticePopupView(state: state)
    place(view)
    let window = window(for: root)
    defer { window.close() }
    state.show(Notice(text: "Capturing Page…", isOngoing: true, identifier: "a"))
    await settle { view.holder != nil }
    let holder = try #require(view.holder)
    holder.onDrag?()
    holder.onSwipe?()
    #expect(state.isShown)
    #expect(view.bubble?.closeButton.isHidden == true)
    state.show(Notice(text: "110%", identifier: "b"))
    holder.onDrag?()
    #expect(!state.isShown)
  }

  /// A drag of 16 pt up or towards the edge sends the popup away, whatever it
  /// has; the close button does for a notice that stays.
  @Test func aDragOrTheCloseButtonSendsItAway() async throws {
    let view = NoticePopupView(state: state)
    place(view)
    let window = window(for: root)
    defer { window.close() }
    let notice = Notice(text: "Can't play protected media", stays: true, identifier: "a")
    state.show(notice)
    await settle { view.holder != nil }
    let holder = try #require(view.holder)
    func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: type, location: NSPoint(x: x, y: y), modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    holder.mouseDown(with: try mouse(.leftMouseDown, 200, 400))
    holder.mouseDragged(with: try mouse(.leftMouseDragged, 190, 380))
    #expect(state.isShown)
    holder.mouseDragged(with: try mouse(.leftMouseDragged, 202, 416))
    #expect(!state.isShown)
    await settle { view.holder == nil }
    state.show(Notice(text: "110%", identifier: "b"))
    await settle { view.bubble != nil }
    #expect(view.bubble?.closeButton.isHidden == true)
    state.show(notice)
    await settle { view.bubble?.closeButton.isHidden == false }
    view.bubble?.closeButton.performClick(nil)
    #expect(!state.isShown)
  }
}
