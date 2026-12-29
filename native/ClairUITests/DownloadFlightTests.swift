// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The download's flight to the downloads button: the path and the glyph's
/// sizes as pure functions, where it lands, its view, the button's catch, and
/// when the window flies one.
@MainActor
struct DownloadFlightPathTests {
  typealias M = Metrics.DownloadFlight

  /// The button's centre in a 1200 × 900 window, and a pointer on the page.
  let button = CGPoint(x: 24, y: 25)
  let pointer = CGPoint(x: 700, y: 500)

  func close(_ a: CGFloat, _ b: CGFloat, within tolerance: CGFloat = 0.001) -> Bool {
    abs(a - b) <= tolerance
  }

  func flight(from start: CGPoint) -> DownloadFlight { DownloadFlight(start: start, landing: button, end: .below(0)) }

  /// From the pointer itself, over a top `rise` above the higher end, with the
  /// pointer above the button and below it, onto the button's centre.
  @Test(arguments: [CGPoint(x: 700, y: 500), CGPoint(x: 700, y: 10)])
  func thePathTopsRiseAboveTheHigherPoint(pointer: CGPoint) {
    let flight = flight(from: pointer)
    let higher = max(pointer.y, button.y)
    #expect(close(flight.position(at: 0).x, pointer.x) && close(flight.position(at: 0).y, pointer.y))
    let samples = (0...1000).map { flight.position(at: flight.duration * CGFloat($0) / 1000).y }
    #expect(close(samples.max() ?? 0, higher + M.rise, within: 0.01))
    let landed = flight.position(at: flight.landingTime)
    #expect(close(landed.x, button.x) && close(landed.y, button.y))
  }

  /// A longer drop takes longer: about 1.1 s from the top of a tall window. It goes
  /// on through the button until none of it is in the window.
  @Test func itFallsThroughTheButtonAndOut() {
    let tall = DownloadFlight(start: CGPoint(x: 700, y: 1060), landing: button, end: .below(0))
    #expect(close(tall.landingTime, 1.18, within: 0.03))
    #expect(flight(from: pointer).landingTime < tall.landingTime)
    #expect(tall.duration > tall.landingTime)
    #expect(tall.position(at: tall.duration).y + tall.size(at: tall.duration) / 2 <= 0)
  }

  /// 32 pt as it starts, 48 at the top of the path, 10 at the button or the size it
  /// lands at, and never bigger than at the top.
  @Test func theSizePeaksAtTheTop() {
    let flight = flight(from: pointer)
    #expect(flight.size(at: 0) == M.startSize)
    #expect(close(flight.size(at: flight.topTime), M.topSize))
    #expect(close(flight.size(at: flight.landingTime), M.landingSize))
    #expect(flight.size(at: 10) == M.smallestSize)
    let landing = DownloadFlight(start: pointer, landing: button, end: .landed(size: 21))
    #expect(close(landing.size(at: landing.duration), 21) && landing.duration == landing.landingTime)
  }

  /// It leans the same way whichever way it flies, and is upright by halfway.
  @Test func itTurnsUprightByHalfway() {
    for landing in [button, CGPoint(x: 1176, y: 25)] {
      let flight = DownloadFlight(start: pointer, landing: landing, end: .below(0))
      #expect(flight.turn(at: 0) == 45)
      #expect(close(flight.turn(at: flight.landingTime / 4), 22.5))
      #expect(flight.turn(at: flight.landingTime / 2) == 0)
    }
  }

  // MARK: Where it lands

  /// On the button while the sidebar shows it, on one over the page while it's
  /// hidden, and nowhere over a page in full screen.
  @Test func itLandsWhereThereIsAButton() {
    let frame = CGRect(x: 8, y: 9, width: 32, height: 32)
    func landing(sidebar: Bool, fullscreen: Bool = false, frame: CGRect? = frame) -> DownloadLanding {
      .resolve(buttonFrame: frame, sidebarShows: sidebar, pageFullscreen: fullscreen)
    }
    #expect(landing(sidebar: true) == .button(button))
    #expect(landing(sidebar: false) == .page)
    #expect(landing(sidebar: true, frame: nil) == .page)
    #expect(landing(sidebar: true, fullscreen: true) == .nothing)
  }
}

