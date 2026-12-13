// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The download's flight to the downloads button (add-download-animation
/// tasks 2.1 to 2.5): the path and the glyph's sizes as pure functions, where
/// it lands, its view, the button's catch, and when the window flies one.
@MainActor
struct DownloadFlightPathTests {
  typealias M = Metrics.DownloadFlight

  /// The button's centre in a 1200 × 900 window, and a pointer on the page.
  let button = CGPoint(x: 24, y: 25)
  let pointer = CGPoint(x: 700, y: 500)

  func close(_ a: CGFloat, _ b: CGFloat, within tolerance: CGFloat = 0.001) -> Bool {
    abs(a - b) <= tolerance
  }

  /// Arc's: 40 pt above the pointer and 17 pt towards the landing, on
  /// either side of it.
  @Test func theStartIsAboveThePointerTowardsTheLanding() {
    let left = DownloadFlight(pointer: pointer, end: button)
    #expect(left.start == CGPoint(x: 683, y: 540))
    let right = DownloadFlight(pointer: pointer, end: CGPoint(x: 1176, y: 25))
    #expect(right.start == CGPoint(x: 717, y: 540))
  }

  @Test func thePathStartsAndEndsOnItsPoints() {
    let flight = DownloadFlight(pointer: pointer, end: button)
    #expect(flight.position(at: 0) == flight.start)
    #expect(close(flight.position(at: 1).x, button.x))
    #expect(close(flight.position(at: 1).y, button.y))
  }

  /// Across at a steady speed: equal steps of time, equal steps across.
  @Test func thePathMovesAcrossAtASteadySpeed() {
    let flight = DownloadFlight(pointer: pointer, end: button)
    let xs = (0...10).map { flight.position(at: CGFloat($0) / 10).x }
    let step = (button.x - flight.start.x) / 10
    for (a, b) in zip(xs, xs.dropFirst()) {
      #expect(close(b - a, step))
    }
  }

  /// The top of the path is `rise` above the higher end, with the pointer
  /// above the button and below it, at `topProgress`.
  @Test(arguments: [CGPoint(x: 700, y: 500), CGPoint(x: 700, y: 10)])
  func thePathTopsRiseAboveTheHigherPoint(pointer: CGPoint) {
    let flight = DownloadFlight(pointer: pointer, end: button)
    let higher = max(flight.start.y, button.y)
    #expect(flight.top == higher + M.rise)
    let samples = (0...1000).map { flight.position(at: CGFloat($0) / 1000).y }
    #expect(close(samples.max() ?? 0, higher + M.rise, within: 0.01))
    #expect(close(flight.position(at: flight.topProgress).y, higher + M.rise))
    #expect(flight.topProgress > 0 && flight.topProgress < 1)
  }

  /// 30 pt as it starts, 47 at the top of the path, the button's glyph as it
  /// lands, and never bigger than at the top.
  @Test func theSizePeaksAtTheTop() {
    let flight = DownloadFlight(pointer: pointer, end: button)
    #expect(flight.size(at: 0) == M.startSize)
    #expect(close(flight.size(at: flight.topProgress), M.topSize))
    #expect(close(flight.size(at: 1), Metrics.Footer.glyphSize))
    for step in 0...100 {
      #expect(flight.size(at: CGFloat(step) / 100) <= M.topSize + 0.001)
    }
  }

  /// It comes in over 70 ms, goes out over the last 50, and shows whole
  /// between.
  @Test func theGlyphFadesInAndOut() {
    let flight = DownloadFlight(pointer: pointer, end: button)
    #expect(flight.opacity(at: 0) == 0)
    #expect(close(flight.opacity(at: CGFloat(M.fadeIn / M.duration)), 1))
    #expect(flight.opacity(at: 0.5) == 1)
    #expect(close(flight.opacity(at: 1 - CGFloat(M.fadeOut / M.duration)), 1))
    #expect(flight.opacity(at: 1) == 0)
  }

  /// Squeezed and leaning towards the landing as it starts, round and
  /// upright by the top: clockwise towards a landing on its left.
  @Test func theGlyphStartsSqueezedAndTurned() {
    let left = DownloadFlight(pointer: pointer, end: button)
    #expect(left.squeeze(at: 0) == M.squeeze)
    #expect(left.squeeze(at: left.topProgress) == 1)
    #expect(left.turn(at: 0) == -M.turn)
    #expect(left.turn(at: left.topProgress) == 0)
    #expect(left.turn(at: 1) == 0)
    let right = DownloadFlight(pointer: pointer, end: CGPoint(x: 1176, y: 25))
    #expect(right.turn(at: 0) == M.turn)
  }

