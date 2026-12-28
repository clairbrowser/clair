// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// When the hidden sidebar is revealed over the page, and hidden again:
/// the pointer resting in the strip at the window's leading edge, or staying
/// beside the window, reveals it; leaving it hides it, unless something holds it
/// (`BrowserWindowModel.sidebarHold`). The delays match Arc's, as measured in
/// the `sidebar` spec's "The hidden sidebar's timing, as measured in Arc". It
/// only sets `model.sidebar.isRevealed`: the root view controller moves the
/// sidebar into its floating panel and slides it in and out.
///
/// The tracking area is the root view's, owned by this controller, which
/// gets its events.
final class SidebarRevealController: NSResponder {
  /// How long the pointer rests in the edge strip before the sidebar
  /// reveals: 60 ms without a move there, even one that goes nowhere. The
  /// sidebar's first frame shows about 90 ms after this wait, so it shows
  /// when Arc's does (`tests/probe/tools/reveal.swift` times both). Counting
  /// from the pointer's arrival instead revealed the sidebar by accident, with
  /// the window against the screen's edge, for a pointer passing along it.
  /// Tests lengthen it.
  var revealDelay: Duration = .milliseconds(60)
  /// How long the pointer rests beside the window before the sidebar
  /// reveals: 55 ms without a move, so that it shows when Arc's does.
  static let revealRest: Duration = .milliseconds(55)
  /// How long after the pointer crosses the window's edge the sidebar
  /// reveals when the pointer never rests: a hand that overshoots the edge
  /// keeps moving, and waiting for it to stop missed the reveal altogether.
  /// Arc's shows about 228 ms after the crossing, however fast the pointer
  /// goes, so one thrown past the area in less time doesn't reveal it.
  static let revealWhileMoving: Duration = .milliseconds(130)
  /// How long a revealed sidebar stays after the pointer leaves it: no time,
  /// as in Arc, whose sidebar is on its way out about 50 ms later.
  static let concealDelay: Duration = .zero
  /// The area left of the window that counts as the edge strip, as in
  /// Arc: 50 pt, or 250 pt while the pointer was last in the window or is
  /// already in the area, so overshooting the strip still reveals. Measured
  /// in Arc: 250 pt reveals and 260 pt doesn't; arriving from elsewhere, 45 pt
  /// reveals and 100 pt doesn't.
  static let overshootWidth: CGFloat = 50
  static let wideOvershootWidth: CGFloat = 250
  /// The strip at the window's leading edge that reveals a hidden sidebar,
  /// narrower than the inset beside the card: 6 pt, as Arc's. A rect leaves
  /// out its far edge, so it's a little wider, for a pointer 6 pt from the
  /// edge to count; in Arc, 5.9 pt reveals and 6 pt just doesn't.
  static let revealStripWidth: CGFloat = 6.1
  /// How far past its trailing edge the pointer may go, onto the page, before
  /// a revealed sidebar hides, however long it stays there: Arc's, whose
  /// sidebar ends 211 pt from the window's edge and hides from 286 pt.
  static let stayWidth: CGFloat = 75

  private let model: BrowserWindowModel
  /// The root view, whose tracking area this is.
  private weak var view: NSView?
  /// Where the revealed sidebar rests, in the root view's coordinates.
  private let restingFrame: () -> CGRect

