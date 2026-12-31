// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

// The footer's plus menu (sidebar spec, "Plus menu" to "Closing the plus
// menu").

private let all = SpacesLogic.plusMenu(showsSpaces: true)
private let incognito = SpacesLogic.plusMenu(showsSpaces: false)

// MARK: The rows, the place and the highlight

@MainActor
struct PlusMenuLogicTests {
  /// "Incognito": New Tab alone.
  @Test func incognitoOffersNewTabAlone() {
    #expect(incognito == [.newTab])
  }

  /// A window from x 100, its sidebar `sidebar` wide, and the plus button
  /// 8 pt in from the sidebar's trailing edge, 9 pt up from the window's
  /// bottom, as the footer places it.
  private func button(sidebar: CGFloat) -> NSRect {
    NSRect(x: 100 + sidebar - 8 - 32, y: 109, width: 32, height: 32)
  }
  private let window = NSRect(x: 100, y: 100, width: 1000, height: 700)

  /// "A wide sidebar": the trailing edges line up, and the tip is 3 pt
  /// before the button's middle, as Arc's; the body is 16 pt above it.
  @Test func aWideSidebarLinesUpTheTrailingEdges() {
    let button = button(sidebar: 300)
    let place = Metrics.PlusMenu.place(button: button, window: window, rowsWidth: 180, bodyHeight: 153)
    #expect(place.frame.width == 210)
    #expect(place.frame.maxX == button.maxX)
    #expect(place.tipX == button.midX - 3)
    #expect(place.frame.minY + Metrics.PlusMenu.arrowHeight == button.maxY + 16)
  }

  /// "The narrowest sidebar": 6 pt inside the window, reaching over the
  /// page, the tip on the button's middle.
  @Test func theNarrowestSidebarStartsInsideTheWindow() {
    let button = button(sidebar: 164)
    let place = Metrics.PlusMenu.place(button: button, window: window, rowsWidth: 180, bodyHeight: 153)
    #expect(place.frame.minX == window.minX + 6)
    #expect(place.frame.width == 210)
    #expect(place.tipX == button.midX)
  }

  /// A regression: a longer language's titles were cut short at 210 pt. The body
  /// is as wide as its rows need, and no wider than the smallest window holds
  /// with 6 pt at each side.
  @Test(arguments: [(330.2, 331), (600, 488)] as [(CGFloat, CGFloat)])
  func longTitlesWidenIt(rows: CGFloat, width: CGFloat) {
    let window = NSRect(x: 100, y: 100, width: 500, height: 300)
    let button = button(sidebar: 240)
    let place = Metrics.PlusMenu.place(button: button, window: window, rowsWidth: rows, bodyHeight: 193)
    #expect(place.frame.width == width && place.frame.minX == window.minX + 6)
    #expect(place.frame.maxX <= window.maxX - 6)
    #expect(place.tipX == button.midX)
  }

  /// Right to left, the same mirrored.
  @Test func rightToLeftIsMirrored() {
    let button = NSRect(x: window.maxX - 164 + 8, y: 109, width: 32, height: 32)
    let place = Metrics.PlusMenu.place(button: button, window: window, rowsWidth: 180, bodyHeight: 153, rightToLeft: true)
    #expect(place.frame.maxX == window.maxX - 6)
    #expect(place.tipX == button.midX)
  }

  /// The heights for four rows in two groups and for one row: Arc's
  /// padding, rows and line between groups.
  @Test(arguments: [(true, 193), (false, 56)] as [(Bool, CGFloat)])
  func theBodysHeight(showsSpaces: Bool, height: CGFloat) {
    #expect(Metrics.PlusMenu.bodyHeight(SpacesLogic.plusMenu(showsSpaces: showsSpaces)) == height)
  }

  /// "Opening": New Tab, the last row; the pointer leaving before it's been
  /// over a row keeps it, as the pointer starts on the button.
  @Test func newTabIsHighlightedUntilThePointerHasBeenOverTheRows() {
    var highlight = PlusMenuHighlight(rowCount: 3)
    #expect(highlight.row == 2)
    highlight.pointer(over: nil)
    #expect(highlight.row == 2)
    highlight.pointer(over: 1)
    #expect(highlight.row == 1)
    highlight.pointer(over: nil)
    #expect(highlight.row == nil)
  }

