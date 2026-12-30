// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Observation

/// An opaque colour a page shows, in sRGB, as the screen's copy has it.
struct PageColor: Equatable {
  var red: UInt8
  var green: UInt8
  var blue: UInt8

  static let white = PageColor(red: 255, green: 255, blue: 255)
  static let black = PageColor(red: 0, green: 0, blue: 0)

  /// Whether what's drawn on it is dark (`page-toolbar`, "Light and dark
  /// toolbars").
  var isLight: Bool {
    (0.2126 * Double(red) + 0.7152 * Double(green) + 0.0722 * Double(blue)) / 255 > 0.6
  }

  var color: NSColor {
    NSColor(srgbRed: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1)
  }
}

extension PageColor {
  /// `color` as it is in `appearance`.
  init?(_ color: NSColor, in appearance: NSAppearance) {
    guard let srgb = color.faded(1, in: appearance).usingColorSpace(.sRGB) else { return nil }
    func byte(_ value: CGFloat) -> UInt8 { UInt8((min(max(value, 0), 1) * 255).rounded()) }
    self.init(red: byte(srgb.redComponent), green: byte(srgb.greenComponent), blue: byte(srgb.blueComponent))
  }
}

/// Where a page's colour is read: a small patch at its top-trailing corner.
enum PageColorPatch {
  static let size = CGSize(width: 2, height: 12)

  /// What a scrollbar that always shows takes from the page's trailing edge.
  static var scrollbarWidth: CGFloat {
    NSScroller.preferredScrollerStyle == .legacy
      ? NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) : 0
  }

  /// The patch's mean colour in `strip`, the top of a page `pageWidth` points
  /// wide. Nil for a strip with fewer than the page's own pixels, at `scale`
  /// to the point: the engine answers with a small picture kept from earlier
  /// when it can't copy the page as it is.
  static func color(in strip: NSImage, pageWidth: CGFloat, scale: CGFloat, scrollbarWidth: CGFloat) -> PageColor? {
    let bitmap = strip.representations.lazy.compactMap { ($0 as? NSBitmapImageRep)?.cgImage }.first
    guard let image = bitmap ?? strip.cgImage(forProposedRect: nil, context: nil, hints: nil),
      // A page's width in pixels can round either way.
      CGFloat(image.width) >= pageWidth * scale - 2 * scale
    else { return nil }
    let width = Int((size.width * scale).rounded()), height = min(Int((size.height * scale).rounded()), image.height)
    let x = image.width - Int((scrollbarWidth * scale).rounded()) - width
    guard width > 0, height > 0, x >= 0,
      let patch = image.cropping(to: CGRect(x: x, y: 0, width: width, height: height)),
      let context = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { return nil }
    context.draw(patch, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let data = context.data else { return nil }
    let count = width * height
    let pixels = UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: count * 4)
    func mean(_ channel: Int) -> UInt8 {
      let sum = stride(from: channel, to: pixels.count, by: 4).reduce(0) { $0 + Int(pixels[$1]) }
      return UInt8((sum + count / 2) / count)
    }
    return PageColor(red: mean(0), green: mean(1), blue: mean(2))
  }
}

/// The app's one record of the pages' colours, which their toolbars take: what
/// was last read for each tab, and which pages are to be read. Every window
/// shares it, as a tab may move between them, and reads the pages it shows
/// (`BrowserWindowController+PageColors.swift`).
@Observable
final class PageColors {
  /// One reading of a tab's page: of the page one load brought, as the pages
  /// look in one appearance.
  struct Reading: Equatable {
    let tabID: TabID
    fileprivate let load: Int
    fileprivate let look: Int
  }

  private struct Page: Equatable {
    var host: String?
    var isLoading = false
    /// Counts the tab's loads.
    var load = 0
    /// The reading its colour is from, if it's been read.
    var read: Reading?
  }

  /// By tab; one that closed leaves its own, as no other tab takes its ID.
  private var pages: [TabID: Page] = [:]
  private var colors: [TabID: PageColor] = [:]
  /// By pin, for the tab that opens its page next.
  private var pinColors: [PinID: PageColor] = [:]
  /// The tabs opened since the launch, not restored: what's in one starts as
  /// a blank page.
  private var openedTabs: Set<TabID> = []
  /// The readings under way.
  @ObservationIgnored private var underWay: [TabID: Reading] = [:]
  /// Whether websites are shown dark, which they are as the app is and not
  /// as their window: an incognito window is always dark.
  private(set) var showsWebsitesDark: Bool
  /// Counts the times the pages took another look.
  private var look = 0
  @ObservationIgnored private var appearanceObservation: NSKeyValueObservation?

  /// How long a page has to repaint once the Mac goes between Light and Dark
  /// Mode: nothing tells when it has.
  static let repaintTime: Duration = .milliseconds(500)

  init(showsWebsitesDark: Bool = false) {
    self.showsWebsitesDark = showsWebsitesDark
  }

