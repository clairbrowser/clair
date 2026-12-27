// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Where a popover hangs: an invisible view laid over a button, which shows a
/// transient `NSPopover` while `wants()` holds and it's in a window and not
/// hidden. Its owner sets its frame.
///
/// `wants()` may read the model: the view follows what it reads, from a
/// `ModelEffect` while it's in a window, since showing a popover isn't
/// layout. When the popover goes because the person closed it, because the
/// view was hidden or because it left its window, `closed()` tells the model,
/// once, unless `wants()` no longer holds by then. When `wants()` stops
/// holding, the popover closes without it. When what `shows()` names changes
/// while it's wanted, a popover with the new content takes the old one's place.
///
/// With a `motion`, the popover grows from its arrow's tip as it shows and
/// shrinks back there as it goes, as Arc's do, or shows and goes at once with
/// Reduce Motion. `NSPopover`'s own animation can only be turned off, so the
/// view moves the popover's window itself, and refuses the popover's asking to
/// close, tells the model, and closes it once it has shrunk: its surface, its
/// arrow, the keyboard and what closes it stay the system's.
///
/// While the popover shows, the view is an accessibility element, so that
/// AppKit lists the popover in it, after the controls before it, where the
/// runtime tests and `compare.sh` read it; otherwise AppKit lists it at the
/// window's end. A button can't hold it: `IconButton` answers no children.
final class PopoverAnchorView: NSView, NSPopoverDelegate {
  private let edge: NSRectEdge
  private let wants: () -> Bool
  private let shows: () -> AnyHashable?
  private let content: () -> NSViewController
  private let closed: () -> Void
  private let gone: () -> Void
  private let motion: PopoverMotion?
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
  /// The popover's growing in, while it lasts.
  private(set) var appearing: PopoverAnimation?
  /// The popovers shrinking away, each closed as its animation ends.
  private(set) var leaving: [PopoverAnimation] = []
  /// Follows `wants()` while the view is in a window. What showing the
  /// popover lays out and reads isn't followed.
  private lazy var effect = ModelEffect(starts: false) { [weak self] in
    guard let self else { return }
    _ = self.wants()
    _ = self.shows()
    ModelEffect.untracked { [weak self] in self?.update() }
  }

  /// What the popover shows, as `shows()` named it.
  private var shown: AnyHashable?

  /// The popover, while it shows.
  private(set) var popover: NSPopover? {
    didSet { if popover !== oldValue { NSAccessibility.post(element: self, notification: .layoutChanged) } }
  }

  /// - Parameters:
  ///   - edge: the anchor's edge the popover shows from.
  ///   - wants: whether the popover should show here.
  ///   - shows: names what it shows, for a popover with more than one content.
  ///   - content: the popover's content, made each time it shows.
  ///   - closed: tells the model the popover went.
  ///   - gone: runs once a popover is off the screen, with none in its place,
  ///     and has given the keyboard back.
  ///   - motion: how it comes and goes, in place of the system's animation.
  init(
    edge: NSRectEdge, wants: @escaping () -> Bool, shows: @escaping () -> AnyHashable? = { nil },
    motion: PopoverMotion? = nil, content: @escaping () -> NSViewController, closed: @escaping () -> Void,
    gone: @escaping () -> Void = {}
  ) {
    self.edge = edge
    self.wants = wants
    self.shows = shows
    self.content = content
    self.closed = closed
    self.gone = gone
    self.motion = motion
    super.init(frame: .zero)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  override func isAccessibilityElement() -> Bool { popover != nil }
  override func accessibilityRole() -> NSAccessibility.Role? { .group }
  override func accessibilityRoleDescription() -> String? { "" }
  override func isAccessibilityEnabled() -> Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    if window != nil {
      effect.start()
    } else {
      effect.stop()
      close(acknowledging: true)
    }
  }

  /// The view, or a view it's in, was hidden.
  override func viewDidHide() {
    super.viewDidHide()
    close(acknowledging: true)
  }

  override func viewDidUnhide() {
    super.viewDidUnhide()
    update()
  }

