// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The footer's views in a window, with the window's model, laid out by
/// constraints as the sidebar lays it out (sidebar spec, "Sidebar footer").
@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct SidebarFooterTests {
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "SidebarFooterTests")
  private let window: NSWindow
  private let footer: SidebarFooterView
  private let width: NSLayoutConstraint
  /// The suite's own, so the items it hovers show no tooltip in the app's,
  /// which other suites read.
  private let tooltips = TooltipCenter()

  init() {
    footer = SidebarFooterView(model: w.model, actions: w.controller, tooltips: tooltips)
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 100), styleMask: .borderless, backing: .buffered,
      defer: true)
    window.isReleasedWhenClosed = false
    let content = NSView()
    window.contentView = content
    content.addSubview(constrained: footer)
    // As the sidebar places it: across its bottom, as wide as the sidebar.
    width = footer.widthAnchor.constraint(equalToConstant: SidebarState.defaultWidth)
    NSLayoutConstraint.activate([
      footer.leadingAnchor.constraint(equalTo: content.leadingAnchor),
      footer.bottomAnchor.constraint(equalTo: content.bottomAnchor), width,
    ])
    Self.windows.append(window)
    settle()
  }

  /// A turn for the model, then a layout pass, with nothing telling the
  /// footer what changed.
  private func settle() {
    runLoopTurn()
    window.layoutIfNeeded()
  }

  /// Turns for the model, each with a layout pass, until `condition` holds
  /// or two seconds have passed, with nothing telling the footer what
  /// changed.
  private func settle(until condition: () -> Bool) -> Bool {
    let deadline = Date.now + 2
    while !condition(), Date.now < deadline {
      RunLoop.main.run(until: .now + 0.01)
      window.layoutIfNeeded()
    }
    return condition()
  }

  private func view(_ identifier: String) -> NSView? {
    func find(in view: NSView) -> NSView? {
      if view.accessibilityIdentifier() == identifier { return view }
      for child in view.subviews { if let found = find(in: child) { return found } }
      return nil
    }
    return find(in: footer)
  }

  /// Where `identifier`'s view is, in the footer's coordinates.
  private func frame(_ identifier: String) throws -> NSRect {
    let view = try #require(self.view(identifier))
    return view.convert(view.bounds, to: footer)
  }

  private var downloads: NSRect { get throws { try frame("clair.downloads") } }
  private var plus: NSRect { get throws { try frame("clair.footerNew") } }
  private var switcher: NSRect { get throws { try frame("clair.spaceSwitcher") } }

  private func setWidth(_ points: CGFloat) {
    width.constant = points
    settle()
  }

  // MARK: Order, alignment and visibility

  @Test func oneSpaceHasNoSwitcher() throws {
    #expect(view("clair.spaceSwitcher")?.isHidden ?? true)
    // The downloads button leading and the plus trailing, as far in from
    // each side, both centred on the band.
    #expect(try downloads.minX == Metrics.Footer.inset)
    #expect(try footer.bounds.maxX - plus.maxX == Metrics.Footer.inset)
    #expect(try downloads.size == NSSize(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular))
    #expect(try plus.size == downloads.size)
    #expect(try downloads.midY == footer.bounds.midY)
    #expect(try plus.midY == footer.bounds.midY)
  }

  @Test func eachSpaceHasAnItemBetweenTheButtons() throws {
    w.host.addSpaces("Work")
    settle()
    let strip = try switcher
    #expect(!(try #require(view("clair.spaceSwitcher"))).isHidden)
    // In the middle, between the buttons, at its items' full width.
    #expect(try downloads.maxX < strip.minX && strip.maxX < plus.minX)
    #expect(try nearly(strip.midX, (downloads.maxX + plus.minX) / 2, in: footer))
    // Two 34 pt items, which touch, 32 pt high.
    #expect(strip.width == 2 * SpaceSwitcherView.itemWidth)
    #expect(strip.height == SpaceSwitcherView.itemHeight)
    #expect(nearly(strip.midY, footer.bounds.midY, in: footer))
    let first = try #require(view("clair.space.1"))
    let second = try #require(view("clair.space.2"))
    #expect(first.frame.width == SpaceSwitcherView.itemWidth)
    #expect(first.frame.minX < second.frame.minX)
    #expect(first.isAccessibilitySelected())
    #expect(!second.isAccessibilitySelected())
    #expect(second.accessibilityLabel() == "Work")
  }

  /// The items alike and evenly spaced, each touching the next, within one
  /// backing pixel, and none outside the strip or the footer. The wide item,
  /// at `current`, may be wider.
  private func expectEvenlySpaced(
    _ items: [NSRect], in strip: NSRect, current: Int? = nil, sourceLocation: SourceLocation = #_sourceLocation
  ) throws {
    let others = items.enumerated().filter { $0.offset != current }.map(\.element)
    let first = try #require(others.first, sourceLocation: sourceLocation)
    for (index, item) in items.enumerated() {
      if index == current {
        #expect(item.width >= first.width, "\(items)", sourceLocation: sourceLocation)
      } else {
        #expect(nearly(item.width, first.width, in: footer), "\(items)", sourceLocation: sourceLocation)
      }
      #expect(item.minX >= strip.minX && item.maxX <= strip.maxX, "\(items) in \(strip)", sourceLocation: sourceLocation)
      #expect(item.maxX <= footer.bounds.maxX, sourceLocation: sourceLocation)
    }
    for (item, next) in zip(items, items.dropFirst()) {
      #expect(nearly(next.minX - item.maxX, 0, in: footer), "\(items)", sourceLocation: sourceLocation)
    }
  }

  /// The items' frames, left to right.
  private func items(_ count: Int) throws -> [NSRect] {
    try (1...count).map { try frame("clair.space.\($0)") }
  }

  /// Eight Spaces fit between the buttons in the narrowest sidebar, their
  /// items narrowed alike, none narrower than its least, and the current
  /// Space's, the first, at a compact strip's wide item's width. The buttons
  /// keep their places.
  @Test(arguments: [164] as [CGFloat])
  func eightSpacesFitBetweenTheButtons(width: CGFloat) throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7", "8")
    setWidth(width)
    let strip = try switcher
    #expect(try strip.minX - downloads.maxX >= Metrics.Footer.switcherLeadingGap)
    #expect(try plus.minX - strip.maxX >= Metrics.Footer.switcherTrailingGap)
    let items = try items(8)
    try expectEvenlySpaced(items, in: strip, current: 0)
    #expect(try footer.bounds.maxX - plus.maxX == Metrics.Footer.inset)
    #expect(nearly(items[0].width, SpaceSwitcherView.wideItemWidth, in: footer))
    #expect(items[1].width >= SpaceSwitcherView.minimumItemWidth)
    // They all show: the strip doesn't scroll.
    let switcher = try #require(view("clair.spaceSwitcher") as? SpaceSwitcherView)
    #expect(nearly(switcher.documentView.frame.width, switcher.clipView.bounds.width, in: footer))
    #expect(items[1].width < SpaceSwitcherView.compactItemWidth)
    #expect(zip(items, items.dropFirst()).allSatisfy { $0.minX < $1.minX })
  }

  private var itemViews: [SpaceSwitcherItemView] {
    func find(in view: NSView) -> [SpaceSwitcherItemView] {
      ((view as? SpaceSwitcherItemView).map { [$0] } ?? []) + view.subviews.flatMap(find)
    }
    return find(in: footer).filter { $0.item != nil }.sorted { $0.frame.minX < $1.frame.minX }
  }

  /// Nine Spaces' items are whole at exactly 22 pt, in a 279 pt
  /// sidebar, and compact one point narrower: the others then show a small
  /// dot, and the current one keeps 22 pt (sidebar spec, "Items of exactly
  /// 22 points").
  @Test(arguments: [(278, true), (279, false)] as [(CGFloat, Bool)])
  func nineSpacesTurnCompactInANarrowSidebar(width: CGFloat, compact: Bool) throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    setWidth(width)
    let views = itemViews
    #expect(views.count == 9)
    #expect(!views[0].isCompact)
    #expect(views.dropFirst().allSatisfy { $0.isCompact == compact })
    if compact {
      #expect(nearly(views[0].frame.width, SpaceSwitcherView.wideItemWidth, in: footer))
    } else {
      #expect(views.allSatisfy { nearly($0.frame.width, SpaceSwitcherView.compactItemWidth, in: footer) })
    }
  }

  /// The strip is compact from its room, not from its items' rounded
  /// frames: nine Spaces in a 279 pt sidebar's 198 pt are 22 pt each, which
  /// is whole, and in 197 pt 21.9 pt, which a 1x display rounds to 22.
  @Test func compactnessComesFromTheRoom() {
    #expect(!SpaceSwitcherView.isCompact(stripWidth: 198, items: 9))
    #expect(SpaceSwitcherView.isCompact(stripWidth: 197, items: 9))
    #expect(!SpaceSwitcherView.isCompact(stripWidth: 110, items: 5))
    #expect(SpaceSwitcherView.isCompact(stripWidth: 109, items: 5))
    #expect(!SpaceSwitcherView.isCompact(stripWidth: 0, items: 0))
  }

  /// Three Spaces never turn compact, even in the narrowest sidebar.
  @Test func threeSpacesStayWhole() throws {
    w.host.addSpaces("2", "3")
    setWidth(SidebarState.widthRange.lowerBound)
    #expect(itemViews.allSatisfy { !$0.isCompact })
  }

  /// Showing another Space in a compact strip: its item widens to 22 pt
  /// and shows itself whole, and the one it leaves narrows to a dot, after a
  /// layout pass, with nothing telling the switcher.
  @Test func anotherSpaceShownInACompactStripTakesTheWideItem() throws {
    let ids = w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    setWidth(SidebarState.defaultWidth)
    w.controller.showSpace(ids[3])
    settle()
    let views = itemViews
    #expect(views[4].item?.isCurrent == true)
    #expect(!views[4].isCompact)
    #expect(nearly(views[4].frame.width, SpaceSwitcherView.wideItemWidth, in: footer))
    #expect(views[0].isCompact)
    #expect(views[0].frame.width < SpaceSwitcherView.compactItemWidth)
  }

  // MARK: More Spaces than fit

  private var switcherView: SpaceSwitcherView {
    get throws { try #require(view("clair.spaceSwitcher") as? SpaceSwitcherView) }
  }

  /// Fourteen Spaces in the narrowest sidebar, the first shown.
  private func addFourteenSpaces() -> [SpaceID] {
    let ids = w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14")
    setWidth(SidebarState.widthRange.lowerBound)
    return ids
  }

  /// Whether `view` shows whole in the switcher's room.
  private func isInView(_ view: NSView) throws -> Bool {
    let switcher = try switcherView
    let frame = view.convert(view.bounds, to: switcher)
    return frame.minX >= -0.01 && frame.maxX <= switcher.bounds.maxX + 0.01
  }

  /// More than fit at their narrowest: the strip keeps its room between the
  /// buttons, which stay where they are with two Spaces, and its document is
  /// wider than what shows, with the last items out of sight (sidebar spec,
  /// "More Spaces than fit").
  @Test func moreThanFitScrollInTheSwitchersRoom() throws {
    w.host.addSpaces("2")
    setWidth(SidebarState.widthRange.lowerBound)
    let (downloadsBefore, plusBefore) = (try downloads, try plus)
    w.host.addSpaces("3", "4", "5", "6", "7", "8", "9", "10", "11", "12", "13", "14")
    settle()
    #expect(try plus == plusBefore)
    #expect(try downloads == downloadsBefore)
    let strip = try switcher
    #expect(try strip.minX - downloads.maxX == Metrics.Footer.switcherLeadingGap)
    #expect(try plus.minX - strip.maxX == Metrics.Footer.switcherTrailingGap)
    let switcher = try switcherView
    #expect(switcher.documentView.frame.width > switcher.clipView.bounds.width + 1)
    let views = itemViews
    #expect(views.count == 14)
    #expect(views.dropFirst().allSatisfy { nearly($0.frame.width, SpaceSwitcherView.minimumItemWidth, in: footer) })
    #expect(try isInView(views[0]))
    #expect(try !isInView(views[13]))
    #expect(footer.frame.width == SidebarState.widthRange.lowerBound)
  }

  /// A sideways scroll over an item moves the strip under the pointer, up to
  /// its end, where the last Space's item shows, and a layout pass leaves it
  /// there (sidebar spec, "Scrolling the strip").
  @Test func aSidewaysScrollMovesTheStrip() throws {
    _ = addFourteenSpaces()
    let views = itemViews
    let wheel = try #require(
      CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: 0, wheel2: -400, wheel3: 0))
    views[1].scrollWheel(with: try #require(NSEvent(cgEvent: wheel)))
    settle()
    let switcher = try switcherView
    #expect(switcher.clipView.bounds.minX > 0)
    #expect(nearly(switcher.clipView.bounds.maxX, switcher.documentView.frame.width, in: footer))
    #expect(try isInView(views[13]))
    #expect(try !isInView(views[0]))
    // The strip keeps such a scroll at its end too, from a swipe between
    // Spaces, but not one beside it.
    #expect(footer.scrollsSwitcher(at: switcher.convert(NSPoint(x: switcher.bounds.midX, y: 5), to: nil)))
    #expect(!footer.scrollsSwitcher(at: footer.convert(NSPoint(x: 1, y: 5), to: nil)))
    // A resize keeps the current Space's item in view.
    setWidth(SidebarState.widthRange.lowerBound + 1)
    #expect(try isInView(views[0]))
  }

  /// Showing a Space whose item is out of sight scrolls the strip until the
  /// item shows whole, as the wide one, after a layout pass; the New Space
  /// form's dot, after the last item, shows as the form opens.
  @Test func theCurrentSpacesItemScrollsIntoView() throws {
    let ids = addFourteenSpaces()
    w.controller.showSpace(ids[12])
    settle()
    let views = itemViews
    #expect(views[13].item?.isCurrent == true)
    #expect(nearly(views[13].frame.width, SpaceSwitcherView.wideItemWidth, in: footer))
    #expect(try isInView(views[13]))
    #expect(try !isInView(views[0]))
    // Back to the first: no further than shows it.
    w.controller.showSpace(FakeHost.homeID)
    settle()
    #expect(try isInView(itemViews[0]))
    #expect(try switcherView.clipView.bounds.minX == 0)
    w.model.newSpaceForm = NewSpaceFormState()
    settle()
    #expect(try isInView(try #require(view("clair.space.new"))))
  }

  /// Regression: with the pointer resting on an item, which stays the wide
  /// one, showing a Space out of sight from the keyboard left its item out
  /// of sight where nothing animates, as with Reduce Motion.
  @Test func theCurrentSpacesItemScrollsIntoViewUnderAHover() throws {
    let ids = addFourteenSpaces()
    let views = itemViews
    hover(views[0])
    #expect(views[0].isWide)
    w.controller.showSpace(ids[12])
    settle()
    #expect(try isInView(views[13]))
    hover(views[0], false)
  }

  /// The New Space form's dot after the items keeps its 34 pt, also where
  /// the items narrow.
  @Test(arguments: [164] as [CGFloat])
  func theNewSpaceDotKeepsItsWidth(width: CGFloat) throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7")
    setWidth(width)
    w.model.newSpaceForm = NewSpaceFormState()
    settle()
    let dot = try frame("clair.space.new")
    #expect(dot.width == SpaceSwitcherView.itemWidth)
    #expect(try dot.minX > items(7).last!.minX)
  }

  /// The New Space form hides the buttons, which keep their places, and
  /// shows a dot after the Spaces.
  @Test func theNewSpaceFormHidesTheButtons() throws {
    let before = try plus
    w.model.newSpaceForm = NewSpaceFormState()
    settle()
    #expect(view("clair.downloads")?.isHidden == true)
    #expect(view("clair.footerNew")?.isHidden == true)
    #expect(view("clair.spaceSwitcher")?.isHidden == false)
    #expect(view("clair.space.new") != nil)
    #expect(try plus == before)
  }

  /// VoiceOver reads the downloads button, the switcher and the plus, in
  /// that order.
  @Test func theControlsReadInOrder() throws {
    w.host.addSpaces("Work")
    settle()
    func elements(_ element: Any) -> [String] {
      guard let view = element as? NSView else { return [] }
      let identifier = view.accessibilityIdentifier()
      let mine = identifier.hasPrefix("clair.") && view.isAccessibilityElement() ? [identifier] : []
      return mine + (view.accessibilityChildren() ?? []).flatMap(elements)
    }
    #expect(elements(footer) == ["clair.downloads", "clair.spaceSwitcher", "clair.space.1", "clair.space.2", "clair.footerNew"])
  }

  /// With one Space, nine, and fourteen, which scroll in the narrowest, at
  /// both sidebar limits.
  @Test(arguments: [1, 9, 14])
  func theLayoutIsSoundAtEachSidebarWidth(spaces: Int) {
    if spaces > 1 { _ = w.host.addSpaces(Array((2...spaces).map(String.init))) }
    settle()
    width.isActive = false
    footer.removeFromSuperview()
    let sizes = [SidebarState.widthRange.lowerBound, SidebarState.widthRange.upperBound].map {
      NSSize(width: $0, height: Metrics.Footer.height)
    }
    expectSoundLayout(of: footer, sizes: sizes)
  }

  // MARK: Under the pointer

  /// Puts the test's pointer on `view`, or takes it off, and lets the
  /// switcher settle.
  private func hover(_ view: SpaceSwitcherItemView, _ isOver: Bool = true) {
    if isOver { view.takePointer() } else { view.losePointer() }
    view.hover.update()
    settle()
  }

  /// Nine Spaces in the default sidebar, a compact strip, the second with an
  /// icon and the first shown.
  private func addNineSpaces() {
    _ = w.host.createSpace(named: "2", icon: "💼")
    w.host.addSpaces("3", "4", "5", "6", "7", "8", "9")
    setWidth(SidebarState.defaultWidth)
  }

  /// The fill under the pointer is the item's size, 34 × 32 pt and 27 × 32
  /// where six Spaces' items have narrowed, so it covers no neighbour.
  @Test(arguments: [(400, 34), (243, 27)] as [(CGFloat, CGFloat)])
  func theFillIsTheItemsSize(width: CGFloat, item: CGFloat) throws {
    w.host.addSpaces("2", "3", "4", "5", "6")
    setWidth(width)
    let view = itemViews[2]
    #expect(view.fill.opacity == 0)
    hover(view)
    #expect(view.fill.opacity == 1)
    #expect(view.fill.frame == view.bounds)
    #expect(view.bounds.size == NSSize(width: item, height: 32))
    #expect(view.fill.cornerRadius == Metrics.IconButton.cornerRadius)
    hover(view, false)
    #expect(view.fill.opacity == 0)
  }

  /// A whole strip's looks: the current Space's dark dot, another's grey
  /// icon or light dot, and under the pointer its icon in full colour or
  /// its dot darker, with nothing moving.
  @Test func aWholeStripsItemsLook() throws {
    _ = w.host.createSpace(named: "2", icon: "💼")
    w.host.addSpaces("3")
    settle()
    let views = itemViews
    let frames = views.map(\.frame)
    typealias Item = SpaceSwitcherItemView
    #expect(views[0].look.dotInk == Item.currentDotOpacity)
    #expect(views[0].dot.opacity == 1)
    #expect(views[0].dot.bounds.width == SpaceSwitcherView.dotSize)
    #expect(views[1].greyIcon.opacity == Float(Item.otherOpacity))
    #expect(views[1].colourIcon.opacity == 0)
    #expect(views[1].dot.opacity == 0)
    #expect(views[1].greyIcon.contents != nil && views[1].colourIcon.contents != nil)
    #expect(views[2].look.dotInk == Item.otherDotOpacity)
    hover(views[1])
    #expect(views[1].colourIcon.opacity == 1)
    #expect(views[1].greyIcon.opacity == 0)
    #expect(views[1].fill.opacity == 1)
    hover(views[1], false)
    hover(views[2])
    #expect(views[2].look.dotInk == Item.hoveredDotOpacity)
    #expect(views[2].dot.bounds.width == SpaceSwitcherView.dotSize)
    #expect(views[2].fill.opacity == 1)
    // The current Space's, under the pointer, changes only by its fill.
    hover(views[2], false)
    hover(views[0])
    #expect(views[0].look.dotInk == Item.currentDotOpacity)
    #expect(itemViews.map(\.frame) == frames)
    hover(views[0], false)
  }

  /// A compact strip's looks at rest: the current Space's item is the wide
  /// one, with its large dark dot, and the others are small light dots,
  /// their icons too.
  @Test func aCompactStripsItemsLook() throws {
    addNineSpaces()
    let views = itemViews
    typealias Item = SpaceSwitcherItemView
    #expect(views[0].isWide)
    #expect(views[0].dot.bounds.width == SpaceSwitcherView.dotSize)
    #expect(views[0].look.dotInk == Item.currentDotOpacity)
    for view in views.dropFirst() {
      #expect(view.dot.bounds.width == SpaceSwitcherView.compactDotSize)
      #expect(view.dot.opacity == 1)
      #expect(view.look.dotInk == Item.otherDotOpacity)
      #expect(view.greyIcon.opacity == 0 && view.colourIcon.opacity == 0)
    }
  }

  /// In a compact strip the item under the pointer is the wide one, with its
  /// icon in full colour and no fill, and the current Space's a small dot;
  /// the strip keeps its width, and leaving puts it back (sidebar spec,
  /// "Switcher item under the pointer").
  @Test func theHoveredItemIsTheWideOneInACompactStrip() throws {
    addNineSpaces()
    let views = itemViews
    let strip = try switcher
    let resting = views.map(\.frame)
    hover(views[1])
    #expect(views[1].isWide && !views[0].isWide)
    #expect(nearly(views[1].frame.width, SpaceSwitcherView.wideItemWidth, in: footer))
    #expect(nearly(views[0].frame.width, views[2].frame.width, in: footer))
    #expect(views[1].colourIcon.opacity == 1)
    #expect(views[1].dot.opacity == 0)
    #expect(views[1].fill.opacity == 0)
    #expect(views[0].dot.bounds.width == SpaceSwitcherView.compactDotSize)
    #expect(views[0].look.dotInk == SpaceSwitcherItemView.otherDotOpacity)
    #expect(try switcher == strip)
    try expectEvenlySpaced(views.map { $0.convert($0.bounds, to: footer) }, in: strip, current: 1)
    // A Space without an icon shows the large dark dot.
    hover(views[1], false)
    hover(views[3])
    #expect(views[3].isWide)
    #expect(views[3].dot.bounds.width == SpaceSwitcherView.dotSize)
    #expect(views[3].look.dotInk == SpaceSwitcherItemView.currentDotOpacity)
    hover(views[3], false)
    #expect(views[0].isWide)
    #expect(views.map(\.frame) == resting)
    // Over the current Space's item, the strip is as at rest.
    hover(views[0])
    #expect(views.map(\.frame) == resting)
    #expect(views[0].fill.opacity == 0)
    hover(views[0], false)
  }

  /// A hover in a compact strip animates the items' layers and their slide,
  /// in a window that shows; with Reduce Motion on, nothing does, and the
  /// items are in their places at once.
  @Test(arguments: [false, true])
  func aHoverAnimatesUnlessReduceMotionIsOn(reducesMotion: Bool) throws {
    addNineSpaces()
    window.showOffScreen()
    defer { window.orderOut(nil) }
    try switcherView.reducesMotion = { reducesMotion }
    // So slow that it's still under way when the test looks.
    let motion = SpaceSwitcherView.wideMotion
    SpaceSwitcherView.wideMotion.duration = 5
    defer { SpaceSwitcherView.wideMotion = motion }
    let views = itemViews
    hover(views[3])
    let layers = [views[3].dot, views[0].dot, views[3].layer, views[0].layer]
    let moving = layers.contains { !($0?.animationKeys() ?? []).isEmpty }
    #expect(moving == !reducesMotion)
    // Where they go either way.
    #expect(nearly(views[3].frame.width, SpaceSwitcherView.wideItemWidth, in: footer))
    #expect(views[3].dot.bounds.width == SpaceSwitcherView.dotSize)
    hover(views[3], false)
  }

  /// "Switching Spaces in a compact strip": a change of the current Space
  /// moves the wide item without an animation.
  @Test func anotherSpaceShownInACompactStripDoesntSlide() throws {
    let ids = w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    setWidth(SidebarState.defaultWidth)
    window.showOffScreen()
    defer { window.orderOut(nil) }
    try switcherView.reducesMotion = { false }
    let views = itemViews
    // On the screen, and done with what coming there animated.
    try #require(settle { views[0].dot.presentation() != nil && views[0].dot.animationKeys() == nil })
    w.controller.showSpace(ids[2])
    settle()
    #expect(views[3].isWide)
    for layer in [views[3].dot, views[0].dot, views[3].layer, views[0].layer] {
      #expect(layer?.animationKeys() == nil)
    }
  }

  /// "Press" and "A drag" (sidebar spec, "A pressed switcher item"): all of
  /// the item shrinks, its fill and its icon as under the pointer, and goes
  /// back as the press becomes a drag.
  @Test func aPressShrinksTheItem() throws {
    _ = w.host.createSpace(named: "2", icon: "💼")
    settle()
    let view = itemViews[1]
    view.mouseDown(with: try mouse(.leftMouseDown, view))
    #expect(view.layer?.sublayerTransform.m11 == IconButton.pressedScale)
    #expect(view.fill.opacity == 1)
    #expect(view.colourIcon.opacity == 1 && view.greyIcon.opacity == 0)
    view.mouseDragged(with: try mouse(.leftMouseDragged, view, dx: 5))
    #expect(view.layer?.sublayerTransform.m11 == 1)
    #expect(view.fill.opacity == 0)
    view.cancelDrag()
    view.mouseUp(with: try mouse(.leftMouseUp, view, dx: 5))
  }

  // MARK: The tooltip

  /// Each item's tooltip is above the item's own frame on the screen, in
  /// the switcher's group, also once the item has widened under the pointer
  /// in a compact strip.
  @Test func eachItemsTooltipIsAboveTheItem() throws {
    addNineSpaces()
    let views = itemViews
    func onScreen(_ view: NSView) -> NSRect { window.convertToScreen(view.convert(view.bounds, to: nil)) }
    for view in views {
      let tooltip = try #require(view.tooltip)
      #expect(tooltip.placement == .above(onScreen(view)))
      #expect(tooltip.group == SpaceSwitcherView.tooltipGroup)
    }
    #expect(views[1].tooltip?.text == "2")
    #expect(views[1].tooltip?.shortcut == ["⌃", "2"])
    #expect(views[1].tooltip?.chip == nil)
    let narrow = onScreen(views[3])
    hover(views[3])
    #expect(onScreen(views[3]).width > narrow.width)
    #expect(views[3].tooltip?.placement == .above(onScreen(views[3])))
    #expect(tooltips.owner == views[3].tooltip)
    hover(views[3], false)
    #expect(tooltips.owner == nil)
  }

  /// A second profile gives the items' tooltips their profile's chip, and
  /// renaming it changes them, after a layout pass, with nothing telling the
  /// footer.
  @Test func theTooltipsChipFollowsTheProfiles() throws {
    w.host.addSpaces("2")
    settle()
    #expect(itemViews[0].tooltip?.chip == nil)
    _ = w.host.addProfile("Office")
    settle()
    #expect(itemViews[0].tooltip?.chip == "Default")
    w.host.renameProfile(FakeHost.defaultProfileID, to: "Personal")
    settle()
    #expect(itemViews[0].tooltip?.chip == "Personal")
  }

  /// The tooltip's keys follow the modifier the window read from Settings,
  /// after a layout pass, with nothing telling the footer.
  @Test func theTooltipsKeysFollowTheSpacesShortcut() throws {
    w.host.addSpaces("2")
    #expect(settle { itemViews.count == 2 && itemViews[1].tooltip?.shortcut == ["⌃", "2"] })
    w.model.spaceShortcutModifier = .command
    #expect(settle { itemViews[1].tooltip?.shortcut == ["⌘", "2"] })
  }

  // MARK: Making room during a reorder drag

  /// A mouse event at `dx` points from the middle of `item`.
  private func mouse(_ type: NSEvent.EventType, _ item: NSView, dx: CGFloat = 0) throws -> NSEvent {
    let point = item.convert(NSPoint(x: item.bounds.midX + dx, y: item.bounds.midY), to: nil)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
        context: nil, eventNumber: 7, clickCount: 1, pressure: 1))
  }

  /// Where the item is drawn in the strip: its drawing moves in a drag,
  /// while its view keeps its place.
  private func drawn(_ view: SpaceSwitcherItemView) -> NSRect { view.frame.offsetBy(dx: view.dragOffset, dy: 0) }

  /// Home, Work and Travel, left to right, and how far apart their items are.
  private func threeSpaces() throws -> (views: [SpaceSwitcherItemView], pitch: CGFloat) {
    w.host.addSpaces("Work", "Travel")
    try #require(settle { itemViews.count == 3 && itemViews.allSatisfy { $0.frame.width > 0 } })
    let views = itemViews
    return (views, views[2].frame.midX - views[1].frame.midX)
  }

  /// "Dragging past one item", "Dragging past two items", "Dragging back"
  /// and "Esc during the drag": each item the dragged one has passed is
  /// drawn the dragged item's width toward the place it left, the others
  /// stay, and Esc puts every item back with the order unchanged.
  @Test func theItemsADragPassesMakeRoom() throws {
    let (views, pitch) = try threeSpaces()
    let (home, work, travel) = (views[0], views[1], views[2])
    let width = travel.frame.width
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -pitch))
    #expect(work.dragOffset == width)
    #expect(home.dragOffset == 0)
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -2 * pitch))
    #expect(home.dragOffset == width && work.dragOffset == width)
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel))
    #expect(home.dragOffset == 0 && work.dragOffset == 0)
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -pitch))
    #expect(work.dragOffset == width)
    travel.cancelDrag()
    #expect(views.allSatisfy { $0.dragOffset == 0 })
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -pitch))
    #expect(w.host.spaces.map(\.name) == ["Home", "Work", "Travel"])
  }

  /// "Dragging past the end": the item stops in the first and in the last
  /// place, in a compact strip too, whose items aren't all as wide, and lands
  /// there.
  @Test(arguments: [false, true])
  func aDraggedItemStopsAtTheStripsEnds(compact: Bool) throws {
    w.host.addSpaces("2", "3", "4", "5", "6", "7", "8", "9")
    setWidth(compact ? SidebarState.defaultWidth : 400)
    let views = itemViews
    #expect(try switcherView.isCompact == compact)
    let item = views[4], first = views[0].frame, last = views[8].frame
    item.mouseDown(with: try mouse(.leftMouseDown, item))
    item.mouseDragged(with: try mouse(.leftMouseDragged, item, dx: -500))
    #expect(drawn(item).minX == first.minX)
    item.mouseDragged(with: try mouse(.leftMouseDragged, item, dx: 500))
    #expect(drawn(item).maxX == last.maxX)
    item.mouseUp(with: try mouse(.leftMouseUp, item, dx: 500))
    #expect(w.host.spaces.map(\.name).last == "5")
    #expect(settle { views.allSatisfy { $0.dragOffset == 0 } })
  }

  /// "Dropping": the dropped item's view takes the gap, and the items that
  /// made room are drawn just where they were before the new order was laid
  /// out, with no offset left.
  @Test func aDropMovesNothingButTheDroppedItem() throws {
    let (views, pitch) = try threeSpaces()
    let (home, work, travel) = (views[0], views[1], views[2])
    let first = home.frame.minX
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -2 * pitch))
    let before = [drawn(home), drawn(work)]
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -2 * pitch))
    // Until the new order is laid out, the items stay drawn where they were.
    #expect([drawn(home), drawn(work)] == before)
    #expect(w.host.spaces.map(\.name) == ["Travel", "Home", "Work"])
    // The new order is laid out, and the offsets go.
    #expect(settle { views.allSatisfy { $0.dragOffset == 0 } })
    #expect([drawn(home), drawn(work)] == before)
    #expect(travel.frame.minX == first)
  }

  /// A passed item slides over the switcher's motion; "Reduce Motion": it is
  /// in its new place at once.
  @Test(arguments: [false, true])
  func aPassedItemSlidesAside(reducesMotion: Bool) throws {
    let (views, pitch) = try threeSpaces()
    let (work, travel) = (views[1], views[2])
    window.showOffScreen()
    defer { window.orderOut(nil) }
    // On the screen, so its layers are ones Core Animation animates.
    try #require(settle { work.fill.presentation() != nil })
    try switcherView.reducesMotion = { reducesMotion }
    // So slow that it's still under way when the test looks.
    let motion = SpaceSwitcherView.motion
    SpaceSwitcherView.motion.duration = 5
    defer { SpaceSwitcherView.motion = motion }
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -pitch))
    #expect(work.dragOffset == travel.frame.width)
    #expect(!(work.fill.animationKeys() ?? []).isEmpty == !reducesMotion)
    // The dragged item itself follows the pointer without a slide.
    #expect(travel.fill.animation(forKey: "position") == nil)
    travel.cancelDrag()
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -pitch))
  }

  // MARK: The plus menu

  /// VoiceOver reads the plus as a menu button named "New", which it no
  /// longer gets from a pull-down's menu; and "No tooltip on the plus
  /// button", though "New" is its help.
  @Test func thePlusReadsAsAMenuButtonWithNoTooltip() {
    #expect(footer.plus.accessibilityRole() == .menuButton)
    #expect(footer.plus.accessibilityTitle() == "New")
    #expect(!footer.plus.showsTooltip)
  }

  /// Runs the run loop until `condition` holds, for what follows the model
  /// a turn later, or for at most two seconds.
  private func wait(until condition: () -> Bool) -> Bool {
    let deadline = Date.now + 2
    while !condition(), Date.now < deadline { RunLoop.main.run(until: .now + 0.01) }
    return condition()
  }

  /// "Opening" and "Closing": the plus turns an eighth of a turn into a ×
  /// and back, and the button's fill shows meanwhile; "Reduce Motion": at
  /// once.
  @Test(arguments: [false, true])
  func thePlusTurnsIntoAnX(reducesMotion: Bool) {
    footer.reducesMotion = { reducesMotion }
    let glyph = footer.plusGlyph
    glyph.holdAnimations()
    footer.plus.losePointer()
    footer.plus.hover.update()
    var fill: CGFloat { footer.plus.fillLayer.backgroundColor?.alpha ?? 0 }
    #expect(fill == 0)
    w.model.isPlusMenuOpen = true
    #expect(wait { footer.plus.isOpen })
    #expect(glyph.angle == Metrics.PlusMenu.turn)
    #expect(fill > 0)
    #expect((glyph.glyph.animation(forKey: RotatingGlyphView.turnKey) != nil) == !reducesMotion)
    w.model.isPlusMenuOpen = false
    #expect(wait { !footer.plus.isOpen })
    #expect(glyph.angle == 0)
    #expect(fill == 0)
  }

  /// The press, with its drag and its release or Esc, posted for the button to
  /// follow as it opens the popover; returns whether it was open before the
  /// release.
  private func press(
    to row: Int, escapingFirst escapes: Bool = false, presenter: PlusMenuPresenter
  ) throws -> Bool {
    let button = footer.plus
    let start = button.convert(NSPoint(x: button.bounds.midX, y: button.bounds.midY), to: nil)
    func event(_ type: NSEvent.EventType, at point: NSPoint) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    let escape = try #require(
      NSEvent.keyEvent(
        with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}",
        isARepeat: false, keyCode: 53))
    var wasOpen = false
    var next: PressEvents?
    /// Gives the button its next event, once it has had the one before.
    func post(_ event: NSEvent?) {
      next?.end()
      next = event.map { PressEvents([$0]) }
      next?.post()
    }
    var release: NSEvent?
    let original = try #require(button.onPress)
    defer { button.onPress = original }
    button.onPress = { [window] press in
      original(press)
      switch press {
      case .began:
        wasOpen = presenter.isOpen
        guard let panel = presenter.panel, let row = presenter.view?.rows[row] else { return }
        let middle = row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil)
        let target = window.convertPoint(fromScreen: panel.convertPoint(toScreen: middle))
        release = try? event(.leftMouseUp, at: target)
        post(try? event(.leftMouseDragged, at: target))
      case .moved: post(escapes ? escape : release)
      default: break
      }
    }
    button.mouseDown(with: try event(.leftMouseDown, at: start))
    next?.end()
    // The release after an Esc: the button no longer follows the press.
    if escapes, let release { window.sendEvent(release) }
    return wasOpen
  }

  /// "Press, move and release": the popover is open before the release, and
  /// releasing on New Folder makes a folder, through the button's own
  /// following of the pointer.
  @Test func pressMoveAndReleaseChooses() throws {
    window.showOffScreen()
    window.takeKeyboard()
    defer { window.orderOut(nil) }
    let presenter = w.controller.plusMenuPresenter
    presenter.reducesMotion = { true }
    defer { presenter.close() }
    let folders = PinsLogic.allFolders(w.model.pinnedItems).count
    #expect(try press(to: 1, presenter: presenter))
    #expect(!presenter.isOpen)
    #expect(wait { PinsLogic.allFolders(w.model.pinnedItems).count == folders + 1 })
  }

  /// A regression: Esc while the press was held didn't reach the popover,
  /// and the release over New Folder still made a folder.
  @Test func escWhileThePressIsHeldChoosesNothing() throws {
    window.showOffScreen()
    window.takeKeyboard()
    defer { window.orderOut(nil) }
    let presenter = w.controller.plusMenuPresenter
    presenter.reducesMotion = { true }
    defer { presenter.close() }
    let folders = PinsLogic.allFolders(w.model.pinnedItems).count
    #expect(try press(to: 1, escapingFirst: true, presenter: presenter))
    #expect(!presenter.isOpen)
    // The release that follows reaches the window, and makes nothing.
    RunLoop.main.run(until: .now + 0.1)
    #expect(PinsLogic.allFolders(w.model.pinnedItems).count == folders)
  }

  // MARK: Following the model

  @Test func theDownloadsButtonReadsItsProgressAndTheUnseenDownloads() throws {
    let button = try #require(view("clair.downloads"))
    #expect(button.accessibilityValue() as? String == "")
    w.browser.setDownloads(
      [FakeDownload(id: "a", fileName: "a.txt", received: 50, total: 100)],
      progress: DownloadProgress(count: 1, isIndeterminate: false, fraction: 0.5))
    settle()
    #expect(button.accessibilityValue() as? String == 0.5.formatted(.percent))
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", state: .complete, received: 100, total: 100)])
    settle()
    #expect(button.accessibilityValue() as? String == "New")
  }

  /// The pointer over the button opens the list, and its tooltip says what a click
  /// does then, with a latest download to show or without. VoiceOver, with no
  /// pointer, opens and closes the list with an action.
  @Test func theDownloadsButtonOpensTheList() throws {
    let button = try #require(view("clair.downloads") as? IconButton)
    #expect(button.accessibilityCustomActions() == nil)
    w.browser.setDownloads([FakeDownload(id: "a", fileName: "a.txt", state: .complete)])
    settle()
    #expect(button.accessibilityLabel() == "Downloads")
    w.browser.downloadedFiles["a"] = URL(filePath: "/nowhere/a.txt")
    button.hoverChanged(true)
    #expect(w.model.isDownloadsListOpen)
    #expect(button.help == "Open downloads folder")
    button.hoverChanged(false)
    w.browser.latestDownload = "a"
    button.hoverChanged(true)
    #expect(button.help == "Show latest download in Finder")
    button.hoverChanged(false)
    w.model.showDownloadsList(false)
    settle()
    for (name, opens) in [("Show Downloads", true), ("Hide Downloads", false)] {
      let action = try #require(button.accessibilityCustomActions()?.first)
      #expect(action.name == name)
      _ = action.handler?()
      settle()
      #expect(w.model.isDownloadsListOpen == opens)
    }
  }

  /// The downloads button's frame, which Chromium's bubbles may hang from,
  /// as it's laid out when asked.
  @Test func answersTheDownloadsButtonsFrame() throws {
    let other = SidebarFooterView(model: w.model, actions: w.controller)
    other.frame = NSRect(x: 0, y: 0, width: 300, height: Metrics.Footer.height)
    window.contentView?.addSubview(other)
    settle()
    let button = try #require(other.subviews.lazy.compactMap { $0.firstSubview(identifier: "clair.downloads") }.first)
    let frames = other.controlFrames()
    #expect(frames[.downloads] == button.convert(button.bounds, to: other))
    #expect(frames[.downloads]?.minX == Metrics.Footer.inset)
  }
}