  // MARK: Where it lands (2.2)

  let window = CGRect(x: 0, y: 0, width: 1200, height: 900)
  let frame = CGRect(x: 8, y: 9, width: 32, height: 32)

  /// The button's centre with the sidebar in place or revealed.
  @Test func itLandsOnTheButtonWhileItShows() {
    let landing = DownloadFlightLanding.resolve(
      buttonFrame: frame, buttonOnScreen: true, window: window, layoutDirection: .leftToRight)
    #expect(landing == .button(CGPoint(x: 24, y: 25)))
    #expect(landing.isOnButton)
  }

  /// The leading edge, at the button's height in the footer, with the
  /// sidebar hidden or a page in full screen; the right edge right to left.
  @Test func itLandsOnTheLeadingEdgeWhileTheButtonIsHidden() {
    let hidden = DownloadFlightLanding.resolve(
      buttonFrame: frame, buttonOnScreen: false, window: window, layoutDirection: .leftToRight)
    #expect(hidden == .edge(CGPoint(x: 0, y: Metrics.Footer.height / 2)))
    #expect(!hidden.isOnButton)
    let noFrame = DownloadFlightLanding.resolve(
      buttonFrame: nil, buttonOnScreen: true, window: window, layoutDirection: .leftToRight)
    #expect(noFrame == hidden)
    let rightToLeft = DownloadFlightLanding.resolve(
      buttonFrame: frame, buttonOnScreen: false, window: window, layoutDirection: .rightToLeft)
    #expect(rightToLeft == .edge(CGPoint(x: 1200, y: Metrics.Footer.height / 2)))
  }
}

/// The flight in a window: its view, the button's catch, and when the window
/// flies one (tasks 2.3 to 2.5).
@MainActor
@Suite(.serialized)
struct DownloadFlightWindowTests {
  typealias M = Metrics.DownloadFlight

  let browser = FakeBrowser()
  let controller: BrowserWindowController
  /// The waits for the catch the test clock holds, until it runs them.
  final class Clock {
    var pending: [(delay: Duration, resume: CheckedContinuation<Void, Never>)] = []
    var delays: [Duration] { pending.map(\.delay) }
    func run() {
      let due = pending
      pending = []
      for entry in due { entry.resume.resume() }
    }
    /// A wait the test left is resumed as it ends, rather than leaked.
    deinit {
      for entry in pending { entry.resume.resume() }
    }
  }
  let clock = Clock()
  var flights: DownloadFlightController { controller.downloadFlights }