  /// The reveal or the conceal on its way, which tests wait for.
  private(set) var revealTask: Task<Void, Never>?
  /// Whether `revealTask` reveals (rather than conceals) the sidebar.
  private var revealTaskReveals = false
  /// When the reveal under way is due, or nil with none. Tests read it, so
  /// what restarts a wait doesn't depend on how fast the machine is.
  private(set) var revealsAt: ContinuousClock.Instant?
  private var revealTrackingArea: NSTrackingArea?
  /// Watch the pointer while the sidebar is hidden and the window is key:
  /// outside the window, the tracking areas say nothing.
  private let overshootMonitors = EventMonitors()
  /// The window's key and close notifications, which start and stop them.
  private var windowObservers: [NSObjectProtocol] = []
  /// Whether the area beside the window is wide: the pointer was last in the
  /// window or in the area.
  private var overshootIsWide = false
  /// When the pointer arrived in the area beside the window, or nil while it
  /// isn't there.
  private var besideWindowSince: ContinuousClock.Instant?
  /// Where the pointer was last seen beside the window, so a move that goes
  /// nowhere, as against the screen's edge, doesn't start the rest over.
  private var lastPointBesideWindow: NSPoint?
  /// What held the revealed sidebar when it was last looked at.
  private var hold: SidebarHold?
  /// Whether the revealed sidebar is held where it is, as while its edge is
  /// dragged: nothing conceals it meanwhile, wherever the pointer goes.
  /// Letting go looks where the pointer is, and conceals the sidebar if it's
  /// outside the tracking area: the area only reports a pointer as it enters
  /// or leaves, so a sidebar left revealed with the pointer already outside
  /// would stay.
  var isHeld = false {
    didSet {
      if oldValue, !isHeld { checkPointer() }
    }
  }
  /// Whether the window is key, which tests replace: theirs never is.
  var windowIsKey: (NSWindow) -> Bool = { $0.isKeyWindow }
  /// Where the pointer is in a window, in its coordinates, which tests
  /// replace: theirs is wherever the machine's happens to be.
  var pointerInWindow: (NSWindow) -> NSPoint = { $0.mouseLocationOutsideOfEventStream }
  /// Reveals the sidebar for what holds it out, and looks again where the
  /// pointer is once nothing does.
  private var holdEffect: ModelEffect?