extension NSView {
  /// The first view inside this one with the accessibility identifier.
  fileprivate func firstSubview(identifier: String) -> NSView? {
    if accessibilityIdentifier() == identifier { return self }
    return subviews.lazy.compactMap { $0.firstSubview(identifier: identifier) }.first
  }
}

/// Dragging a Space's item along the switcher, and clicking one while the
/// command bar shows, in a window on the fake host (spaces spec, "Reordering
/// Spaces" and "Switching Spaces").
@MainActor
@Suite(.serialized)
struct SpaceSwitcherPressTests {
  private let host: FakeHost
  private let browser: FakeBrowser
  private let controller: BrowserWindowController

  init() {
    (host, browser, controller) = spacesWindow(["Work", "Travel"], suite: "SpaceSwitcherPressTests")
    settle()
  }

  private func settle() {
    runLoopTurn()
    controller.rootViewController.view.layoutSubtreeIfNeeded()
  }

  /// Lets the window's tasks run too, such as the one that shows the command
  /// bar once the model has it.
  private func settleTasks() async throws {
    try await Task.sleep(for: .milliseconds(200))
    settle()
  }

  /// The switcher's items, left to right.
  private var items: [SpaceSwitcherItemView] {
    func find(in view: NSView) -> [SpaceSwitcherItemView] {
      ((view as? SpaceSwitcherItemView).map { [$0] } ?? []) + view.subviews.flatMap(find)
    }
    return find(in: controller.rootViewController.view).filter { $0.item != nil }.sorted { $0.frame.minX < $1.frame.minX }
  }