  /// Follows the app's appearance from now on.
  func followAppearance(of app: NSApplication) {
    appearanceObservation = app.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] app, _ in
      MainActor.assumeIsolated { self?.appearanceChanged(isDark: app.effectiveAppearance.isDark) }
    }
  }

  private func appearanceChanged(isDark: Bool) {
    guard isDark != showsWebsitesDark else { return }
    showsWebsitesDark = isDark
    Task { [weak self] in
      try? await Task.sleep(for: Self.repaintTime)
      self?.pagesRepainted()
    }
  }

  /// Every page is to be read again: those that follow the appearance have
  /// another look, and no load says so.
  func pagesRepainted() {
    look += 1
  }

  // MARK: The colours

  /// The colour of the tab's toolbar: what was last read of its pages, or of
  /// its pin's, or, in a new tab, what a page with nothing on it shows. Nil for
  /// one restored, or opened for a pin, whose page hasn't been read since the
  /// launch: its colour is unknown.
  func color(of tab: any ClairTab) -> PageColor? {
    if let color = colors[tab.tabID] ?? tab.pinID.flatMap({ pinColors[$0] }) { return color }
    guard openedTabs.contains(tab.tabID) else { return nil }
    return showsWebsitesDark ? .black : .white
  }

  /// The tab is a new one, not restored.
  func tabOpened(_ tabID: TabID) {
    openedTabs.insert(tabID)
  }

  /// The tab shows `color`, which isn't read: the new tab page's.
  func remember(_ color: PageColor, of tabID: TabID) {
    if colors[tabID] != color { colors[tabID] = color }
  }

  // MARK: The readings

  /// The tab as last reported, wherever it is. A load that ended before
  /// anything was told of it shows in the page's host, which only another
  /// document changes.
  func tabChanged(_ tab: any ClairTab) {
    var page = pages[tab.tabID] ?? Page(host: tab.url?.host())
    if !page.isLoading, tab.isLoading || tab.url?.host() != page.host { page.load += 1 }
    page.isLoading = tab.isLoading
    page.host = tab.url?.host()
    if page != pages[tab.tabID] { pages[tab.tabID] = page }
  }

  /// Whether the tab's page has loaded and not been read since.
  func needsReading(_ tab: any ClairTab) -> Bool {
    guard !tab.isLoading, !tab.isCrashed, !tab.isNewTabPage else { return false }
    guard let page = pages[tab.tabID] else { return true }
    return !page.isLoading && page.read != Reading(tabID: tab.tabID, load: page.load, look: look)
  }

  /// Starts a reading of the tab's page, or nil when it needs none or one is
  /// under way.
  func beginReading(_ tab: any ClairTab) -> Reading? {
    tabChanged(tab)
    guard needsReading(tab), let page = pages[tab.tabID] else { return nil }
    let reading = Reading(tabID: tab.tabID, load: page.load, look: look)
    guard underWay[tab.tabID] != reading else { return nil }
    underWay[tab.tabID] = reading
    return reading
  }

  /// Whether the page the reading is of still shows.
  func isCurrent(_ reading: Reading) -> Bool {
    guard underWay[reading.tabID] == reading, let page = pages[reading.tabID] else { return false }
    return !page.isLoading && page.load == reading.load && look == reading.look
  }

  /// Ends a reading: with the page's colour, or without one, which leaves the
  /// page to be read. One whose page has gone since changes nothing.
  func endReading(_ reading: Reading, color: PageColor?, pin: PinID?) {
    if let color, isCurrent(reading) {
      pages[reading.tabID]?.read = reading
      remember(color, of: reading.tabID)
      if let pin { pinColors[pin] = color }
    }
    if underWay[reading.tabID] == reading { underWay[reading.tabID] = nil }
  }
}

/// What a toolbar's background is.
enum ToolbarBackground: Equatable {
  /// Clair's grey, with no tab or while the page's colour is unknown.
  case grey
  /// The new tab page's own colour, which is the card's and follows the
  /// window's appearance.
  case newTabPage
  case page(PageColor)
  /// The developer bar's own, which follows the window's appearance.
  case developer

  var color: NSColor {
    switch self {
    case .grey: ToolbarFill.background
    case .newTabPage: .textBackgroundColor
    case .page(let page): page.color
    case .developer: DeveloperBarFill.background
    }
  }

  /// The appearance what's on it is drawn in, by how light a page's colour is,
  /// or nil for the window's own.
  var appearance: NSAppearance? {
    guard case .page(let page) = self else { return nil }
    return NSAppearance(named: page.isLight ? .aqua : .darkAqua)
  }
}

extension BrowserWindowModel {
  /// The background of the header over `tab`'s page: its toolbar's, or the
  /// developer bar's, which doesn't take the page's colour.
  func headerBackground(of tab: (any ClairTab)?) -> ToolbarBackground {
    isInDeveloperMode(tab) ? .developer : toolbarBackground(of: tab)
  }

  /// The background of the toolbar of `tab`'s page.
  func toolbarBackground(of tab: (any ClairTab)?) -> ToolbarBackground {
    guard let tab else { return .grey }
    if tab.isNewTabPage { return .newTabPage }
    return pageColors.color(of: tab).map(ToolbarBackground.page) ?? .grey
  }
}
