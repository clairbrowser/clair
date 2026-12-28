// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The Space pager, its pages and the Space header.
@MainActor
@Suite(.serialized)
struct SpacePagerTests {
  /// The tests' windows, kept: a field focuses itself in a task that may run
  /// after its test ends.
  private static var windows: [NSWindow] = []

  private let w = PinWindow(suite: "SpacePagerTests")
  private let window: NSWindow
  private let pager: SpacePagerView

  /// A window with a pinned tab and a Today tab, and its pager in a window of
  /// its own.
  init() {
    w.host.addPin(url: "https://mail.example/", title: "Mail")
    w.browser.addTab(title: "News")
    pager = SpacePagerView(model: w.model, actions: w.controller)
    pager.frame = NSRect(x: 0, y: 0, width: 228, height: 600)
    window = NSWindow(contentRect: pager.frame, styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView?.addSubview(pager)
    Self.windows.append(window)
    settle()
  }

  /// Lets the views follow the model, and lays them out.
  private func settle(for seconds: TimeInterval? = nil) {
    if let seconds { RunLoop.main.run(until: .now + seconds) } else { runLoopTurn() }
    pager.layoutSubtreeIfNeeded()
  }

  private var header: SpaceHeaderView? { pager.page?.header }

  /// An event at `point` of the header.
  private func event(_ type: NSEvent.EventType, at point: NSPoint, in header: SpaceHeaderView) throws -> NSEvent {
    try #require(
      NSEvent.mouseEvent(
        with: type, location: header.convert(point, to: nil), modifierFlags: [], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
  }

  /// So slow that a slide is still under way when a test looks.
  private func slowSlides() {
    pager.slideResponse = 60
    pager.cancelDuration = 60
  }

  /// "Opening the form" and "Reduce Motion" (spaces spec, "The New Space
  /// form's motion"): the form takes the page's place, and each slides.
  @Test(arguments: [false, true])
  func theFormTakesThePagesPlace(reducesMotion: Bool) {
    pager.reducesMotion = { reducesMotion }
    slowSlides()
    // Core Animation drops an animation in a window that doesn't show.
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    let page = pager.page
    #expect(page != nil)
    #expect(pager.form == nil)
    w.controller.beginNewSpace()
    settle()
    #expect(pager.page == nil)
    #expect(pager.form != nil)
    #expect(pager.leaving === (reducesMotion ? nil : page))
    for view in [pager.form, page] as [NSView?] {
      #expect((view?.layer?.animation(forKey: "slide") != nil) == !reducesMotion)
    }
  }

  /// "Cancelling" and "Reduce Motion": the page takes the form's place, and
  /// the form fades as it goes. What has left is gone, though the name was
  /// typed as the form came in.
  @Test(arguments: [false, true])
  func aCancelledFormGivesThePlaceBack(reducesMotion: Bool) {
    pager.reducesMotion = { reducesMotion }
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    let page = pager.page
    w.controller.beginNewSpace()
    settle()
    w.model.newSpaceForm?.name = "Work"
    #expect(runLoop(within: 10) { pager.leaving == nil })
    #expect(page?.superview == nil)
    slowSlides()
    let form = pager.form
    w.controller.cancelNewSpace()
    settle()
    #expect(pager.page != nil)
    #expect(pager.form == nil)
    #expect(pager.leaving === (reducesMotion ? nil : form))
    #expect((form?.layer?.animation(forKey: "fade") != nil) == !reducesMotion)
  }

  /// "Cancelling as the form comes in": the page on its way out comes back,
  /// rather than a new one at the top of its list, and stays once the form
  /// has gone.
  @Test func aFormCancelledAsItComesInBringsThePageBack() {
    pager.reducesMotion = { false }
    pager.slideResponse = 60
    let page = pager.page
    w.controller.beginNewSpace()
    settle()
    #expect(pager.leaving === page)
    w.controller.cancelNewSpace()
    settle()
    #expect(pager.page === page)
    #expect(page?.isLeaving == false)
    #expect(runLoop(within: 10) { pager.leaving == nil })
    #expect(page?.superview === pager)
  }

  /// The form hides the URL field and the favorites, which moves the pager's
  /// top up: a regression, the page leaving for it jumped up too, and the
  /// form leaving jumped down.
  @Test func whatLeavesStaysAsFarDown() throws {
    pager.reducesMotion = { false }
    slowSlides()
    let content = try #require(window.contentView)
    func top(_ view: NSView?) throws -> CGFloat {
      let view = try #require(view)
      return content.bounds.maxY - view.convert(view.bounds, to: content).maxY
    }
    /// The pager from `y` points down, as the sidebar's layout moves it.
    func place(_ y: CGFloat) {
      pager.frame = NSRect(x: 0, y: 0, width: 228, height: content.bounds.height - y)
      settle()
    }
    place(110)
    w.controller.beginNewSpace()
    place(40)
    #expect(pager.leaving is SpacePageView)
    #expect(try top(pager.leaving) == 110)
    #expect(try top(pager.form) == 40)
    w.controller.cancelNewSpace()
    place(110)
    #expect(pager.leaving is NewSpaceFormView)
    #expect(try top(pager.leaving) == 40)
    #expect(try top(pager.page) == 110)
  }

  /// A Space made in the form shows by the Space's slide, the form going at
  /// once.
  @Test func aSpaceMadeInTheFormShowsWithoutTheFormsSlide() throws {
    pager.reducesMotion = { false }
    slowSlides()
    w.controller.beginNewSpace()
    settle()
    let space = try #require(w.model.shownSpace)
    w.model.newSpaceForm = nil
    w.model.spaceSlide = SpaceSlide(fromSpace: space, fromTabs: w.model.tabs, fromTrailing: true)
    settle()
    #expect(pager.form == nil && pager.leaving == nil)
    #expect(pager.outgoing != nil)
  }

  /// The lines at the list's edges follow its rows and its scrolling, with
  /// nothing telling them: each shows only while rows are hidden past it.
  @Test func theEdgeLinesFollowTheList() throws {
    let page = try #require(pager.page)
    func lines() -> [Bool] { [page.topLine.isShown, page.bottomLine.isShown] }
    #expect(lines() == [false, false])
    for index in 0..<20 { w.browser.addTab(title: "Tab \(index)") }
    settle()
    #expect(lines() == [false, true])
    let scroll = try #require(page.subviews.lazy.compactMap { $0 as? TabListScrollView }.first)
    let table = try #require(scroll.documentView)
    func move(to y: CGFloat) {
      scroll.contentView.scroll(to: NSPoint(x: 0, y: y))
      scroll.reflectScrolledClipView(scroll.contentView)
    }
    move(to: 100)
    #expect(lines() == [true, true])
    move(to: table.frame.height + TabListTable.slack - scroll.contentView.bounds.height)
    #expect(lines() == [true, false])
  }

  /// A pager with no width yet still ends its slide, however many layouts
  /// come before it has one.
  @Test func aSlideWithoutAWidthStillEnds() throws {
    pager.frame.size.width = 0
    let space = try #require(w.model.shownSpace)
    w.model.spaceSlide = SpaceSlide(fromSpace: space, fromTabs: w.model.tabs, fromTrailing: true)
    for _ in 0..<3 {
      pager.needsLayout = true
      settle()
    }
    #expect(pager.outgoing == nil)
    runLoop(within: 2) { w.model.spaceSlide == nil }
    #expect(w.model.spaceSlide == nil)
  }

  @Test func theFormEndsASlide() throws {
    let space = try #require(w.model.shownSpace)
    w.model.spaceSlide = SpaceSlide(fromSpace: space, fromTabs: w.model.tabs, fromTrailing: false)
    settle()
    w.controller.beginNewSpace()
    settle()
    #expect(w.model.spaceSlide == nil)
    #expect(pager.outgoing == nil)
  }

  @Test func aClickOnTheHeaderCollapsesThePinnedSection() throws {
    let header = try #require(header)
    #expect(!w.model.isPinnedSectionCollapsed)
    header.mouseDown(with: try event(.leftMouseDown, at: NSPoint(x: 120, y: 16), in: header))
    header.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: 120, y: 16), in: header))
    #expect(w.model.isPinnedSectionCollapsed)
    // A release away from the header does nothing.
    header.mouseDown(with: try event(.leftMouseDown, at: NSPoint(x: 120, y: 16), in: header))
    header.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: 120, y: 200), in: header))
    #expect(w.model.isPinnedSectionCollapsed)
  }

  @Test func theHeadersMenuStaysAwayFromItsField() throws {
    let header = try #require(header)
    let strip = try event(.rightMouseDown, at: NSPoint(x: 8, y: 16), in: header)
    #expect(header.menu(for: strip)?.items.map(\.title).contains("Rename Space…") == true)
    w.controller.beginRenamingSpace()
    settle()
    #expect(header.menu(for: strip) == nil)
    // Below the field, where the list's room starts, the menu still opens.
    #expect(header.menu(for: try event(.rightMouseDown, at: NSPoint(x: 8, y: Metrics.SpaceHeader.height + 1), in: header)) != nil)
    w.controller.endEditingSpaceHeader()
    settle()
    #expect(header.menu(for: strip) != nil)
  }

  // MARK: Layout

  private func find<View: NSView>(_ type: View.Type, _ identifier: String, in view: NSView? = nil) -> View? {
    for child in (view ?? pager).subviews {
      if let found = child as? View, found.accessibilityIdentifier() == identifier { return found }
      if let found = find(type, identifier, in: child) { return found }
    }
    return nil
  }

  /// Lays the pager out at each width, in the state the test put it in, and
  /// fails, as `expectSoundLayout` does, on an ambiguous view or a constraint
  /// AppKit can't satisfy, and on any of `controls` lying past the pager's
  /// edges or not showing.
  private func expectSound(
    _ controls: [String] = [], widths: [CGFloat] = [164, 500], height: CGFloat = 600,
    sourceLocation: SourceLocation = #_sourceLocation
  ) async {
    let start = LayoutLogMark()
    for width in widths {
      pager.frame.size = NSSize(width: width, height: height)
      settle()
      for view in LayoutCheck.ambiguousViews(in: pager) {
        Issue.record("\(LayoutCheck.name(of: view)) is ambiguous at \(width)", sourceLocation: sourceLocation)
      }
      for identifier in controls {
        guard let view = find(NSView.self, identifier), !view.isHiddenOrHasHiddenAncestor else {
          Issue.record("\(identifier) doesn't show at \(width)", sourceLocation: sourceLocation)
          continue
        }
        let frame = view.convert(view.bounds, to: pager)
        // One backing pixel either way.
        let pixel = onePixel(of: pager)
        if frame.minX < -pixel || frame.maxX > width + pixel || frame.width <= 0 {
          Issue.record("\(identifier) is at \(frame) in a pager \(width) wide", sourceLocation: sourceLocation)
        }
      }
    }
    do {
      for entry in try await appKitLayoutErrors(since: start) {
        Issue.record("AppKit: \(entry.message.prefix(600))", sourceLocation: sourceLocation)
      }
    } catch {
      Issue.record("AppKit's layout errors couldn't be read: \(error)", sourceLocation: sourceLocation)
    }
  }

  /// Under the pointer, with pinned tabs: the chevron, the name slid aside
  /// for it, and More, the name cut short before More in a narrow sidebar.
  @Test func theHoveredHeaderLaysOutSoundly() async throws {
    w.controller.renameSpace(try #require(w.model.shownSpace).spaceID, to: String(repeating: "Long name ", count: 6))
    settle()
    let strip = try #require(find(SpaceHeaderStrip.self, "clair.spaceName"))
    strip.hover.mouseEntered(with: try enterExit(.mouseEntered))
    settle(for: 0.3)
    await expectSound(["clair.pinnedChevron", "clair.spaceMore"])
    let chevron = try #require(find(NSView.self, "clair.pinnedChevron"))
    let more = try #require(find(NSView.self, "clair.spaceMore"))
    // The icon and the name's row, beside the strip.
    let name = try #require(strip.superview?.subviews.first { $0 is NSStackView }).frame
    #expect(name.minX > chevron.frame.maxX)
    #expect(name.maxX <= more.frame.minX)
    // At once, as in Arc: More doesn't fade.
    strip.hover.mouseExited(with: try enterExit(.mouseExited))
    #expect(more.isHidden)
    settle(for: 0.3)
  }

  /// A Space with an icon: the chevron takes the icon's place at once, and
  /// gives it back at once, while the name stays where it is.
  @Test func theChevronTakesTheIconsPlace() throws {
    let header = try #require(header)
    header.reducesMotion = { false }
    let spaceID = try #require(w.model.shownSpace).spaceID
    w.controller.setIcon("🌴", forSpace: spaceID)
    settle()
    let strip = try #require(find(SpaceHeaderStrip.self, "clair.spaceName"))
    let icon = try #require(find(IconPickerView.self, "clair.spaceIconField"))
    let chevron = try #require(find(NSView.self, "clair.pinnedChevron"))
    let row = try #require(header.subviews.compactMap { $0 as? NSStackView }.first)
    let name = try #require(row.arrangedSubviews.last)
    func nameStart() -> CGFloat { name.convert(name.bounds, to: header).minX }
    let start = nameStart()
    #expect(chevron.isHidden)

    // Read with no wait: nothing fades or slides.
    strip.hover.mouseEntered(with: try enterExit(.mouseEntered))
    pager.layoutSubtreeIfNeeded()
    #expect(icon.isHiddenOrHasHiddenAncestor)
    #expect(!chevron.isHidden)
    #expect(chevron.layer?.animation(forKey: "fade") == nil)
    #expect(nameStart() == start)

    // The icon removed under the pointer: the name keeps clear of the chevron.
    w.controller.setIcon(nil, forSpace: spaceID)
    settle()
    #expect(nameStart() == start)
    w.controller.setIcon("🌴", forSpace: spaceID)
    settle()
    #expect(nameStart() == start)
    #expect(icon.isHiddenOrHasHiddenAncestor)

    // Picking another shows the icon, which the picker points at.
    icon.openPicker = {}
    w.controller.beginChangingSpaceIcon()
    settle()
    #expect(!icon.isHiddenOrHasHiddenAncestor)
    #expect(chevron.isHidden)
    w.controller.endEditingSpaceHeader()
    settle()
    #expect(icon.isHiddenOrHasHiddenAncestor)

    strip.hover.mouseExited(with: try enterExit(.mouseExited))
    pager.layoutSubtreeIfNeeded()
    #expect(!icon.isHiddenOrHasHiddenAncestor)
    #expect(chevron.isHidden)
    #expect(nameStart() == start)
  }

  /// Renaming: the field takes the room before Done, both in the sidebar.
  @Test func theRenameFieldLaysOutSoundly() async throws {
    w.controller.beginRenamingSpace()
    settle()
    await expectSound(["clair.spaceNameField", "clair.spaceRenameDone"])
    let field = try #require(find(NSView.self, "clair.spaceNameField"))
    let done = try #require(find(NSView.self, "clair.spaceRenameDone"))
    #expect(field.convert(field.bounds, to: pager).maxX <= done.convert(done.bounds, to: pager).minX)
    w.controller.endEditingSpaceHeader()
    settle()
  }

  /// Picking the icon: the picker and its dashed square where the icon goes.
  @Test func theIconPickerLaysOutSoundly() async throws {
    let picker = try #require(find(IconPickerView.self, "clair.spaceIconField"))
    picker.openPicker = {}
    w.controller.beginChangingSpaceIcon()
    settle()
    await expectSound(["clair.spaceIconField"])
    w.controller.endEditingSpaceHeader()
    settle()
  }

  /// "The New Space form in a narrow sidebar" (spaces spec), at each side of
  /// both widths, going narrower and wider again.
  @Test func theFormsProfileRowFollowsTheWidth() throws {
    pager.reducesMotion = { true }
    w.controller.beginNewSpace()
    for width in [228, 227, 191, 190, 164, 191, 228] as [CGFloat] {
      pager.frame.size.width = width
      settle()
      let popup = try #require(find(NSView.self, "clair.profilePopup"))
      let person = try #require(find(NSView.self, "person.crop.circle"))
      let info = try #require(find(NSView.self, "info.circle"))
      let row = try #require(popup.superview?.superview)
      #expect(person.isHiddenOrHasHiddenAncestor == (width <= 227), "\(width)")
      #expect(row.frame.height == (width <= 190 ? 60 : 36), "\(width)")
      let place = popup.convert(popup.bounds, to: row), about = info.convert(info.bounds, to: row)
      if width <= 190 {
        #expect(place.minY >= 29 && place.maxX == row.bounds.maxX - 16, "\(width): \(place)")
      } else {
        #expect(abs(place.midY - row.bounds.midY) <= 1 && place.maxX < about.minX, "\(width): \(place)")
      }
    }
    w.controller.cancelNewSpace()
    settle()
  }

  /// The New Space form, in the narrowest sidebar and a short window too.
  @Test func theFormLaysOutSoundly() async {
    pager.reducesMotion = { true }
    w.controller.beginNewSpace()
    settle()
    let controls = ["clair.newSpaceIcon", "clair.newSpaceName", "clair.profilePopup", "clair.createSpace", "clair.cancelNewSpace"]
    await expectSound(controls, widths: [164, 200, 500])
    await expectSound(controls, widths: [164], height: 250)
    w.controller.cancelNewSpace()
    settle()
  }

  // MARK: Following the model

  /// The Space's name and icon show as the model has them, after a layout
  /// pass, with nothing telling the header.
  @Test func theNameAndTheIconFollowTheModel() throws {
    let spaceID = try #require(w.model.shownSpace).spaceID
    let strip = try #require(find(SpaceHeaderStrip.self, "clair.spaceName"))
    let picker = try #require(find(IconPickerView.self, "clair.spaceIconField"))
    #expect(picker.isHiddenOrHasHiddenAncestor)
    w.controller.renameSpace(spaceID, to: "Travel")
    w.controller.setIcon("🌴", forSpace: spaceID)
    settle()
    #expect(strip.accessibilityValue() as? String == "Travel")
    #expect(picker.accessibilityValue() as? String == "🌴")
    #expect(!picker.isHiddenOrHasHiddenAncestor)
    w.controller.setIcon(nil, forSpace: spaceID)
    settle()
    #expect(picker.isHiddenOrHasHiddenAncestor)
  }

  private func enterExit(_ type: NSEvent.EventType) throws -> NSEvent {
    try #require(
      NSEvent.enterExitEvent(
        with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
        eventNumber: 0, trackingNumber: 0, userData: nil))
  }
}
