// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The tab list with 300 tabs while pages load (adopt-idiomatic-appkit-window
/// task 6.4): how long scrolling its length takes, and how many views are
/// laid out each second while ten pages load. It prints its numbers, to
/// compare a build with `main`'s, and runs only when asked, with
/// `TEST_RUNNER_CLAIR_TAB_LIST_PERFORMANCE=1` in xcodebuild's environment:
/// it takes a minute, and its numbers depend on the Mac.
@MainActor
@Suite(
  .serialized,
  .enabled(if: ProcessInfo.processInfo.environment["CLAIR_TAB_LIST_PERFORMANCE"] != nil))
struct TabListPerformanceTests {
  static let tabCount = 300
  static let loadingCount = 10

  @Test func scrollingAndLoading() throws {
    let w = PinWindow(suite: "TabListPerformanceTests")
    var tabs: [FakeTab] = []
    for index in 0..<Self.tabCount {
      tabs.append(w.browser.addTab(title: "Page \(index)", url: "https://page\(index).example/", activate: false))
    }
    let window = w.controller.browserWindow
    w.controller.resize(to: NSSize(width: 1200, height: 800))
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    let root = w.controller.rootViewController.view
    func turn() {
      RunLoop.main.run(until: .now + 0.01)
      root.layoutSubtreeIfNeeded()
      window.displayIfNeeded()
    }
    for _ in 0..<10 { turn() }
    func find(_ view: NSView) -> TabListTableView? {
      if let table = view as? TabListTableView { return table }
      return view.subviews.lazy.compactMap(find).first
    }
    let table = try #require(find(root))
    let scroll = try #require(table.enclosingScrollView)
    #expect(table.numberOfRows > Self.tabCount)

    // Scrolling the list's length, a row at a time, each step laid out and
    // drawn, three times.
    var scrollTimes: [Double] = []
    let views = LayoutCounter(NSView.self)
    defer { views.remove() }
    for _ in 0..<(ProcessInfo.processInfo.environment["CLAIR_PERF_PASSES"].flatMap(Int.init) ?? 3) {
      scroll.contentView.scroll(to: .zero)
      scroll.reflectScrolledClipView(scroll.contentView)
      turn()
      let end = table.frame.height - scroll.contentView.bounds.height
      let start = Date.now
      var y: CGFloat = 0
      while y < end {
        y = min(end, y + Metrics.Row.pitch)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
        scroll.reflectScrolledClipView(scroll.contentView)
        root.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
      }
      scrollTimes.append(Date.now.timeIntervalSince(start))
    }
    let scrollLayouts = views.total / 3

    // Ten pages loading for three seconds, at the top of the list: each
    // changes its title and its loading state every 50 ms, as a page's
    // progress and title arrive.
    scroll.contentView.scroll(to: .zero)
    scroll.reflectScrolledClipView(scroll.contentView)
    for _ in 0..<5 { turn() }
    let rows = LayoutCounter(TabListRowBox.self)
    defer { rows.remove() }
    views.reset()
    let loading = Array(tabs.suffix(Self.loadingCount))
    let duration = 3.0
    let start = Date.now
    var step = 0
    while Date.now.timeIntervalSince(start) < duration {
      step += 1
      for tab in loading {
        w.browser.change(tab.with(title: "\(tab.title) \(step)", isLoading: step % 2 == 0))
      }
      let next = Date.now + 0.05
      while Date.now < next { turn() }
    }
    let elapsed = Date.now.timeIntervalSince(start)
    print(
      String(
        format: "TAB LIST PERFORMANCE: scroll %.3f s, %.3f s, %.3f s (%d view layouts a pass); loading: %.0f view layouts/s, %.0f row layouts/s, %d updates",
        scrollTimes[0], scrollTimes[1], scrollTimes[2], scrollLayouts, Double(views.total) / elapsed,
        Double(rows.total) / elapsed, step))
  }
}