  /// "Down with no row highlighted" and "Up with no row highlighted": the
  /// first row that can be chosen, and the last.
  @Test(arguments: [(1, 1), (-1, 3)])
  func anArrowWithNoRowHighlighted(delta: Int, row: Int) {
    var highlight = PlusMenuHighlight(rowCount: 5, disabled: [0, 4])
    highlight.pointer(over: 2)
    highlight.pointer(over: nil)
    highlight.move(by: delta)
    #expect(highlight.row == row)
  }

  /// "Down from New Space" (just opened, on New Tab) and "Up past the first
  /// row": going round the ends.
  @Test func upAndDownGoRound() {
    var highlight = PlusMenuHighlight(rowCount: 3)
    highlight.move(by: 1)
    #expect(highlight.row == 0)
    highlight.move(by: -1)
    #expect(highlight.row == 2)
  }

  /// "One row".
  @Test func oneRowStaysPut() {
    var highlight = PlusMenuHighlight(rowCount: 1)
    highlight.move(by: 1)
    #expect(highlight.row == 0)
  }

  /// A row that can't be chosen is passed over, by the pointer and the keys.
  @Test func disabledRowsArePassedOver() {
    var highlight = PlusMenuHighlight(rowCount: 4, disabled: [2])
    #expect(highlight.row == 3)
    highlight.move(by: -1)
    #expect(highlight.row == 1)
    highlight.move(by: 1)
    #expect(highlight.row == 3)
    highlight.pointer(over: 2)
    #expect(highlight.row == 3)
    // The highlighted row turns off.
    highlight.disabled = [2, 3]
    #expect(highlight.row == 0)
  }

  /// "Opening the plus menu": what the release does.
  @Test(arguments: [
    (true, false, 1.0, PlusMenuRelease.choose),
    (false, true, 0.1, .keepOpen),
    (false, true, 1.0, .close),
    (false, false, 0.1, .close),
  ])
  func theRelease(overRow: Bool, onButton: Bool, after: Double, release: PlusMenuRelease) {
    #expect(PlusMenuRelease.of(overRow: overRow, onButton: onButton, after: after) == release)
  }
}

// MARK: The content

@MainActor
@Suite(.serialized, .readsTheLayoutLogAfterEachTest)
struct PlusMenuViewTests {
  private static var windows: [NSWindow] = []

  /// The content, in a window at the panel's size for `items`.
  private func view(_ items: [SpacesLogic.PlusMenuItem] = all) -> PlusMenuView {
    let view = PlusMenuView(items: items)
    let size = Metrics.PlusMenu.contentSize(items)
    let window = NSWindow(
      contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    Self.windows.append(window)
    view.layoutSubtreeIfNeeded()
    return view
  }

  private func middle(of row: Int, in view: PlusMenuView) -> NSPoint {
    let frame = view.rows[row].convert(view.rows[row].bounds, to: view)
    return NSPoint(x: frame.midX, y: frame.midY)
  }

  @Test func itLaysOutSoundly() {
    for items in [all, incognito] {
      expectSoundLayout(of: PlusMenuView(items: items), sizes: [Metrics.PlusMenu.contentSize(items)])
    }
  }

  /// The width the rows ask for shows the longest title whole, and its row the
  /// room round it: 50 pt before it, and after it 8 pt, the shortcut and 20 pt.
  @Test func theRowsAskForTheirTitlesWidth() throws {
    let view = view()
    #expect(view.rowsWidth < 210)
    let row = view.rows[2], label = row.titleLabel
    label.stringValue = String(repeating: "Lange Beschriftung ", count: 2)
    let shortcut = try #require(row.shortcutLabel).intrinsicContentSize.width
    let needed = 50 + label.intrinsicContentSize.width + 8 + shortcut + 20
    #expect(nearly(view.rowsWidth, needed, in: view), "\(view.rowsWidth), not \(needed)")
  }

  /// VoiceOver reads a menu of items, and the runtime suite finds the
  /// rows by these identifiers.
  @Test func theRowsRolesAndIdentifiers() {
    let view = view()
    #expect(view.accessibilityRole() == .menu)
    #expect(view.accessibilityIdentifier() == "clair.plusMenu")
    #expect(view.rows.map { $0.accessibilityRole() } == [.menuItem, .menuItem, .menuItem, .menuItem])
    #expect(
      view.rows.map { $0.accessibilityIdentifier() } == [
        "clair.plusMenu.newSpace", "clair.plusMenu.newFolder", "clair.plusMenu.newSplit", "clair.plusMenu.newTab",
      ])
    #expect(view.rows.map { $0.accessibilityLabel() } == ["New Space", "New Folder", "New Split", "New Tab"])
    #expect(view.rows[3].isAccessibilitySelected())
    #expect((view.accessibilityChildren() as? [NSView])?.count == 4)
  }