  init(model: BrowserWindowModel, view: NSView, restingFrame: @escaping () -> CGRect) {
    self.model = model
    self.view = view
    self.restingFrame = restingFrame
    super.init()
    holdEffect = ModelEffect(starts: false) { [weak self] in self?.followHold() }
    // A turn later: a new window has no tab until the engine gives it one.
    RunLoop.main.perform(inModes: [.common]) { [weak self] in
      MainActor.assumeIsolated { self?.holdEffect?.start() }
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  isolated deinit {
    revealTask?.cancel()
    windowObservers.forEach(NotificationCenter.default.removeObserver)
  }

  /// Follows what holds the sidebar out, a turn after it changes: it brings a
  /// hidden sidebar out for as long as it lasts, and once nothing holds it,
  /// the sidebar goes in if the pointer has left. A window that gets its tab
  /// before it's on the screen puts it in at once, so that none of this shows.
  private func followHold() {
    let hold = model.sidebarHold
    let sidebar = model.sidebar
    if hold?.revealsSidebar == true, sidebar.isHidden, !sidebar.isRevealed, !model.isPageFullscreen {
      cancelRevealTask()
      model.sidebar.isRevealed = true
    }
    let released = self.hold
    self.hold = hold
    guard let released, hold == nil else { return }
    if released == .noTab, view?.window?.isVisible != true {
      model.sidebar.isRevealed = false
    } else {
      checkPointer()
    }
  }

  private func cancelRevealTask() {
    revealTask?.cancel()
    revealTask = nil
    revealsAt = nil
  }

  // MARK: The tracking area

  /// The area that reveals the hidden sidebar, or hides it again once the
  /// pointer leaves; nil while the sidebar shows.
  private var revealTrackingRect: CGRect? {
    guard let view, model.sidebar.isHidden, !model.isPageFullscreen else { return nil }
    guard model.sidebar.isRevealed else {
      return CGRect(x: 0, y: 0, width: Self.revealStripWidth, height: view.bounds.height)
    }
    var rect = restingFrame().insetBy(dx: -8, dy: -8)
    rect.size.width += Self.stayWidth - 8
    return rect
  }

  /// Replaces the tracking area only when its rect changes: a new area starts
  /// with the pointer outside, so rebuilding it on every layout would lose an
  /// entry already under way. The root view calls it after each layout.
  func updateTracking() {
    guard let view else { return }
    let rect = revealTrackingRect
    guard rect != revealTrackingArea?.rect else { return }
    if let revealTrackingArea {
      view.removeTrackingArea(revealTrackingArea)
    }
    revealTrackingArea = nil
    guard let rect else {
      updateOvershootMonitoring()
      return
    }
    let area = NSTrackingArea(
      rect: rect, options: [.mouseEnteredAndExited, .mouseMoved, .activeInKeyWindow], owner: self)
    view.addTrackingArea(area)
    revealTrackingArea = area
    updateOvershootMonitoring()
    checkPointer()
  }

  /// The root view's `updateTrackingAreas`.
  func trackingAreasChanged() {
    if let revealTrackingArea {
      view?.removeTrackingArea(revealTrackingArea)
      self.revealTrackingArea = nil
    }
    updateTracking()
  }

  /// A new tracking area doesn't report a pointer already inside it, so look
  /// where the pointer is: inside the area reveals, outside it conceals.
  private func checkPointer() {
    guard let view, let window = view.window, let rect = revealTrackingArea?.rect else { return }
    if rect.contains(view.convert(pointerInWindow(window), from: nil)) {
      startReveal()
    } else if isInOvershootZone(NSEvent.mouseLocation) {
      // Beside the window's leading edge: still in.
      startReveal(after: Self.revealRest)
    } else if model.sidebar.isRevealed {
      startConceal()
    }
  }

  // AppKit can still report an area this controller has replaced, such as
  // the strip's exit once the revealed sidebar's area takes over; only the
  // current area counts.
  override func mouseEntered(with event: NSEvent) {
    guard event.trackingArea === revealTrackingArea else { return }
    startReveal()
  }

  // A move in the edge strip starts the wait over, even one that goes nowhere: the
  // sidebar reveals once the pointer rests there. A mouse move carries no tracking area (asking for one
  // throws), so look where the pointer is.
  override func mouseMoved(with event: NSEvent) {
    guard let view, let rect = revealTrackingArea?.rect, rect.contains(view.convert(event.locationInWindow, from: nil))
    else { return }
    restartReveal(after: revealDelay)
  }

  override func mouseExited(with event: NSEvent) {
    guard event.trackingArea === revealTrackingArea else { return }
    // Out through the window's left edge, as when the pointer overshoots
    // the strip: the area beside the window still counts, as in Arc. The
    // pointer comes from the window, so the area is wide. Where it left,
    // not where it is by now: a slow exit can still be on the edge, and a
    // fast one already far out.
    overshootIsWide = true
    let exit = view?.window.map { $0.convertPoint(toScreen: event.locationInWindow) } ?? NSEvent.mouseLocation
    if isInOvershootZone(exit) {
      pointerMovedBesideWindow(to: exit)
    } else {
      startConceal()
    }
  }

  // MARK: Overshoot (Arc's reveal from beside the window)

  /// Whether a point on screen is in the area left of the key window, level
  /// with it. A point on the window's left edge counts: that's where a
  /// pointer leaving through it is last seen.
  func isInOvershootZone(_ point: NSPoint) -> Bool {
    guard let window = view?.window, windowIsKey(window), revealTrackingArea != nil else { return false }
    let frame = window.frame
    let width = overshootIsWide ? Self.wideOvershootWidth : Self.overshootWidth
    return point.x <= frame.minX && point.x >= frame.minX - width
      && point.y >= frame.minY && point.y <= frame.maxY
  }

  /// Follows the pointer only while the sidebar is hidden and the window is
  /// key, so a window in the background costs nothing on mouse moves.
  private func updateOvershootMonitoring() {
    if revealTrackingArea != nil, view?.window?.isKeyWindow == true {
      startOvershoot()
    } else {
      stopOvershoot()
    }
  }

  /// A local monitor, as Arc uses: the key window keeps getting mouse moves
  /// while the pointer is outside it (measured: every move beside the window,
  /// about 8 ms after it, and pages get no extra `mousemove`). The monitor
  /// only runs while the window is key, so Clair is the active app and no
  /// global monitor is needed. Moves only, not drags, as with the strip: a
  /// drag past the edge, such as a text selection, doesn't reveal the sidebar.
  private func startOvershoot() {
    guard overshootMonitors.isEmpty else { return }
    overshootMonitors.add(
      NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { [weak self] event in
        MainActor.assumeIsolated { self?.pointerMoved(to: NSEvent.mouseLocation) }
        return event
      })
  }

  private func stopOvershoot() {
    overshootMonitors.removeAll()
    overshootIsWide = false
    besideWindowSince = nil
    lastPointBesideWindow = nil
  }

  /// The root view moved to `window`, or out of its window with nil.
  func viewMoved(to window: NSWindow?) {
    windowObservers.forEach(NotificationCenter.default.removeObserver)
    windowObservers = []
    guard let window else {
      stopOvershoot()
      return
    }
    let center = NotificationCenter.default
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      windowObservers.append(
        center.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated { self?.updateOvershootMonitoring() }
        })
    }
    windowObservers.append(
      center.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated { self?.stopOvershoot() }
      })
    updateOvershootMonitoring()
  }

  /// The pointer moved, in the window or out of it, to `point` on screen.
  func pointerMoved(to point: NSPoint) {
    guard let window = view?.window else { return }
    if window.frame.contains(point) {
      // In the window, its tracking areas decide; the area beside it widens.
      overshootIsWide = true
      guard besideWindowSince != nil else { return }
      // Back in from beside it, where no tracking area may have seen the
      // pointer: a single move can take it past the edge strip, or past the
      // revealed sidebar.
      if let view, let rect = revealTrackingArea?.rect,
        rect.contains(view.convert(window.convertPoint(fromScreen: point), from: nil))
      {
        restartReveal(after: revealDelay)
      } else {
        startConceal()
      }
      besideWindowSince = nil
      lastPointBesideWindow = nil
      return
    }
    if isInOvershootZone(point) {
      pointerMovedBesideWindow(to: point)
      return
    }
    overshootIsWide = false
    lastPointBesideWindow = nil
    if besideWindowSince != nil {
      besideWindowSince = nil
      startConceal()
    }
  }

  /// The pointer is at `point` beside the window: reveal once it rests, or
  /// has been there for `revealWhileMoving`. A move that goes nowhere doesn't
  /// start the rest over.
  private func pointerMovedBesideWindow(to point: NSPoint) {
    overshootIsWide = true
    let now = ContinuousClock.now
    let since = besideWindowSince ?? now
    besideWindowSince = since
    guard point != lastPointBesideWindow else {
      startReveal(after: Self.revealRest)
      return
    }
    lastPointBesideWindow = point
    restartReveal(after: min(Self.revealRest, max(.zero, since + Self.revealWhileMoving - now)))
  }

  // MARK: Revealing and concealing

  /// Reveals the sidebar after `delay`: in the edge strip, a rest; beside the
  /// window, a rest or what's left of `revealWhileMoving`. Asking again while that wait is
  /// under way doesn't restart it: the tracking area is rebuilt whenever the
  /// window lays out, which could otherwise put the reveal off for good.
  private func startReveal(after delay: Duration? = nil) {
    let delay = delay ?? revealDelay
    guard model.sidebar.isHidden else { return }
    if revealTask != nil, revealTaskReveals { return }
    revealTask?.cancel()
    revealTask = nil
    guard !model.sidebar.isRevealed else { return }
    revealTaskReveals = true
    revealsAt = .now + delay
    revealTask = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled, let self else { return }
      self.revealTask = nil
      self.revealsAt = nil
      self.model.sidebar.isRevealed = true
    }
  }

  /// The pointer moved in the edge strip or beside the window: wait anew. Only
  /// moves restart the wait, not layout, which rebuilds the tracking area and
  /// asks `startReveal` again.
  private func restartReveal(after delay: Duration) {
    if revealTask != nil, revealTaskReveals { cancelRevealTask() }
    startReveal(after: delay)
  }

  private func startConceal() {
    guard model.sidebarHold == nil, !isHeld else { return }
    if revealTask != nil, !revealTaskReveals { return }
    cancelRevealTask()
    guard model.sidebar.isRevealed else { return }
    revealTaskReveals = false
    revealTask = Task { [weak self] in
      try? await Task.sleep(for: Self.concealDelay)
      guard !Task.isCancelled, let self else { return }
      self.revealTask = nil
      guard self.model.sidebarHold == nil, !self.isHeld else { return }
      self.model.sidebar.isRevealed = false
    }
  }
}
