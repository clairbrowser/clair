// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The popup itself, whichever look its notice has: a card
/// (`NoticeBubbleView`) or a capsule (`CapsuleLabelView`), as big as it is.
/// It springs in from its top centre and shrinks back there, bumps as another
/// notice takes its place, says when the pointer is over it, and is sent away
/// with a swipe or a drag.
final class NoticeHolderView: NSView {
  enum Motion {
    /// How small it is where it springs from and shrinks to.
    static let startScale: CGFloat = 0.4
    static let spring = SpringCurve(response: 0.3, dampingRatio: 0.67)
    static let leaveDuration: TimeInterval = 0.08
    /// A new message's bump: how large it gets, a fifth of the way in.
    static let bumpScale: CGFloat = 1.044
    static let bumpDuration: TimeInterval = 0.21
    static let bumpPeak = 0.2
    /// Both ways, with Reduce Motion on.
    static let fadeDuration: TimeInterval = 0.15
  }

  var notice: Notice {
    didSet { if notice.id != oldValue.id { showNotice() } }
  }
  var onShare: ((URL) -> Void)?
  var onClose: (() -> Void)?
  var onSwipe: (() -> Void)?
  var onDrag: (() -> Void)?
  var onHover: ((Bool) -> Void)?

  private(set) var content: NSView?
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.onHover?($0) }
  /// How far the swipe under way has gone, and where the drag under way
  /// began, in the window.
  private var swipe: CGVector?
  private var dragStart: NSPoint?

  init(notice: Notice) {
    self.notice = notice
    super.init(frame: .zero)
    wantsLayer = true
    layer?.masksToBounds = false
    showNotice()
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  /// Shows the notice in the view that's there, when it has its look.
  private func showNotice() {
    switch (notice.look, content) {
    case (.card, let bubble as NoticeBubbleView):
      bubble.notice = notice
    case (.capsule, let capsule as CapsuleLabelView):
      capsule.text = notice.text
      capsule.setAccessibilityIdentifier(notice.identifier)
    case (.card, _):
      let bubble = NoticeBubbleView(notice: notice)
      bubble.onShare = { [weak self] url in self?.onShare?(url) }
      bubble.onClose = { [weak self] in self?.onClose?() }
      replaceContent(with: bubble)
    case (.capsule, _):
      replaceContent(
        with: CapsuleLabelView(text: notice.text, font: CapsuleLabelView.toastFont, identifier: notice.identifier))
    }
  }

  private func replaceContent(with view: NSView) {
    content?.removeFromSuperview()
    content = view
    addSubview(constrained: view)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: leadingAnchor), view.trailingAnchor.constraint(equalTo: trailingAnchor),
      view.topAnchor.constraint(equalTo: topAnchor), view.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  // MARK: The pointer

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  /// A press is the popup's, to drag, but for its buttons'. Only a press:
  /// VoiceOver and the runtime suite find the message under the pointer.
  override func hitTest(_ point: NSPoint) -> NSView? {
    let hit = super.hitTest(point)
    guard let hit, pressBeingHandled(at: point) != nil else { return hit }
    let buttons = (content as? NoticeBubbleView)?.buttons ?? []
    return buttons.contains { hit.isDescendant(of: $0) } ? hit : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    dragStart = event.locationInWindow
  }

  override func mouseDragged(with event: NSEvent) {
    guard let start = dragStart else { return }
    let end = event.locationInWindow
    guard NoticeSwipe.sendsAway(outward(end.x - start.x, up: end.y - start.y)) else { return }
    dragStart = nil
    onDrag?()
  }

  override func mouseUp(with event: NSEvent) {
    dragStart = nil
  }

  /// Follows two fingers on a trackpad from where they start to where they
  /// lift: not a wheel's clicks, nor the momentum after the lift.
  override func scrollWheel(with event: NSEvent) {
    switch event.phase {
    case .began: swipe = .zero
    case .changed: break
    default: return swipe = nil
    }
    guard var travel = swipe else { return }
    // The deltas are the content's, which goes against the fingers without
    // natural scrolling. Down is positive.
    let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
    let step = outward(sign * event.scrollingDeltaX, up: -sign * event.scrollingDeltaY)
    travel.dx += step.dx
    travel.dy += step.dy
    swipe = travel
    guard NoticeSwipe.sendsAway(travel) else { return }
    swipe = nil
    onSwipe?()
  }

  /// A move of `right` and `up`, as `NoticeSwipe` takes it: towards the
  /// window's edge the popup is by, which is the left one in a right-to-left
  /// layout.
  private func outward(_ right: CGFloat, up: CGFloat) -> CGVector {
    CGVector(dx: userInterfaceLayoutDirection == .rightToLeft ? -right : right, dy: up)
  }

  // MARK: Motion

  /// The transform that sizes the popup to `scale` about its top centre.
  private func scaled(_ scale: CGFloat) -> CATransform3D {
    guard let layer else { return CATransform3DIdentity }
    let dx = (1 - scale) * (frame.midX - layer.position.x)
    let dy = (1 - scale) * (frame.minY - layer.position.y)
    return CATransform3DConcat(CATransform3DMakeScale(scale, scale, 1), CATransform3DMakeTranslation(dx, dy, 0))
  }

  private static let leaveKey = "leave"

  /// Springs in from its top centre, or from where it's got to on its way
  /// out.
  func enter(reducesMotion: Bool) {
    guard let layer else { return }
    let leaving = layer.animation(forKey: Self.leaveKey) == nil ? nil : layer.presentation()
    layer.removeAllAnimations()
    if reducesMotion {
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = leaving?.opacity ?? 0
      fade.toValue = 1
      fade.duration = Motion.fadeDuration
      layer.add(fade, forKey: "enter")
    } else {
      let spring = CASpringAnimation(keyPath: "transform", curve: Motion.spring)
      spring.fromValue = leaving?.transform ?? scaled(Motion.startScale)
      spring.toValue = CATransform3DIdentity
      layer.add(spring, forKey: "enter")
    }
  }

  /// Swells a little and settles, from the size it has.
  func bump(reducesMotion: Bool) {
    guard let layer, !reducesMotion else { return }
    let bump = CAKeyframeAnimation(keyPath: "transform")
    bump.values = [
      layer.presentation()?.transform ?? CATransform3DIdentity, scaled(Motion.bumpScale), CATransform3DIdentity,
    ]
    bump.keyTimes = [0, NSNumber(value: Motion.bumpPeak), 1]
    bump.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeInEaseOut)]
    bump.duration = Motion.bumpDuration
    // In place of the spring in, when that still runs.
    layer.add(bump, forKey: "enter")
  }

  /// Shrinks back to its top centre and fades, or only fades, and stays so
  /// until the popup removes it.
  func leave(reducesMotion: Bool) {
    guard let layer else { return }
    let shown = layer.presentation()
    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = shown?.opacity ?? 1
    fade.toValue = 0
    let group = CAAnimationGroup()
    group.animations = [fade]
    group.duration = Motion.fadeDuration
    if !reducesMotion {
      let shrink = CABasicAnimation(keyPath: "transform")
      shrink.fromValue = shown?.transform ?? CATransform3DIdentity
      shrink.toValue = scaled(Motion.startScale)
      group.animations = [shrink, fade]
      group.duration = Motion.leaveDuration
    }
    group.fillMode = .forwards
    group.isRemovedOnCompletion = false
    layer.removeAllAnimations()
    layer.add(group, forKey: Self.leaveKey)
  }
}

/// What a swipe or a drag on the popup does.
enum NoticeSwipe {
  /// How far it goes before the popup leaves, so resting fingers or a click
  /// that slips don't send it away.
  static let distance: CGFloat = 16

  /// Whether `travel`, towards the window's side edge and up, sends the popup
  /// away: `distance` one of those ways, and more that way than any other.
  static func sendsAway(_ travel: CGVector) -> Bool {
    let (far, across) = travel.dx > travel.dy ? (travel.dx, travel.dy) : (travel.dy, travel.dx)
    return far >= distance && far > abs(across)
  }
}
