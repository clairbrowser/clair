// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// Looks for ambiguous layouts in the browser windows while Clair runs,
/// on only when the environment has `CLAIR_LAYOUT_CHECK`, as the runtime
/// suite and the probe's launcher set it; a shipped Clair never does. At the
/// end of a turn of the run loop, at most once a second, it lays out each
/// watched window, and its child windows, walks their views, and logs an
/// error naming each view whose layout is ambiguous, and still is a tenth of
/// a second later, once.
/// `tests/runtime/run.sh` and `tests/probe/resize-walk.sh` fail on the error,
/// which starts with `LayoutCheck.marker`.
///
/// AppKit reports constraints that can't all hold by itself, in its own log
/// (`com.apple.AppKit`, category `Layout`), which those scripts read too.
@MainActor
final class LayoutCheck {
  static let variable = "CLAIR_LAYOUT_CHECK"
  /// How each of its errors starts.
  static let marker = "Layout check:"
  /// What it logs as it starts.
  static let onMessage = "The layout check is on (CLAIR_LAYOUT_CHECK)"

  /// The check this launch runs, if the environment turns it on.
  private(set) static var current: LayoutCheck?

  private let report: (String) -> Void
  private let interval: TimeInterval
  /// How soon it looks again at a view it found ambiguous.
  private var secondLook: TimeInterval { min(interval, 0.1) }
  private var windows = NSHashTable<NSWindow>.weakObjects()
  /// The views already reported, so each is reported once.
  private var reported = NSHashTable<NSView>.weakObjects()
  /// The views the last check found ambiguous for the first time, which the
  /// next one reports if they still are.
  private var suspects = NSHashTable<NSView>.weakObjects()
  private var observer: CFRunLoopObserver?
  private var lastCheck = Date.distantPast

  /// Whether `environment` turns the check on: `CLAIR_LAYOUT_CHECK` set to
  /// anything but empty or 0.
  static func isOn(in environment: [String: String]) -> Bool {
    guard let value = environment[variable] else { return false }
    return !value.isEmpty && value != "0"
  }

  /// Starts the check for this launch when `environment` turns it on, and
  /// answers it, or nil.
  @discardableResult
  static func start(environment: [String: String] = ProcessInfo.processInfo.environment) -> LayoutCheck? {
    guard current == nil, isOn(in: environment) else { return current }
    let check = LayoutCheck(interval: 1) { message in NativeLayer.logger.error("\(message, privacy: .public)") }
    check.startObserving()
    current = check
    // At the notice level, which the log keeps: an info message is gone within
    // the hour, and tests/runtime/run.sh and tests/probe/resize-walk.sh read
    // this line as proof that the check ran and that they could read the log.
    NativeLayer.logger.notice("\(onMessage, privacy: .public)")
    return check
  }

  init(interval: TimeInterval, report: @escaping (String) -> Void) {
    self.interval = interval
    self.report = report
  }

  /// Checks `window`, and the panels and popovers it holds, from now on.
  func watch(_ window: NSWindow) {
    windows.add(window)
  }

  /// Checks at the end of each turn of the run loop, after AppKit's own
  /// observers and Core Animation's commit.
  func startObserving() {
    guard observer == nil else { return }
    let observer = CFRunLoopObserverCreateWithHandler(
      nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 3_000_000
    ) { [weak self] _, _ in
      MainActor.assumeIsolated { self?.checkIfDue() }
    }
    CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    self.observer = observer
  }

  /// Stops checking after each turn.
  func stopObserving() {
    guard let observer else { return }
    CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes)
    self.observer = nil
  }

  private func checkIfDue() {
    let now = Date()
    let wait = suspects.anyObject == nil ? interval : secondLook
    guard now.timeIntervalSince(lastCheck) >= wait else { return }
    lastCheck = now
    check()
    guard suspects.anyObject != nil else { return }
    // A turn of the run loop to look again in, when nothing else brings one.
    DispatchQueue.main.asyncAfter(deadline: .now() + secondLook) {}
  }

  /// Reports each view of the watched windows whose layout is ambiguous, as
  /// the check before found it too, and that wasn't reported yet. Once isn't
  /// enough: a view whose constraints decide everything can read as ambiguous
  /// for a moment, as the command bar did in a new Space, with every view in it
  /// at its right place. It lays each window out first, as AppKit is
  /// about to: AppKit doesn't always lay a window out in the turn a view was
  /// added to it, and until its first pass a view has no size in the layout,
  /// so a sound one reads as ambiguous, as a toast did at {{0, 0}, {0, 0}}.
  func check() {
    let suspected = suspects
    suspects = .weakObjects()
    var seen = Set<ObjectIdentifier>()
    var queue = windows.allObjects
    while let window = queue.popLast() {
      guard seen.insert(ObjectIdentifier(window)).inserted else { continue }
      queue += window.childWindows ?? []
      guard window.isVisible else { continue }
      window.layoutIfNeeded()
      for view in Self.ambiguousViews(in: window) where !reported.contains(view) {
        guard suspected.contains(view) else {
          suspects.add(view)
          continue
        }
        reported.add(view)
        report(Self.message(for: view))
      }
    }
  }

  /// The views of `window` that show and whose layout is ambiguous.
  static func ambiguousViews(in window: NSWindow) -> [NSView] {
    guard let root = window.contentView else { return [] }
    return ambiguousViews(in: root)
  }

  /// `root` and the views inside it that show and whose layout is ambiguous.
  /// A hidden view isn't looked at: a stack view leaves it out. Neither are
  /// the parts AppKit makes inside its own views, which it lays out itself
  /// and some of which answer that they're ambiguous: a text view's (a
  /// field being edited), a private view's, and those of a control. Nor is
  /// a view of the system's private frameworks, with what it holds, as the
  /// remote view that shows the input source's indicator beside a field
  /// while an input method is chosen, in a child window of the browser
  /// window (`NSRemoteView`, which said it was ambiguous).
  static func ambiguousViews(in root: NSView) -> [NSView] {
    let appKit = Bundle(for: NSView.self)
    var found: [NSView] = []
    func visit(_ view: NSView) {
      guard !view.isHidden, !(view is NSTextView), !isPrivateSystemView(view) else { return }
      if Bundle(for: type(of: view)) == appKit,
        view.superview is NSControl || NSStringFromClass(type(of: view)).hasPrefix("_")
      {
        return
      }
      if !view.translatesAutoresizingMaskIntoConstraints, view.hasAmbiguousLayout { found.append(view) }
      for child in view.subviews { visit(child) }
    }
    visit(root)
    return found
  }

  /// Whether `view`'s class is one of the system's private frameworks'.
  static func isPrivateSystemView(_ view: NSView) -> Bool {
    isPrivateSystemBundle(Bundle(for: type(of: view)).bundlePath)
  }

  /// Whether a class from the bundle at `path` is one of the system's private
  /// frameworks'.
  static func isPrivateSystemBundle(_ path: String) -> Bool {
    path.hasPrefix("/System/Library/PrivateFrameworks/")
  }

  /// What the error says of `view`: its class, its identifier, its frame and
  /// the views it's in, so it can be found without a debugger.
  static func message(for view: NSView) -> String {
    "\(marker) \(name(of: view)) has an ambiguous layout, at \(NSStringFromRect(view.frame)), in "
      + sequence(first: view.superview) { $0?.superview }.prefix(4).compactMap { $0.map(name(of:)) }.joined(
        separator: " in ")
  }

  static func name(of view: NSView) -> String {
    let identifier = view.accessibilityIdentifier()
    return identifier.isEmpty ? "\(type(of: view))" : "\(type(of: view)) (\(identifier))"
  }
}