  private var names: [String] { host.spaces.map(\.name) }

  /// A mouse event at `dx` points from the middle of `item`.
  private func mouse(_ type: NSEvent.EventType, _ item: NSView, dx: CGFloat = 0) throws -> NSEvent {
    let point = item.convert(NSPoint(x: item.bounds.midX + dx, y: item.bounds.midY), to: nil)
    return try #require(
      NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [], timestamp: 0,
        windowNumber: controller.browserWindow.windowNumber, context: nil, eventNumber: 7, clickCount: 1, pressure: 1))
  }

  private func key(
    _ type: NSEvent.EventType, code: UInt16, _ characters: String, isARepeat: Bool = false
  ) throws -> NSEvent {
    try #require(
      NSEvent.keyEvent(
        with: type, location: .zero, modifierFlags: [], timestamp: 0,
        windowNumber: controller.browserWindow.windowNumber, context: nil, characters: characters,
        charactersIgnoringModifiers: characters, isARepeat: isARepeat, keyCode: code))
  }

  /// Drags Travel's item 70 pt to the left, past Home's, and lets go there,
  /// pressing Esc on the way when `escape` is set.
  private func dragTravelToTheFront(escape: Bool) throws {
    let travel = try #require(items.last)
    let start = travel.frame
    // Where the item is drawn: its drawing follows the pointer, while its
    // view keeps its place in the strip.
    func drawn() -> NSRect { travel.frame.offsetBy(dx: travel.dragOffset, dy: 0) }
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    settle()
    #expect(drawn().minX < start.minX - 60, "The item doesn't follow the pointer")
    if escape {
      // Esc goes no further; other keys do, and so does the repeat of an Esc
      // held since before the drag, which cancels nothing.
      #expect(travel.handleKey(try key(.keyDown, code: 0, "a")) != nil)
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) != nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
      settle()
      #expect(drawn().minX < start.minX - 60, "A repeat cancelled the drag")
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
      settle()
      #expect(drawn() == start, "Esc didn't put the item back")
      // The rest of the press does nothing.
      travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -80))
      settle()
      #expect(drawn() == start)
    }
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    settle()
    if escape {
      // Esc's repeats and release, after the mouse's, are the item's too;
      // the next Esc, after the press, isn't.
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) == nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) == nil)
      #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
      #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
    }
  }

  @Test func aDropMovesTheSpace() throws {
    try dragTravelToTheFront(escape: false)
    #expect(names == ["Travel", "Home", "Work"])
  }

  /// In a compact strip the wide item stays where it is during a press and
  /// its drag, though the pointer is on the pressed item, and the drop moves
  /// the Space.
  @Test func aDropMovesTheSpaceInACompactStrip() throws {
    host.addSpaces(["4", "5", "6", "7", "8", "9"])
    settle()
    let views = items
    let last = try #require(views.last)
    #expect(views[0].isWide && last.isCompact)
    last.mouseDown(with: try mouse(.leftMouseDown, last))
    last.takePointer()
    last.hover.update()
    settle()
    #expect(views[0].isWide && !last.isWide, "The wide item changed during a press")
    let distance = views[0].frame.midX - last.frame.midX
    last.mouseDragged(with: try mouse(.leftMouseDragged, last, dx: distance))
    settle()
    #expect(views[0].isWide && !last.isWide, "The wide item changed during a drag")
    last.mouseUp(with: try mouse(.leftMouseUp, last, dx: distance))
    settle()
    #expect(names.first == "9")
    // Released, the item under the pointer is the wide one.
    #expect(last.isWide)
    // Off it, for the app's tooltip, which other suites read.
    last.losePointer()
    last.hover.update()
  }

  @Test func escCancelsTheDrag() throws {
    var ended = 0
    let observer = NotificationCenter.default.addObserver(
      forName: SidebarDragItem.dragEnded, object: nil, queue: nil) { _ in ended += 1 }
    defer { NotificationCenter.default.removeObserver(observer) }
    try dragTravelToTheFront(escape: true)
    #expect(names == ["Home", "Work", "Travel"])
    // Every sidebar drag says when it ends.
    #expect(ended == 1)
  }

  /// Once Esc has cancelled the drag and been released, another Esc before
  /// the mouse's release is the page's: there's no drag left to cancel.
  @Test func aSecondEscIsThePages() throws {
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) == nil)
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    #expect(names == ["Home", "Work", "Travel"])
  }

  /// The taken Esc let go in another app, unseen: the next Esc, its repeats
  /// and its release are the page's.
  @Test func anEscReleasedElsewhereIsLetGo() throws {
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) == nil)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}")) != nil)
    #expect(travel.handleKey(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true)) != nil)
    #expect(travel.handleKey(try key(.keyUp, code: 53, "\u{1B}")) != nil)
  }

  /// Esc during the drag goes through the window's key monitor and stops
  /// there: the view that has the keyboard, as a page would, never gets it
  /// or its release, while other keys reach it. AppKit gives a
  /// key to its own key window, which this one stays until the run loop runs.
  @Test func escNeverReachesThePage() throws {
    let recorder = KeyRecorderView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    controller.pageArea.card.addSubview(recorder)
    controller.browserWindow.makeKeyAndOrderFront(nil)
    defer { controller.browserWindow.orderOut(nil) }
    controller.browserWindow.makeFirstResponder(recorder)
    let travel = try #require(items.last)
    travel.mouseDown(with: try mouse(.leftMouseDown, travel))
    travel.mouseDragged(with: try mouse(.leftMouseDragged, travel, dx: -70))
    NSApp.sendEvent(try key(.keyDown, code: 0, "a"))
    NSApp.sendEvent(try key(.keyUp, code: 0, "a"))
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}"))
    travel.mouseUp(with: try mouse(.leftMouseUp, travel, dx: -70))
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}", isARepeat: true))
    NSApp.sendEvent(try key(.keyUp, code: 53, "\u{1B}"))
    #expect(recorder.keys == ["down 0", "up 0"])
    #expect(names == ["Home", "Work", "Travel"])
    // After the press, Esc is the page's again.
    NSApp.sendEvent(try key(.keyDown, code: 53, "\u{1B}"))
    #expect(recorder.keys.last == "down 53")
  }

  /// Switching to Work, which has no tab here, opens the command bar. The
  /// first click on Travel's item switches to Travel: the command bar's
  /// scrim doesn't take presses in the sidebar.
  @Test func theFirstClickOnASpaceUnderTheCommandBarSwitches() async throws {
    // On screen, so the press finds its window.
    controller.browserWindow.showOffScreen()
    defer { controller.browserWindow.orderOut(nil) }
    controller.showSpace(host.spaces[1].spaceID)
    try await settleTasks()
    #expect(controller.model.commandBar != nil)
    #expect(controller.overlays.commandBarView != nil)
    let travel = try #require(items.last)
    let down = try mouse(.leftMouseDown, travel)
    // The view AppKit gives the press to.
    let root = controller.rootViewController.view
    let hit = root.hitTest(try #require(root.superview).convert(down.locationInWindow, from: nil))
    #expect(hit === travel)
    // What the window's monitor does before the press reaches the item.
    controller.overlays.pressBegan(down)
    #expect(controller.model.commandBar == nil)
    travel.mouseDown(with: down)
    travel.mouseUp(with: try mouse(.leftMouseUp, travel))
    #expect(browser.shownSpaceID == host.spaces[2].spaceID)
  }

  /// A press on the page beside the command bar still only closes it.
  @Test func aPressOnThePageOnlyClosesTheCommandBar() async throws {
    controller.newTab()
    try await settleTasks()
    #expect(controller.overlays.commandBarView != nil)
    let root = controller.rootViewController.view
    let card = controller.pageArea.card
    let point = card.convert(NSPoint(x: card.bounds.maxX - 20, y: card.bounds.maxY - 20), to: root.superview)
    let hit = try #require(root.hitTest(point))
    #expect(hit is ClickCatcherView)
    hit.mouseDown(with: try mouse(.leftMouseDown, hit))
    #expect(controller.model.commandBar == nil)
    #expect(browser.shownSpaceID == FakeHost.homeID)
  }
}

/// Records the keys that reach it, as the page would get them.
private final class KeyRecorderView: NSView {
  var keys: [String] = []
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) { keys.append("down \(event.keyCode)") }
  override func keyUp(with event: NSEvent) { keys.append("up \(event.keyCode)") }
}