  init() {
    let defaults = UserDefaults(suiteName: "ClairUITests.DownloadFlight.\(UUID().uuidString)")!
    controller = BrowserWindowController(
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults))
    browser.clairWindow = controller
    _ = browser.addTab(title: "Files", url: "https://files.example/")
    controller.resize(to: NSSize(width: 1200, height: 900))
    let clock = clock
    flights.wait = { delay in await withCheckedContinuation { clock.pending.append((delay, $0)) } }
    flights.windowShows = { _ in true }
    flights.reducesMotion = { false }
    settle()
  }

  var root: NSView { controller.rootViewController.view }
  var overlays: WindowOverlaysView { controller.overlays }
  var window: NSWindow { controller.browserWindow }

  func settle() {
    for _ in 0..<3 {
      RunLoop.main.run(until: .now + 0.02)
      root.layoutSubtreeIfNeeded()
    }
  }

  /// Lets the flights' tasks run up to their waits, or past them.
  func turns() async {
    for _ in 0..<5 { await Task.yield() }
  }

  /// The pointer at `point` in the window.
  func point(at point: NSPoint) {
    let window = window
    flights.pointer = { window.convertPoint(toScreen: point) }
  }

  // MARK: The view (2.3)

  /// It takes no clicks, isn't an accessibility element, and sits at the
  /// overlays' top-left corner at its own size.
  @Test func theGlyphTakesNoClicks() throws {
    point(at: NSPoint(x: 600, y: 500))
    let view = try #require(flights.fly())
    #expect(view.layer?.animation(forKey: DownloadFlightView.animationKey) != nil)
    root.layoutSubtreeIfNeeded()
    #expect(view.hitTest(NSPoint(x: 10, y: 10)) == nil)
    #expect(overlays.hitTest(overlays.convert(NSPoint(x: 10, y: 10), from: view)) == nil)
    #expect(!view.isAccessibilityElement())
    #expect(view.frame == NSRect(x: 0, y: 0, width: DownloadFlightView.side, height: DownloadFlightView.side))
  }

  /// The window's content with a flight in it lays out soundly at its
  /// smallest and a large size.
  @Test func theOverlaysLayOutSoundlyWithAFlight() {
    point(at: NSPoint(x: 600, y: 500))
    flights.fly()
    #expect(overlays.downloadFlights.count == 1)
    expectSoundLayout(of: root, sizes: [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)])
  }

  /// Out of the window once the flight has ended: its animations'
  /// completion, or failing that the controller's wait, whichever comes
  /// first, ends it once.
  @Test func theGlyphLeavesAsItLands() async throws {
    point(at: NSPoint(x: 600, y: 500))
    let view = try #require(flights.fly())
    var finishes = 0
    view.onFinish = { finishes += 1 }
    await turns()
    #expect(clock.delays.contains(.seconds(M.duration + M.endMargin)))
    clock.run()
    await turns()
    #expect(view.superview == nil)
    #expect(overlays.downloadFlights.isEmpty)
    view.finish()
    #expect(finishes <= 1)
  }

  /// Ending a flight takes its view out and says so, once.
  @Test func aFlightEndsOnce() throws {
    point(at: NSPoint(x: 600, y: 500))
    let view = try #require(flights.fly())
    var finishes = 0
    view.onFinish = { finishes += 1 }
    view.finish()
    view.finish()
    #expect(view.superview == nil)
    #expect(finishes == 1)
  }

  /// Its first keyframe is just above the pointer, in the overlays' flipped
  /// coordinates, and its last on the button.
  @Test func theGlyphFliesFromThePointerToTheButton() throws {
    point(at: NSPoint(x: 600, y: 500))
    let view = try #require(flights.fly())
    let group = try #require(view.layer?.animation(forKey: DownloadFlightView.animationKey) as? CAAnimationGroup)
    let keyframes = try #require(group.animations?.first as? CAKeyframeAnimation)
    let values = try #require(keyframes.values as? [NSValue])
    func centre(_ value: NSValue) -> CGPoint {
      let side = DownloadFlightView.side / 2
      return CGPoint(x: side, y: side).applying(CATransform3DGetAffineTransform(value.caTransform3DValue))
    }
    let start = overlays.convert(NSPoint(x: 600 - M.startOffset.width, y: 500 + M.startOffset.height), from: nil)
    let first = try #require(values.first), last = try #require(values.last)
    #expect(abs(centre(first).x - start.x) < 0.01 && abs(centre(first).y - start.y) < 0.01)
    let landing = overlays.convert(controller.downloadFlightLanding.point, from: nil)
    #expect(abs(centre(last).x - landing.x) < 0.01 && abs(centre(last).y - landing.y) < 0.01)
  }

  // MARK: The controller (2.5)

  /// One download, one flight, and waits for the catch, as the glyph lands,
  /// and for the flight's end.
  /// An off-screen window's animations end at once, so the flights are
  /// counted as they start.
  @Test func oneDownloadFliesOnceAndIsCaught() async {
    point(at: NSPoint(x: 600, y: 500))
    browser.startDownload("a")
    #expect(overlays.downloadFlights.count == 1)
    await turns()
    #expect(Set(clock.delays) == [.seconds(M.duration - M.catchLead), .seconds(M.duration + M.endMargin)])
    #expect(clock.pending.count == 2)
    clock.run()
  }

  /// Two downloads, two flights and two waits for the catch.
  @Test func twoDownloadsFlyTwice() async {
    point(at: NSPoint(x: 600, y: 500))
    browser.startDownload("a")
    browser.startDownload("b")
    #expect(overlays.downloadFlights.count == 2)
    await turns()
    #expect(clock.delays.filter { $0 == .seconds(M.duration - M.catchLead) }.count == 2)
    clock.run()
  }

  /// Each flight's catch runs once its wait ends, and only then.
  @Test func eachFlightIsCaughtAsItLands() async {
    final class Count { var value = 0 }
    let catches = Count()
    let flights = DownloadFlightController(
      overlays: overlays, landing: { [controller] in controller.downloadFlightLanding },
      catchLanding: { catches.value += 1 })
    let clock = clock
    flights.wait = { delay in await withCheckedContinuation { clock.pending.append((delay, $0)) } }
    flights.windowShows = { _ in true }
    flights.reducesMotion = { false }
    flights.fly()
    flights.fly()
    await turns()
    #expect(catches.value == 0)
    clock.run()
    await turns()
    #expect(catches.value == 2)
  }

  /// With the sidebar hidden it flies to the leading edge at the button's
  /// height, and nothing catches it; revealed, it lands on the button.
  @Test func aHiddenSidebarFliesToTheEdgeWithNoCatch() async {
    controller.model.sidebar.isHidden = true
    settle()
    #expect(controller.downloadFlightLanding == .edge(CGPoint(x: 0, y: Metrics.Footer.height / 2)))
    browser.startDownload("a")
    #expect(overlays.downloadFlights.count == 1)
    await turns()
    #expect(clock.delays == [.seconds(M.duration + M.endMargin)])
    clock.run()
    controller.model.sidebar.isRevealed = true
    settle()
    #expect(controller.downloadFlightLanding.isOnButton)
  }

  /// A page in full screen hides the button: the edge.
  @Test func aPageInFullScreenFliesToTheEdge() {
    controller.model.isPageFullscreen = true
    settle()
    #expect(!controller.downloadFlightLanding.isOnButton)
  }

  /// The button's centre with the sidebar in place.
  @Test func itLandsOnTheButtonsCentre() throws {
    let landing = controller.downloadFlightLanding
    let button = try #require(controller.controlFrames[.downloads])
    let frame = controller.sidebar.view.convert(button, to: nil)
    #expect(landing == .button(CGPoint(x: frame.midX, y: frame.midY)))
  }

  /// Reduce Motion: no flight, and no catch.
  @Test func reduceMotionFliesNothing() async {
    flights.reducesMotion = { true }
    browser.startDownload("a")
    await turns()
    #expect(overlays.downloadFlights.isEmpty)
    #expect(clock.pending.isEmpty)
  }

  /// A window that isn't on screen flies nothing.
  @Test func aHiddenWindowFliesNothing() {
    flights.windowShows = { _ in false }
    browser.startDownload("a")
    #expect(overlays.downloadFlights.isEmpty)
  }

  /// A pointer outside the window starts the path outside its bounds.
  @Test func aPointerOutsideTheWindowStartsOutsideIt() throws {
    point(at: NSPoint(x: 1500, y: 1200))
    let view = try #require(flights.fly())
    let group = try #require(view.layer?.animation(forKey: DownloadFlightView.animationKey) as? CAAnimationGroup)
    let keyframes = try #require(group.animations?.first as? CAKeyframeAnimation)
    let first = try #require((keyframes.values as? [NSValue])?.first)
    let side = DownloadFlightView.side / 2
    let centre = CGPoint(x: side, y: side).applying(CATransform3DGetAffineTransform(first.caTransform3DValue))
    #expect(!overlays.bounds.contains(centre))
  }

  // MARK: The catch (2.4)

  /// The catch moves the glyph's layer only: the button's frame and size
  /// are the same before, during and after.
  @Test func theCatchLeavesTheButtonInPlace() async throws {
    let button = try #require(find("clair.downloads", in: root) as? DownloadsButtonView)
    let before = (button.frame, button.intrinsicContentSize)
    #expect(button.glyphLayer?.animation(forKey: DownloadsButtonView.catchKey) == nil)
    button.catchLanding()
    #expect(button.glyphLayer?.animation(forKey: DownloadsButtonView.catchKey) != nil)
    root.layoutSubtreeIfNeeded()
    #expect(button.frame == before.0 && button.intrinsicContentSize == before.1)
    try await Task.sleep(for: .milliseconds(600))
    root.layoutSubtreeIfNeeded()
    #expect(button.frame == before.0 && button.intrinsicContentSize == before.1)
  }

  /// The footer still lays out soundly with its glyph caught, at the
  /// narrowest sidebar and the widest.
  @Test func theFooterLaysOutSoundlyAfterACatch() {
    let footer = SidebarFooterView(model: controller.model, actions: controller)
    footer.catchDownloadLanding()
    expectSoundLayout(
      of: footer,
      sizes: [
        NSSize(width: SidebarState.widthRange.lowerBound, height: Metrics.Footer.height),
        NSSize(width: SidebarState.widthRange.upperBound, height: Metrics.Footer.height),
      ])
  }

  func find(_ identifier: String, in view: NSView) -> NSView? {
    if view.accessibilityIdentifier() == identifier { return view }
    for child in view.subviews { if let found = find(identifier, in: child) { return found } }
    return nil
  }
}