  /// Shows the popover while it's wanted here, or closes it.
  private func update() {
    guard wants(), window != nil, !isHiddenOrHasHiddenAncestor else {
      // The model closed it, or another presenter takes it over.
      close(acknowledging: false)
      return
    }
    let content = shows()
    guard popover == nil || content != shown else { return }
    close(acknowledging: false)
    shown = content
    let popover = NSPopover()
    popover.behavior = .transient
    if motion != nil { popover.animates = false }
    popover.delegate = self
    popover.contentViewController = self.content()
    self.popover = popover
    // Once the owner has laid out the anchor where it shows.
    superview?.layoutSubtreeIfNeeded()
    popover.show(relativeTo: bounds, of: self, preferredEdge: edge)
    grow(popover)
  }

  /// Closes the popover. Unless the model closed it, the model learns it's
  /// closed: left open, its flag would keep the button from taking clicks.
  private func close(acknowledging: Bool) {
    guard let popover else { return }
    self.popover = nil
    leave(popover)
    if acknowledging { acknowledgeClosed() }
  }

  /// After the anchor went away: tells the model on the next turn of the run
  /// loop, outside the layout or teardown that closed the popover, unless it
  /// no longer wants it here by then, or the anchor, shown again meanwhile,
  /// has shown it again. A hidden anchor or one out of its window shows
  /// nothing in between. The block holds the anchor until then, so the model
  /// learns it also when the anchor's owner has let it go.
  private func acknowledgeClosed() {
    RunLoop.main.perform(inModes: [.common]) { [self] in
      MainActor.assumeIsolated {
        guard popover == nil, wants() else { return }
        closed()
      }
    }
  }

  /// The person closed it: the model learns at once, so that no update of
  /// the anchor shows it again from the same request.
  func popoverDidClose(_ notification: Notification) {
    if let closed = notification.object as? NSPopover, closed === popover {
      appearing?.stop()
      appearing = nil
      popover = nil
      if wants() { self.closed() }
    }
    if popover == nil { gone() }
  }

  // MARK: The motion

  private var moves: Bool { motion != nil && !reducesMotion() }

  /// Before the popover's window is on the screen, so that no frame shows it
  /// whole before it grows.
  func popoverWillShow(_ notification: Notification) {
    guard moves, let popover = notification.object as? NSPopover else { return }
    popover.contentViewController?.view.window?.alphaValue = 0
  }

  /// A click outside, Esc or another app coming forward: a popover that moves
  /// shrinks away first, and the model learns as it starts to. One shrinking
  /// away already closes at its end.
  func popoverShouldClose(_ popover: NSPopover) -> Bool {
    guard moves else { return true }
    guard popover === self.popover else { return false }
    self.popover = nil
    leave(popover)
    if wants() { closed() }
    return false
  }

  private func grow(_ popover: NSPopover) {
    guard moves, let animation = animation(of: popover, showing: true, from: 0) else { return }
    animation.onEnd = { [weak self, weak animation] in
      guard let self, self.appearing === animation else { return }
      self.appearing = nil
    }
    appearing = animation
    animation.start()
  }

  /// Closes `popover` once it has shrunk away, from where its growing in had
  /// got to, taking no clicks meanwhile; or at once.
  private func leave(_ popover: NSPopover) {
    let shown = appearing?.shown ?? 1
    appearing?.stop()
    appearing = nil
    guard moves, window != nil, let animation = animation(of: popover, showing: false, from: shown) else {
      popover.close()
      return
    }
    animation.panel.ignoresMouseEvents = true
    animation.onEnd = { [weak self, weak animation] in
      popover.close()
      self?.leaving.removeAll { $0 === animation }
    }
    leaving.append(animation)
    animation.start()
  }

  /// The animation of the popover's window and of all that's in its frame,
  /// the view around its content, which draws the surface and the arrow.
  private func animation(of popover: NSPopover, showing: Bool, from: CGFloat) -> PopoverAnimation? {
    guard let motion, let panel = popover.contentViewController?.view.window, let content = panel.contentView,
      let window
    else { return nil }
    let anchor = window.convertToScreen(convert(bounds, to: nil))
    return PopoverAnimation(
      motion, panel: panel, view: content.superview ?? content,
      anchor: PopoverMotion.tip(of: panel.frame, pointingAt: anchor), showing: showing, from: from)
  }
}
