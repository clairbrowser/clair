// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation
import Testing

@testable import ClairUI

/// Views that follow observable objects (migrate-sidebar-to-appkit D16).
@MainActor
struct ViewObservationTests {
  @Observable
  final class Model {
    var name = "a"
    var count = 0
    var unread = 0
  }

  final class ModelView: NSView {
    let model: Model
    var shown: [String] = []
    private(set) lazy var observation = ViewObservation(self) { [weak self] in
      guard let self else { return }
      self.shown.append("\(self.model.name)\(self.model.count)")
    }

    init(_ model: Model) {
      self.model = model
      super.init(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      observation.viewDidMoveToWindow()
    }
  }

  private let model = Model()
  private let window: NSWindow = {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    return window
  }()

  /// Lets the run loop's pending blocks run.
  private func turn() async {
    await withCheckedContinuation { continuation in
      RunLoop.main.perform(inModes: [.common]) {
        RunLoop.main.perform(inModes: [.common]) { continuation.resume() }
      }
    }
  }

  private func shownView() -> ModelView {
    let view = ModelView(model)
    window.contentView?.addSubview(view)
    return view
  }

  @Test func updatesOnceInTheWindow() {
    let view = ModelView(model)
    #expect(view.shown.isEmpty)
    window.contentView?.addSubview(view)
    #expect(view.shown == ["a0"])
  }

  @Test func updatesWhenAValueItReadChanges() async {
    let view = shownView()
    model.count = 1
    // The change is shown in a later turn, not as it's made.
    #expect(view.shown == ["a0"])
    await turn()
    #expect(view.shown == ["a0", "a1"])
    // And again: the tracking is set up anew after each change.
    model.name = "b"
    await turn()
    #expect(view.shown == ["a0", "a1", "b1"])
  }

  @Test func ignoresAValueItDidNotRead() async {
    let view = shownView()
    model.unread = 1
    await turn()
    #expect(view.shown == ["a0"])
  }

  @Test func severalChangesInOneTurnGiveOneUpdate() async {
    let view = shownView()
    model.count = 1
    model.count = 2
    model.name = "b"
    await turn()
    #expect(view.shown == ["a0", "b2"])
  }

  @Test func stopsOnceTheViewLeavesItsWindow() async {
    let view = shownView()
    // Also a change made just before it leaves.
    model.count = 1
    view.removeFromSuperview()
    await turn()
    model.count = 2
    await turn()
    #expect(view.shown == ["a0"])
  }

  @Test func startsAgainInAWindow() async {
    let view = shownView()
    model.count = 1
    view.removeFromSuperview()
    window.contentView?.addSubview(view)
    #expect(view.shown == ["a0", "a1"])
    await turn()
    // The change from before it left isn't shown twice.
    #expect(view.shown == ["a0", "a1"])
    model.count = 2
    await turn()
    #expect(view.shown == ["a0", "a1", "a2"])
  }

  @Test func doesNotKeepTheViewAlive() {
    weak var view: ModelView?
    autoreleasepool {
      let shown = shownView()
      view = shown
      shown.removeFromSuperview()
    }
    #expect(view == nil)
  }
}
