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
/// It opens and closes with the system's own animation, growing out of its
/// arrow's tip and shrinking back there, or at once with Reduce Motion.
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
  private let tellsAsItLeaves: Bool
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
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
  ///   - gone: runs as a popover goes, with none in its place: as it starts
  ///     to, when it has given the keyboard back, and again once it's off the
  ///     screen, up to half a second later.
  ///   - tellsAsItLeaves: whether `closed()` runs as the person's close starts
  ///     to show, not once it has. For a button that has to take the next click
  ///     meanwhile, and that ignores the press that closes the popover.
  init(
    edge: NSRectEdge, wants: @escaping () -> Bool, shows: @escaping () -> AnyHashable? = { nil },
    tellsAsItLeaves: Bool = false, content: @escaping () -> NSViewController, closed: @escaping () -> Void,
    gone: @escaping () -> Void = {}
  ) {
    self.edge = edge
    self.wants = wants
    self.shows = shows
    self.content = content
    self.closed = closed
    self.gone = gone
    self.tellsAsItLeaves = tellsAsItLeaves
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
    close(acknowledging: false, replacing: true)
    shown = content
    let popover = NSPopover()
    popover.behavior = .transient
    popover.animates = !reducesMotion()
    popover.delegate = self
    popover.contentViewController = self.content()
    // As the window, not as a toolbar the anchor is in, which its page's colour
    // makes light or dark.
    popover.appearance = window?.effectiveAppearance
    self.popover = popover
    // Once the owner has laid out the anchor where it shows.
    superview?.layoutSubtreeIfNeeded()
    popover.show(relativeTo: bounds, of: self, preferredEdge: edge)
  }

  /// Closes the popover. Unless the model closed it, the model learns it's
  /// closed: left open, its flag would keep the button from taking clicks.
  private func close(acknowledging: Bool, replacing: Bool = false) {
    guard let popover else { return }
    self.popover = nil
    popover.close()
    if !replacing { gone() }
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
      popover = nil
      if wants() { self.closed() }
    }
    if popover == nil { gone() }
  }

  /// A click outside, Esc or another app coming forward: with
  /// `tellsAsItLeaves`, the model learns now, as the popover starts to go,
  /// rather than a third of a second later, once it has.
  func popoverShouldClose(_ popover: NSPopover) -> Bool {
    if tellsAsItLeaves, popover === self.popover {
      self.popover = nil
      if wants() { closed() }
      gone()
    }
    return true
  }
}