  /// The rows' places, as Arc's, inside the shadow's room: below 8 pt of
  /// padding, the line's 17 pt between the groups; and New Tab's highlight
  /// behind it as it opens, which once read the rows' frames before the
  /// column had placed them.
  @Test func theRowsAndTheHighlightSitAsArcs() {
    let view = view()
    let margin = Metrics.PlusMenu.shadowMargin
    let frames = view.rows.map { $0.convert($0.bounds, to: view).offsetBy(dx: -margin, dy: -margin) }
    #expect(frames.map(\.minY) == [8, 48, 105, 145])
    #expect(frames.allSatisfy { $0.minX == 0 && $0.height == 40 && $0.width == 210 })
    #expect(view.surface.highlightRect == NSRect(x: margin + 8, y: margin + 145, width: 194, height: 40))
  }

  /// "The pointer" and "The pointer leaves".
  @Test func thePointerMovesTheHighlight() {
    let view = view()
    view.pointerMoved(to: middle(of: 1, in: view))
    #expect(view.highlight.row == 1)
    view.pointerMoved(to: nil)
    #expect(view.highlight.row == nil)
  }

  /// A click on a row chooses it.
  @Test func aClickChooses() throws {
    let view = view()
    var chosen: [SpacesLogic.PlusMenuItem] = []
    view.onChoose = { chosen.append($0) }
    let window = try #require(view.window)
    let point = view.convert(middle(of: 0, in: view), to: nil)
    for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
      let event = try #require(
        NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
          context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
      type == .leftMouseDown ? view.mouseDown(with: event) : view.mouseUp(with: event)
    }
    #expect(chosen == [.newSpace])
  }

  /// New Split with no tab to split (split-view spec, "The tab a new-tab split
  /// splits").
  @Test func aDisabledRowChoosesNothing() {
    let view = PlusMenuView(items: all, disabled: { [.newSplit] })
    var chosen: [SpacesLogic.PlusMenuItem] = []
    view.onChoose = { chosen.append($0) }
    view.choose(2)
    view.choose(3)
    #expect(chosen == [.newTab])
    #expect(view.rows.map { $0.isAccessibilityEnabled() } == [true, true, false, true])
  }

  /// "Return", "Down from New Space", "Return with no row highlighted",
  /// "Down with no row highlighted" and Esc, as key events: the keys once reached no
  /// command, swallowed with the beep of the keys that do nothing.
  @Test func theKeys() throws {
    let view = view()
    var chosen: [SpacesLogic.PlusMenuItem] = []
    var escaped = 0
    view.onChoose = { chosen.append($0) }
    view.onEscape = { escaped += 1 }
    let window = try #require(view.window)
    func press(_ characters: String, _ keyCode: UInt16) throws {
      view.keyDown(
        with: try #require(
          NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
            context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false,
            keyCode: keyCode)))
    }
    let down = String(UnicodeScalar(NSDownArrowFunctionKey)!)
    try press(down, 125)
    #expect(view.highlight.row == 0)
    try press(down, 125)
    try press("\r", 36)
    #expect(chosen == [.newFolder])
    try press("x", 7)
    view.pointerMoved(to: middle(of: 0, in: view))
    view.pointerMoved(to: nil)
    try press("\r", 36)
    #expect(chosen == [.newFolder])
    #expect(view.highlight.row == nil)
    try press(down, 125)
    #expect(view.highlight.row == 0)
    try press("\u{1b}", 53)
    #expect(escaped == 1)
  }
}

// MARK: Showing and closing

/// What the rows asked the window to do, and whether the popover was still
/// open as they did.
@MainActor
final class RecordingPlusMenuActions: PlusMenuActions {
  var calls: [String] = []
  var isOpen: () -> Bool = { false }

  func beginNewSpace() { calls.append("newSpace\(isOpen() ? " open" : "")") }
  func newFolder() { calls.append("newFolder\(isOpen() ? " open" : "")") }
  func addSplitView() { calls.append("addSplitView\(isOpen() ? " open" : "")") }
  func newTab() { calls.append("newTab\(isOpen() ? " open" : "")") }
}

@MainActor
@Suite(.serialized)
struct PlusMenuPresenterTests {
  let w = PinWindow()
  let actions = RecordingPlusMenuActions()
  let presenter: PlusMenuPresenter
  let button = NSView(frame: NSRect(x: 188, y: 9, width: 32, height: 32))

