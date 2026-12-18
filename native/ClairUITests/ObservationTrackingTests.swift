// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation
import Testing

@testable import ClairUI

/// Which of a view's and a view controller's methods AppKit runs again when
/// an observable value they read changes (adopt-idiomatic-appkit-window D9).
/// Each test reads `shown` in one method, changes it, and runs a pass with
/// nothing telling the view: the method runs again. Changing `other`, which
/// it didn't read, runs nothing. These pass on macOS 27; on macOS 15 the
/// tracking rests on `NSObservationTrackingEnabled`, which the test host's
/// Info.plist doesn't set, so they say nothing about it.
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct ObservationTrackingTests {
  @Observable
  final class Model {
    var shown = 0
    var other = 0
  }

  /// The view methods AppKit may track.
  enum Method: String, CaseIterable {
    case layout, updateConstraints, updateLayer, draw
  }

  /// Counts its calls of each method, and reads `model.shown` in one.
  final class CountingView: NSView {
    let model: Model
    let method: Method
    var calls: [Method: Int] = [:]

    init(_ model: Model, reading method: Method) {
      self.model = model
      self.method = method
      super.init(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
      wantsLayer = method == .updateLayer
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override var wantsUpdateLayer: Bool { method == .updateLayer }

    private func called(_ which: Method) {
      calls[which, default: 0] += 1
      if which == method { _ = model.shown }
    }

    override func layout() {
      called(.layout)
      super.layout()
    }

    override func updateConstraints() {
      called(.updateConstraints)
      super.updateConstraints()
    }

    override func updateLayer() {
      called(.updateLayer)
    }

    override func draw(_ dirtyRect: NSRect) {
      called(.draw)
    }
  }

  /// A window off the screen's edge: drawing needs a window that shows.
  private static func window(holding view: NSView) -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: -10_000, y: -10_000, width: 80, height: 80), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(view)
    return window
  }

  /// A turn of the run loop, then AppKit's passes, with nothing telling the
  /// view to update.
  private static func pass(_ window: NSWindow) {
    RunLoop.main.run(until: .now + 0.05)
    window.updateConstraintsIfNeeded()
    window.layoutIfNeeded()
    window.displayIfNeeded()
  }

  @Test(arguments: Method.allCases)
  func aViewMethodRunsAgainForWhatItRead(_ method: Method) {
    let model = Model()
    let view = CountingView(model, reading: method)
    let window = Self.window(holding: view)
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    view.needsUpdateConstraints = true
    view.needsLayout = true
    view.needsDisplay = true
    window.display()
    Self.pass(window)
    let first = view.calls[method, default: 0]
    #expect(first >= 1, "\(method) never ran")

    model.shown += 1
    Self.pass(window)
    let second = view.calls[method, default: 0]
    #expect(second > first, "\(method) didn't run again after what it read changed")

    model.other += 1
    Self.pass(window)
    #expect(view.calls[method, default: 0] == second, "\(method) ran again after a value it didn't read changed")
  }

  /// The view controller methods AppKit may track.
  enum ControllerMethod: String, CaseIterable {
    case viewWillLayout, updateViewConstraints
  }

  final class CountingController: NSViewController {
    let model: Model
    let method: ControllerMethod
    var calls = 0

    init(_ model: Model, reading method: ControllerMethod) {
      self.model = model
      self.method = method
      super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func loadView() {
      view = NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
    }

    override func viewWillLayout() {
      if method == .viewWillLayout {
        calls += 1
        _ = model.shown
      }
      super.viewWillLayout()
    }

    override func updateViewConstraints() {
      if method == .updateViewConstraints {
        calls += 1
        _ = model.shown
      }
      super.updateViewConstraints()
    }
  }

  @Test(arguments: ControllerMethod.allCases)
  func aControllerMethodRunsAgainForWhatItRead(_ method: ControllerMethod) {
    let model = Model()
    let controller = CountingController(model, reading: method)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 80, height: 80), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentViewController = controller
    controller.view.needsUpdateConstraints = true
    controller.view.needsLayout = true
    Self.pass(window)
    let first = controller.calls
    #expect(first >= 1, "\(method) never ran")

    model.shown += 1
    Self.pass(window)
    let second = controller.calls
    #expect(second > first, "\(method) didn't run again after what it read changed")

    model.other += 1
    Self.pass(window)
    #expect(controller.calls == second, "\(method) ran again after a value it didn't read changed")
  }

  // MARK: D9's typical shape

  @Observable
  final class RowModel {
    var title = "First"
    var showsBadge = false
  }

  /// A row as D9 describes it: `layout()` sets a label's text and a badge's
  /// hidden state from the model, then calls `super.layout()`, which lays
  /// out the stack they're in.
  final class RowView: NSView {
    let model: RowModel
    let label = NSTextField.label()
    let badge = NSImageView.symbol("circle.fill", size: 8)
    private let stack: NSStackView
    var layouts = 0

    init(_ model: RowModel) {
      self.model = model
      stack = NSStackView(views: [label, badge])
      super.init(frame: .zero)
      stack.orientation = .horizontal
      stack.alignment = .centerY
      stack.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
      addSubview(constrained: stack)
      NSLayoutConstraint.activate([
        stack.leadingAnchor.constraint(equalTo: leadingAnchor), stack.trailingAnchor.constraint(equalTo: trailingAnchor),
        stack.topAnchor.constraint(equalTo: topAnchor), stack.bottomAnchor.constraint(equalTo: bottomAnchor),
      ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
      layouts += 1
      label.stringValue = model.title
      badge.isHidden = !model.showsBadge
      super.layout()
    }
  }

  @Test func aRowThatSetsItsContentInLayoutSettles() {
    let model = RowModel()
    let row = RowView(model)
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 200, height: 30), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = row
    Self.pass(window)
    #expect(row.label.stringValue == "First")
    #expect(row.badge.isHidden)

    let changes: [(String, Bool)] = [
      ("Second", true), ("A much longer title than the row has room for", false), ("", true), ("Last", false),
    ]
    for (title, showsBadge) in changes {
      let before = row.layouts
      model.title = title
      model.showsBadge = showsBadge
      Self.pass(window)
      #expect(row.label.stringValue == title)
      #expect(row.badge.isHidden == !showsBadge)
      // A second pass for what the first changed, and no more.
      #expect(row.layouts - before >= 1 && row.layouts - before <= 3, "\(row.layouts - before) passes for one change")
      #expect(!row.needsLayout)
    }
    window.contentView = nil
    expectSoundLayout(of: row, sizes: [NSSize(width: 40, height: 30), NSSize(width: 400, height: 30)])
  }
}
