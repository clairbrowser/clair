// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The colours the toolbars take from their pages (page-toolbar spec, "The
/// toolbar takes the page's colour"): where in a page they're read, and which
/// pages are read when.
@MainActor
struct PageColorsTests {
  /// The top of a page at 2 pixels to the point, white but for `columns`
  /// pixels of `color` that end `inset` pixels from its trailing edge.
  static func strip(width: Int, height: Int = 24, color: NSColor, columns: Int, inset: Int = 0) -> NSImage {
    let context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(color.cgColor)
    context.fill(CGRect(x: width - inset - columns, y: 0, width: columns, height: height))
    let image = NSImage(size: NSSize(width: width / 2, height: height / 2))
    image.addRepresentation(NSBitmapImageRep(cgImage: context.makeImage()!))
    return image
  }

  static let green = NSColor(srgbRed: 0, green: 128 / 255, blue: 0, alpha: 1)
  static let greenPage = PageColor(red: 0, green: 128, blue: 0)

  /// The last 2 points at the page's trailing edge, beside a scrollbar that
  /// always shows, and nothing of a smaller picture than the page.
  @Test func theColourIsTheTopTrailingCorners() {
    let corner = Self.strip(width: 400, color: Self.green, columns: 4)
    #expect(
      PageColorPatch.color(in: corner, pageWidth: 200, scale: 2, scrollbarWidth: 0) == Self.greenPage)
    #expect(PageColorPatch.color(in: corner, pageWidth: 200, scale: 2, scrollbarWidth: 15) == .white)
    let beside = Self.strip(width: 400, color: Self.green, columns: 4, inset: 30)
    #expect(
      PageColorPatch.color(in: beside, pageWidth: 200, scale: 2, scrollbarWidth: 15) == Self.greenPage)
    #expect(PageColorPatch.color(in: corner, pageWidth: 900, scale: 2, scrollbarWidth: 0) == nil)
  }

  /// A page is read once after each load, and a reading whose page has gone
  /// meanwhile changes nothing.
  @Test func aPageIsReadOnceAfterEachLoad() throws {
    let colors = PageColors()
    let tab = FakeTab(id: 1, url: "https://a.example/")
    let first = try #require(colors.beginReading(tab))
    #expect(colors.beginReading(tab) == nil)
    colors.endReading(first, color: .black, pin: nil)
    #expect(colors.color(of: tab) == .black && !colors.needsReading(tab))

    let loading = FakeTab(id: 1, url: "https://a.example/2", isLoading: true)
    colors.tabChanged(loading)
    #expect(!colors.needsReading(loading))
    #expect(colors.color(of: loading) == .black)
    let loaded = FakeTab(id: 1, url: "https://a.example/2")
    let second = try #require(colors.beginReading(loaded))
    colors.tabChanged(loading)
    colors.endReading(second, color: Self.greenPage, pin: nil)
    #expect(colors.color(of: loaded) == .black)
    colors.tabChanged(loaded)
    #expect(colors.needsReading(loaded))
    // One that failed leaves the page to be read.
    colors.endReading(try #require(colors.beginReading(loaded)), color: nil, pin: nil)
    #expect(colors.needsReading(loaded))
  }

  /// A change within the page isn't a load, another host is one that ended
  /// before anything was told of it, and a new look has every page read again.
  @Test func whatElseHasAPageReadAgain() throws {
    let colors = PageColors()
    func read(_ tab: FakeTab) throws {
      colors.endReading(try #require(colors.beginReading(tab)), color: .black, pin: nil)
    }
    try read(FakeTab(id: 1, url: "https://a.example/"))
    let within = FakeTab(id: 1, url: "https://a.example/#part")
    colors.tabChanged(within)
    #expect(!colors.needsReading(within))
    let other = FakeTab(id: 1, url: "https://b.example/")
    colors.tabChanged(other)
    #expect(colors.needsReading(other))
    try read(other)
    colors.pagesRepainted()
    #expect(colors.needsReading(other))
  }

  /// A pinned tab's page opened again in a new tab has the colour it had, a
  /// new tab's page is black while websites are dark, and a restored tab's
  /// colour is unknown.
  @Test func beforeAPageIsRead() throws {
    let colors = PageColors(showsWebsitesDark: true)
    let tab = FakeTab(id: 1, url: "https://a.example/", pinID: "pin")
    #expect(colors.color(of: tab) == nil)
    colors.tabOpened(1)
    #expect(colors.color(of: tab) == .black)
    colors.endReading(try #require(colors.beginReading(tab)), color: Self.greenPage, pin: "pin")
    #expect(colors.color(of: FakeTab(id: 2, url: "https://a.example/", isLoading: true, pinID: "pin")) == Self.greenPage)
    #expect(colors.color(of: FakeTab(id: 3, url: "https://a.example/")) == nil)
  }

  /// Light above a luminance of 0.6: on the sides of the threshold.
  @Test func lightAndDarkColours() {
    #expect(PageColor(red: 154, green: 154, blue: 154).isLight)
    #expect(!PageColor(red: 153, green: 153, blue: 153).isLight)
    #expect(PageColor(red: 255, green: 255, blue: 0).isLight && !PageColor(red: 0, green: 0, blue: 255).isLight)
  }
}