  init() throws {
    presenter = PlusMenuPresenter(model: w.model, actions: actions)
    presenter.reducesMotion = { true }
    let presenter = presenter
    actions.isOpen = { presenter.isOpen || presenter.panel != nil }
    let window = w.controller.browserWindow
    window.setFrame(NSRect(x: 0, y: 0, width: 1000, height: 700), display: false)
    try #require(window.contentView).addSubview(button)
    window.showOffScreen()
    window.takeKeyboard()
  }

  private func finish() {
    presenter.close()
    w.controller.browserWindow.orderOut(nil)
  }

  @Test func whileItShowsTheWindowCountsItAsAPopoverAndKey() throws {
    defer { finish() }
    presenter.press(.began, on: button)
    let panel = try #require(presenter.panel)
    #expect(w.model.isPlusMenuOpen && w.model.isSidebarPopoverOpen)
    #expect(panel.parent === w.controller.browserWindow)
    #expect(panel.appearance == w.controller.browserWindow.effectiveAppearance)
    // "Reduce Motion": no fade.
    #expect(panel.alphaValue == 1)
    #expect(presenter.view?.layer?.animation(forKey: "grow") == nil)
    #expect(SystemInput.current.hasKeyboard(panel))
    #expect(w.controller.browserWindow.isKeyForHover)
    presenter.close()
    #expect(!w.model.isPlusMenuOpen && !w.model.isSidebarPopoverOpen)
    #expect(panel.parent == nil && !panel.isVisible)
  }

  /// A choice closes the popover before its action runs, so what it opens
  /// takes the keyboard from the browser window.
  @Test func aChoiceClosesBeforeItsActionRuns() throws {
    defer { finish() }
    presenter.press(.began, on: button)
    let view = try #require(presenter.view)
    view.insertNewline(nil)
    #expect(actions.calls == ["newTab"])
    #expect(!w.model.isPlusMenuOpen)
    // "New Split" (split-view spec, "Splitting with a new tab").
    presenter.press(.began, on: button)
    presenter.choose(.newSplit)
    #expect(actions.calls == ["newTab", "addSplitView"])
  }

  /// "A click on a tab" and "A click on the button": a press elsewhere in
  /// the window only closes it, and one in the popover goes on.
  @Test func aPressOutsideOnlyClosesIt() throws {
    defer { finish() }
    presenter.press(.began, on: button)
    let panel = try #require(presenter.panel)
    func press(in window: NSWindow) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: .leftMouseDown, location: NSPoint(x: 10, y: 10), modifierFlags: [], timestamp: 0,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    #expect(!presenter.swallowsPress(try press(in: panel)))
    #expect(presenter.isOpen)
    #expect(presenter.swallowsPress(try press(in: w.controller.browserWindow)))
    #expect(!presenter.isOpen)
    // The button's own press while it's open opens nothing.
    presenter.press(.began, on: button)
    presenter.close()
    presenter.press(.ended(.zero, after: 1, onButton: false), on: button)
    #expect(actions.calls.isEmpty)
  }