/// The flight in a window: its view, the button's catch, and when the window
/// flies one.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct DownloadFlightWindowTests {
  typealias M = Metrics.DownloadFlight

  let browser = FakeBrowser()
  let controller: BrowserWindowController
  /// The waits for the catch the test clock holds, until it runs them.
  final class Clock {
    var pending: [(delay: Duration, resume: CheckedContinuation<Void, Never>)] = []
    var delays: [Duration] { pending.map(\.delay) }
    /// Ends the waits of `delay`, or all of them.
    func run(_ delay: Duration? = nil) {
      let due = pending.filter { delay == nil || $0.delay == delay }
      pending.removeAll { delay == nil || $0.delay == delay }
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
      browser: browser, spaces: browser.spaces, preferences: SidebarPreferences(defaults: defaults),
      downloadsTipPreference: DownloadsTipPreference(defaults: defaults))
    // The tip has a test of its own.
    DownloadsTipPreference(defaults: defaults).hasShown = true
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
      runLoopTurn()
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

  // MARK: The view

  /// It takes no clicks, isn't an accessibility element, and sits at the
  /// overlays' top-left corner at its own size.
  @Test func theGlyphTakesNoClicks() throws {
    point(at: NSPoint(x: 600, y: 500))
    let view = try #require(flights.downloadStarted(fromPage: true))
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
    flights.downloadStarted(fromPage: true)
    #expect(overlays.downloadFlights.count == 1)
    expectSoundLayout(of: root, sizes: [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)])
  }

  /// Out of the window once the flight has ended: its animations'
  /// completion, or failing that the controller's wait, whichever comes
  /// first, ends it once.
  @Test func theGlyphLeavesAsItLands() async throws {
    point(at: NSPoint(x: 600, y: 500))
    let view = try #require(flights.downloadStarted(fromPage: true))
    var finishes = 0
    view.onFinish = { finishes += 1 }
    await turns()
    #expect(clock.delays.count == 2)
    clock.run()
    await turns()
    #expect(view.superview == nil)
    #expect(overlays.downloadFlights.isEmpty)
    view.finish()
    #expect(finishes <= 1)
  }

  /// The centres its keyframes put it at, in the overlays' flipped coordinates.
  private func centres(of view: DownloadFlightView) throws -> [CGPoint] {
    let group = try #require(view.layer?.animation(forKey: DownloadFlightView.animationKey) as? CAAnimationGroup)
    let keyframes = try #require(group.animations?.first as? CAKeyframeAnimation)
    let side = DownloadFlightView.side / 2
    return try #require(keyframes.values as? [NSValue]).map {
      CGPoint(x: side, y: side).applying(CATransform3DGetAffineTransform($0.caTransform3DValue))
    }
  }

  /// Its first keyframe is at the pointer, and its last below the window.
  @Test func theGlyphFliesFromThePointerAndOut() throws {
    point(at: NSPoint(x: 600, y: 500))
    let view = try #require(flights.downloadStarted(fromPage: true))
    let centres = try centres(of: view)
    let start = overlays.convert(NSPoint(x: 600, y: 500), from: nil)
    let first = try #require(centres.first), last = try #require(centres.last)
    #expect(abs(first.x - start.x) < 0.01 && abs(first.y - start.y) < 0.01)
    #expect(last.y > overlays.bounds.maxY)
  }

  // MARK: The controller

  /// One download, one flight, and waits for the catch, as the glyph lands,
  /// and for the flight's end; two downloads, two of each.
  /// An off-screen window's animations end at once, so the flights are
  /// counted as they start.
  @Test func eachDownloadFliesOnceAndIsCaught() async {
    final class Count { var value = 0 }
    let catches = Count()
    let flights = DownloadFlightController(
      overlays: overlays, landing: { [controller] in controller.downloadLanding },
      catchLanding: { catches.value += 1 }, landingClicked: {})
    let clock = clock
    flights.wait = { delay in await withCheckedContinuation { clock.pending.append((delay, $0)) } }
    flights.windowShows = { _ in true }
    flights.reducesMotion = { false }
    for count in 1...2 {
      flights.downloadStarted(fromPage: true)
      #expect(overlays.downloadFlights.count == count)
    }
    await turns()
    #expect(clock.pending.count == 4 && catches.value == 0)
    clock.run()
    await turns()
    #expect(catches.value == 2)
  }

  /// A download an address started isn't thrown from the pointer: the button
  /// catches it at once.
  @Test func anAddresssDownloadOnlyLands() throws {
    let button = try #require(find("clair.downloads", in: root) as? DownloadsButtonView)
    browser.startDownload("a", fromPage: false)
    #expect(overlays.downloadFlights.isEmpty)
    #expect(button.glyphLayer?.animation(forKey: DownloadsButtonView.catchKey) != nil)
  }

  /// With the sidebar hidden, a button comes in over the page's bottom corner, the
  /// glyph lands on it, and it leaves a while later. A second download keeps it.
  /// Revealed, the sidebar's own button catches the glyph.
  @Test func aHiddenSidebarsDownloadLandsOnThePage() async throws {
    controller.model.sidebar.isHidden = true
    settle()
    #expect(controller.downloadLanding == .page)
    browser.startDownload("a")
    let landing = try #require(overlays.downloadLanding)
    landing.animated = false
    // Before a turn of the run loop, which ends an off-screen window's animations.
    let glyph = try #require(overlays.downloadFlights.first)
    let last = try #require(centres(of: glyph).last)
    let point = overlays.convert(landing.landingPoint, from: nil)
    #expect(abs(last.x - point.x) < 0.01 && abs(last.y - point.y) < 0.01)
    settle()
    let card = controller.pageArea.card
    let page = overlays.convert(card.bounds, from: card)
    #expect(landing.frame.minX == page.minX && landing.frame.maxY == page.maxY)
    #expect(landing.button.frame.size == NSSize(width: 46, height: 46))
    #expect(!landing.showsLanded)
    await turns()
    // It has landed; another starts before the button leaves.
    clock.run()
    await turns()
    #expect(landing.showsLanded)
    browser.startDownload("b", fromPage: false)
    #expect(overlays.downloadLanding === landing)
    await turns()
    clock.run()
    await turns()
    #expect(overlays.downloadLanding === landing)
    clock.run()
    await turns()
    #expect(overlays.downloadLanding == nil && landing.superview == nil)
    controller.model.sidebar.isRevealed = true
    settle()
    if case .button = controller.downloadLanding {} else { Issue.record("The revealed sidebar's button isn't used") }
  }

  /// The window's content lays out soundly with the button over the page, at its
  /// smallest and a large size, and the button goes as a page takes the whole screen.
  /// On its way in, where it will be takes no click.
  @Test func theButtonOverThePageLaysOutSoundly() throws {
    controller.model.sidebar.isHidden = true
    settle()
    let landing = overlays.showDownloadLanding(animated: true)
    root.layoutSubtreeIfNeeded()
    let middle = landing.convert(NSPoint(x: landing.button.frame.midX, y: landing.button.frame.midY), to: overlays)
    #expect(landing.hitTest(middle) == nil)
    expectSoundLayout(of: root, sizes: [NSSize(width: 500, height: 300), NSSize(width: 2000, height: 1400)])
    #expect(!landing.isHidden)
    controller.model.isPageFullscreen = true
    root.layoutSubtreeIfNeeded()
    #expect(landing.isHidden)
  }

  /// It leaves a while after the last landing, whichever download started last: one
  /// thrown from close by lands before an earlier one from afar.
  @Test func theButtonWaitsForTheLastLanding() async {
    let landing = DownloadLandingView()
    landing.animated = false
    var hasLeft = false
    landing.onLeft = { hasLeft = true }
    let clock = clock
    let wait: (Duration) async -> Void = { delay in
      await withCheckedContinuation { clock.pending.append((delay, $0)) }
    }
    landing.land(after: 1.2, wait: wait)
    landing.land(after: 0.6, wait: wait)
    await turns()
    clock.run(.seconds(0.6))
    await turns()
    clock.run(.seconds(2))
    await turns()
    #expect(landing.showsLanded && !hasLeft)
    clock.run(.seconds(1.2))
    await turns()
    #expect(!hasLeft)
    clock.run(.seconds(2))
    await turns()
    #expect(hasLeft)
  }

  /// A page in full screen keeps the whole screen.
  @Test func aPageInFullScreenShowsNothing() {
    controller.model.isPageFullscreen = true
    settle()
    browser.startDownload("a")
    #expect(overlays.downloadFlights.isEmpty && overlays.downloadLanding == nil)
  }

  /// The button's centre with the sidebar in place.
  @Test func itLandsOnTheButtonsCentre() throws {
    let landing = controller.downloadLanding
    let button = try #require(controller.controlFrames[.downloads])
    let frame = controller.sidebar.view.convert(button, to: nil)
    #expect(landing == .button(CGPoint(x: frame.midX, y: frame.midY)))
  }

  /// Reduce Motion: no flight, and no catch. Over the page the button is there at
  /// once, with the download on it.
  @Test func reduceMotionFliesNothing() async throws {
    flights.reducesMotion = { true }
    browser.startDownload("a")
    await turns()
    #expect(overlays.downloadFlights.isEmpty)
    #expect(clock.pending.isEmpty)
    controller.model.sidebar.isHidden = true
    settle()
    browser.startDownload("b")
    let landing = try #require(overlays.downloadLanding)
    #expect(landing.layer?.animation(forKey: DownloadLandingView.slideKey) == nil)
    await turns()
    #expect(clock.delays == [.zero])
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
    let view = try #require(flights.downloadStarted(fromPage: true))
    let first = try #require(centres(of: view).first)
    #expect(!overlays.bounds.contains(first))
  }

  // MARK: The catch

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

  func find(_ identifier: String, in view: NSView) -> NSView? {
    if view.accessibilityIdentifier() == identifier { return view }
    for child in view.subviews { if let found = find(identifier, in: child) { return found } }
    return nil
  }
}