  /// "Press, move and release", "Held and released on the button" and
  /// "Released away from the rows".
  @Test func theReleaseChoosesOrCloses() throws {
    defer { finish() }
    presenter.press(.began, on: button)
    let panel = try #require(presenter.panel)
    let view = try #require(presenter.view)
    let row = view.rows[1]
    let point = panel.convertPoint(toScreen: row.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), to: nil))
    presenter.press(.moved(point), on: button)
    #expect(view.highlight.row == 1)
    presenter.press(.ended(point, after: 1, onButton: false), on: button)
    #expect(actions.calls == ["newFolder"])
    for onButton in [true, false] {
      presenter.press(.began, on: button)
      presenter.press(.ended(.zero, after: 1, onButton: onButton), on: button)
      #expect(!presenter.isOpen)
    }
    // "A quick click".
    presenter.press(.began, on: button)
    presenter.press(.ended(.zero, after: 0.1, onButton: true), on: button)
    #expect(presenter.isOpen)
    #expect(actions.calls == ["newFolder"])
  }

  /// "Another press in the popover": it chooses the row under its release,
  /// whichever it began on, and none beside the rows.
  @Test func aPressInThePopoverChoosesTheRowUnderItsRelease() throws {
    defer { finish() }
    presenter.press(.began, on: button)
    let panel = try #require(presenter.panel)
    let view = try #require(presenter.view)
    func event(_ type: NSEvent.EventType, at point: NSPoint) throws -> NSEvent {
      try #require(
        NSEvent.mouseEvent(
          with: type, location: view.convert(point, to: nil), modifierFlags: [], timestamp: 0,
          windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1))
    }
    func middle(_ row: Int) -> NSPoint {
      let row = view.rows[row]
      return view.convert(NSPoint(x: row.bounds.midX, y: row.bounds.midY), from: row)
    }
    // A release alone, as of the press that opened it elsewhere.
    view.mouseUp(with: try event(.leftMouseUp, at: middle(1)))
    view.mouseDown(with: try event(.leftMouseDown, at: middle(0)))
    view.mouseUp(with: try event(.leftMouseUp, at: NSPoint(x: 1, y: 1)))
    #expect(presenter.isOpen && actions.calls.isEmpty)
    view.mouseDown(with: try event(.leftMouseDown, at: middle(0)))
    view.mouseDragged(with: try event(.leftMouseDragged, at: middle(1)))
    view.mouseUp(with: try event(.leftMouseUp, at: middle(1)))
    #expect(actions.calls == ["newFolder"])
  }

  /// ⌘T, which the main menu takes while the popover has the keyboard,
  /// opens the command bar, and the popover goes.
  @Test func theCommandBarClosesIt() throws {
    defer { finish() }
    presenter.press(.began, on: button)
    w.controller.newTab()
    let deadline = Date.now + 2
    while presenter.isOpen, Date.now < deadline { RunLoop.main.run(until: .now + 0.01) }
    #expect(!presenter.isOpen)
  }

  /// A regression: New Split was off or on as the popover opened, whatever tab
  /// the window showed next. The row follows the model in the panel's layout,
  /// with nothing telling it, and a highlight on it moves on as it turns off.
  @Test func newSplitFollowsWhetherTheWindowShowsATab() throws {
    defer { finish() }
    w.browser.addTab(title: "Docs", url: "https://docs.example/")
    presenter.press(.began, on: button)
    let view = try #require(presenter.view)
    let row = view.rows[2]
    func settle(until enabled: Bool) {
      let deadline = Date.now + 2
      while row.isAccessibilityEnabled() != enabled, Date.now < deadline {
        RunLoop.main.run(until: .now + 0.01)
        presenter.panel?.layoutIfNeeded()
      }
    }
    view.moveHighlight(by: -1)
    #expect(view.highlight.row == 2 && row.isAccessibilityEnabled())

    // Without the command bar, which would close the popover.
    w.browser.showNoTab(commandBar: false)
    settle(until: false)
    #expect(!row.isAccessibilityEnabled())
    #expect(row.titleLabel.textColor == .disabledControlTextColor)
    #expect(row.icon.contentTintColor == .disabledControlTextColor)
    #expect(view.highlight.row == 3)
    #expect(!row.isAccessibilitySelected() && view.rows[3].isAccessibilitySelected())
    view.moveHighlight(by: -1)
    #expect(view.highlight.row == 1)
    view.choose(2)
    #expect(presenter.isOpen && actions.calls.isEmpty)

    w.browser.addTab(title: "News", url: "https://news.example/")
    settle(until: true)
    #expect(row.isAccessibilityEnabled())
    #expect(row.titleLabel.textColor == PlusMenuFill.title)
    #expect(row.icon.contentTintColor == PlusMenuFill.title)
    #expect(presenter.isOpen && view.highlight.row == 1)
    view.moveHighlight(by: 1)
    view.insertNewline(nil)
    #expect(actions.calls == ["addSplitView"])
  }

  /// A popover fading out chooses nothing: a row's press as it goes, from
  /// the panel the presenter has let go, makes nothing.
  @Test func aPopoverOnItsWayOutChoosesNothing() throws {
    defer { finish() }
    presenter.reducesMotion = { false }
    presenter.press(.began, on: button)
    let view = try #require(presenter.view)
    presenter.close()
    view.choose(1)
    view.insertNewline(nil)
    #expect(actions.calls.isEmpty)
  }

  /// Esc while the press that opened it is held closes it, choosing nothing.
  @Test func escWhileThePressIsHeldCloses() throws {
    defer { finish() }
    presenter.press(.began, on: button)
    presenter.press(.cancelled, on: button)
    #expect(!presenter.isOpen)
    #expect(actions.calls.isEmpty)
  }
}
