// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Testing

@testable import ClairUI

/// The tab list's rows on constraints: each kind of row sound at the
/// sidebar's limits, its title cut short before its icon and buttons, and a
/// reused cell keeping nothing of the row it showed before.
@MainActor
@Suite(.readsTheLayoutLogAfterEachTest)
struct TabListRowLayoutTests {
  /// The sidebar's narrowest and widest, the list's width.
  static let widths: [CGFloat] = [164, 500]

  private func sizes(height: CGFloat = Metrics.Row.pitch) -> [NSSize] {
    Self.widths.map { NSSize(width: $0, height: height) }
  }

  private static let long = String(repeating: "A long page title ", count: 6)

  /// A row with all it can show: the speaker, the Peek's badge and the
  /// close button, and a title longer than the row; and the recording dot
  /// with `indicators` that record.
  private func fullTabCell(indicators: TabIndicators = [], isAudible: Bool = true) -> TabCell {
    let cell = TabCell(frame: .zero)
    cell.show(
      .tab(
        TabCell.Content(
          tab: FakeTab(id: 1, title: Self.long, isAudible: isAudible, indicators: indicators, peekID: 2),
          isActive: true,
          peek: FakeTab(id: 2, title: "Story", peekParentID: 1))), id: "tab", indent: 0)
    cell.setButtonHidden(false)
    return cell
  }

  /// Where `view` is in the cell's box; a label's text's place for a label.
  private func frame(of view: NSView, in cell: TabListCell) -> NSRect {
    guard let superview = view.superview else { return .zero }
    return superview.convert(view.alignmentRect(forFrame: view.frame), to: cell.box)
  }

  private func view(_ identifier: String, in view: NSView) -> NSView? {
    for subview in view.subviews where !subview.isHidden {
      if subview.accessibilityIdentifier() == identifier { return subview }
      if let found = self.view(identifier, in: subview) { return found }
    }
    return nil
  }

  @Test func aTabsRowIsSound() {
    expectSoundLayout(of: fullTabCell(), sizes: sizes())
    let renaming = TabCell(frame: .zero)
    renaming.show(
      .tab(
        TabCell.Content(
          tab: FakeTab(id: 1, title: Self.long), isActive: false, canPin: true,
          rename: RowRename(row: .tab(1)))), id: "tab", indent: 0)
    expectSoundLayout(of: renaming, sizes: sizes())
  }

  /// A Today split that isn't selected, hovered: its row's × narrows the
  /// trailing chip.
  @Test func aSplitsRowIsSound() {
    let cell = SplitCell(frame: .zero)
    cell.show(
      .split(
        SplitCell.Content(
          pages: [Self.long, "B"].map { SplitChipPage(title: $0, icon: nil, tab: nil, pin: nil) }, isActive: false, button: .closeSplit, onActivate: {}, onButton: {}, menuItems: { [] })), id: "split",
      indent: 0)
    cell.showHover(true)
    expectSoundLayout(of: cell, sizes: sizes())
    cell.setSplitPreview(SplitChipPage(title: "A", icon: nil, tab: nil, pin: nil), side: .trailing)
    expectSoundLayout(of: cell, sizes: sizes())
  }

  /// Each kind of pinned row, seven folders deep.
  @Test func theDeepestRowsAreSound() {
    let deepest = 7 * Metrics.Folder.indent
    let song = FakeTab(id: 1, title: Self.long, isAudible: true, indicators: .microphone, peekID: 2)
    for (navigated, peek) in [(false, nil), (true, nil), (false, FakeTab(id: 2, title: "Story", peekParentID: 1))] {
      for hidden in [true, false] {
        let cell = PinCell(frame: .zero)
        cell.show(
          .pin(
            PinCell.Content(
              pin: FakePin(
                id: "song", url: "https://song.example/", title: Self.long, tab: song, isAtPinnedURL: !navigated),
              tab: song, peek: peek, isActive: true)), id: "pin", indent: deepest)
        cell.setButtonHidden(hidden)
        expectSoundLayout(of: cell, sizes: sizes())
      }
    }
    let folder = FolderCell(frame: .zero)
    folder.show(
      .folder(FolderCell.Content(folder: FakeFolder(id: "docs", name: Self.long))), id: "folder", indent: deepest)
    for hidden in [true, false] {
      folder.setButtonHidden(hidden)
      expectSoundLayout(of: folder, sizes: sizes())
    }
    let split = SplitCell(frame: .zero)
    split.show(
      .split(
        SplitCell.Content(
          pages: [Self.long, "B"].map { SplitChipPage(title: $0, icon: nil, tab: nil, pin: nil) }, isActive: false, button: .removePin, onActivate: {}, onButton: {}, menuItems: { [] })), id: "split",
      indent: deepest)
    expectSoundLayout(of: split, sizes: sizes())
    split.showHover(true)
    expectSoundLayout(of: split, sizes: sizes())
  }

  /// A regression: seven folders deep, the row's button pulls the icon back
  /// to make its room. Back to Pinned URL hides the button, and the icon,
  /// let go, took the button from under the pointer, which showed the row's
  /// button again, and so on while the pointer rested there. The icon keeps
  /// its place while the button is hidden for that.
  @Test func theIconStaysWhileBackToPinnedURLHidesTheButton() throws {
    let call = FakeTab(id: 1, title: Self.long, indicators: .camera)
    let cell = PinCell(frame: .zero)
    cell.show(
      .pin(
        PinCell.Content(
          pin: FakePin(id: "call", url: "https://call.example/", title: "Call", tab: call, isAtPinnedURL: false),
          tab: call, peek: nil, isActive: true)), id: "pin", indent: 7 * Metrics.Folder.indent)
    // In a container with a frame of its own, as the table's row: a window
    // would grow to fit the row instead.
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 164, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let container = NSView(frame: NSRect(x: 0, y: 0, width: 164, height: 41))
    window.contentView = NSView()
    window.contentView?.addSubview(container)
    cell.translatesAutoresizingMaskIntoConstraints = false
    container.addSubview(cell)
    NSLayoutConstraint.activate([
      cell.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      cell.trailingAnchor.constraint(equalTo: container.trailingAnchor),
      cell.topAnchor.constraint(equalTo: container.topAnchor),
      cell.bottomAnchor.constraint(equalTo: container.bottomAnchor),
    ])
    defer { window.contentView = nil }
    func icon() throws -> NSRect {
      cell.layoutSubtreeIfNeeded()
      return frame(of: try #require(view("clair.tabFavicon", in: cell)), in: cell)
    }
    cell.setButtonHidden(true)
    let free = try icon()
    cell.setButtonHidden(false)
    let held = try icon()
    #expect(held.minX < free.minX)
    cell.setButtonHidden(true, keepingIconPlace: true)
    #expect(try icon() == held)
    cell.setButtonHidden(true)
    #expect(try icon() == free)
  }

  /// split-view spec, "Naming a split".
  @Test func aNamedSplitsRowIsSound() {
    let cell = NamedSplitCell(frame: .zero)
    func content(rename: RowRename?) -> TabListContent {
      .namedSplit(
        NamedSplitCell.Content(
          name: Self.long, pageCount: 2, isActive: true, button: .closeSplit, rename: rename,
          renameRow: .split(1), onActivate: {}, onButton: {}, menuItems: { [] }, onRenameEnd: { _, _ in }))
    }
    cell.show(content(rename: nil), id: "split", indent: 0)
    cell.box.onHover?(true)
    expectSoundLayout(of: cell, sizes: sizes())
    cell.show(content(rename: RowRename(row: .split(1))), id: "split", indent: 0)
    expectSoundLayout(of: cell, sizes: sizes())
  }

  @Test func theBoundaryIsSound() {
    let cell = BoundaryCell(frame: .zero)
    cell.show(
      .boundary(BoundaryCell.Content(showsDivider: true, showsClear: true, isHighlighted: false, menuItems: nil)),
      id: "boundary", indent: 0)
    expectSoundLayout(of: cell, sizes: sizes(height: Metrics.Row.pitch + Metrics.Divider.height))
  }

  /// A row that records is sound at the sidebar's limits, with the speaker
  /// and without, and a pinned tab's too.
  @Test func aRecordingRowIsSound() {
    for isAudible in [true, false] {
      expectSoundLayout(of: fullTabCell(indicators: [.camera, .microphone], isAudible: isAudible), sizes: sizes())
    }
    let call = FakeTab(id: 1, title: Self.long, indicators: .microphone)
    let pin = FakePin(id: "call", url: "https://call.example/", title: "Call", tab: call)
    let cell = PinCell(frame: .zero)
    cell.show(.pin(PinCell.Content(pin: pin, tab: call, peek: nil, isActive: false)), id: "pin", indent: 0)
    cell.setButtonHidden(false)
    expectSoundLayout(of: cell, sizes: sizes())
  }

  /// A cell laid out in a window `width` wide.
  private func laidOut(_ cell: TabListCell, width: CGFloat) -> NSWindow {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: width, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    cell.frame = NSRect(x: 0, y: 0, width: width, height: 41)
    window.contentView = cell
    cell.layoutSubtreeIfNeeded()
    return window
  }

  /// The dot shows where the favicon's frame starts without it, centred on
  /// the pill, and the favicon, the speaker and the title are 14 points
  /// further in, as in Arc.
  @Test func theDotMovesTheFaviconAndTitle14PointsIn() throws {
    func frames(recording: Bool) throws -> (dot: NSRect?, favicon: NSRect, speaker: NSRect, title: NSRect) {
      let cell = fullTabCell(indicators: recording ? .camera : [])
      let window = laidOut(cell, width: 300)
      defer { window.contentView = nil }
      return (
        view("clair.recordingDot", in: cell).map { frame(of: $0, in: cell) },
        frame(of: try #require(view("clair.tabFavicon", in: cell)), in: cell),
        frame(of: try #require(view("clair.tabSpeaker", in: cell)), in: cell),
        frame(of: cell.titleLabel, in: cell)
      )
    }
    let plain = try frames(recording: false)
    let recording = try frames(recording: true)
    #expect(plain.dot == nil)
    let dot = try #require(recording.dot)
    #expect(dot.size == NSSize(width: 8, height: 8))
    #expect(dot.minX == plain.favicon.minX && dot.minX == Metrics.Row.horizontalPadding)
    #expect(nearly(dot.midY, Metrics.Row.pillInset + Metrics.Row.pillHeight / 2, in: NSView()))
    #expect(recording.favicon.minX - dot.maxX == 6)
    #expect(recording.favicon.minX - plain.favicon.minX == 14)
    #expect(recording.speaker.minX - plain.speaker.minX == 14)
    #expect(recording.title.minX - plain.title.minX == 14)
    #expect(recording.favicon.midY == plain.favicon.midY)
  }

  /// At the narrowest sidebar a row that records keeps its dot and favicon
  /// whole, and cuts its title short.
  @Test func atTheNarrowestTheDotStaysWhole() throws {
    let cell = fullTabCell(indicators: .microphone)
    let window = laidOut(cell, width: 164)
    defer { window.contentView = nil }
    let dot = frame(of: try #require(view("clair.recordingDot", in: cell)), in: cell)
    let favicon = frame(of: try #require(view("clair.tabFavicon", in: cell)), in: cell)
    let title = frame(of: cell.titleLabel, in: cell)
    #expect(dot.width == 8 && favicon.width == Metrics.Row.iconSize)
    #expect(dot.maxX <= favicon.minX && favicon.maxX <= title.minX)
    #expect(title.width < cell.titleLabel.intrinsicContentSize.width)
  }

  /// The dot comes first in the row for VoiceOver, before the favicon, and
  /// says what it means in its tooltip.
  @Test func theDotIsReadFirstAndExplainsItself() throws {
    let cell = fullTabCell(indicators: .camera)
    let window = laidOut(cell, width: 300)
    defer { window.contentView = nil }
    let children = try #require(cell.box.accessibilityChildren()) as [Any]
    let identifiers = children.compactMap { ($0 as? NSView)?.accessibilityIdentifier() }
    #expect(Array(identifiers.prefix(2)) == ["clair.recordingDot", "clair.tabFavicon"], "\(identifiers)")
    let dot = try #require(cell.recordingDot)
    #expect(dot.tooltip.text == "This tab is using your camera or microphone")
    #expect(dot.accessibilityLabel() == "This tab is using your camera or microphone")
    // A pinned tab's row reads it first too.
    let call = FakeTab(id: 2, title: "Call", indicators: .microphone)
    let pin = PinCell(frame: .zero)
    pin.show(
      .pin(
        PinCell.Content(
          pin: FakePin(id: "call", url: "https://call.example/", title: "Call", tab: call), tab: call, peek: nil,
          isActive: false)), id: "pin", indent: 0)
    let pinWindow = laidOut(pin, width: 300)
    defer { pinWindow.contentView = nil }
    let pinChildren = try #require(pin.box.accessibilityChildren()) as [Any]
    #expect((pinChildren.first as? NSView)?.accessibilityIdentifier() == "clair.recordingDot")
  }

  /// A split's row whose pages record, `recording` saying which.
  private func splitCell(recording: [Bool]) -> SplitCell {
    let cell = SplitCell(frame: .zero)
    let pages = recording.enumerated().map { index, records in
      SplitChipPage(
        title: index == 0 ? Self.long : "B", icon: nil,
        tab: FakeTab(id: index == 0 ? 1 : 2, title: "Page", indicators: records ? .camera : []), pin: nil)
    }
    cell.show(
      .split(
        SplitCell.Content(
          pages: pages, isActive: false, button: .removePin, onActivate: {}, onButton: {},
          onChipClose: { _ in }, menuItems: { [] })), id: "split", indent: 0)
    cell.showHover(true)
    return cell
  }

  nonisolated static let splitRecordings: [[Bool]] = [[true, false], [false, true], [true, true]]

  /// split-view, "Recording dot on a split": the row is sound at the
  /// sidebar's limits with the leading chip's page recording, the trailing
  /// one's, and both.
  @Test(arguments: splitRecordings)
  func aRecordingSplitsRowIsSound(recording: [Bool]) {
    expectSoundLayout(of: splitCell(recording: recording), sizes: sizes())
  }

  /// Each chip shows the dot for its own page, 5 points into the chip, with
  /// its favicon 6 points after the dot; a chip whose page doesn't record
  /// starts its favicon 6 points in, as before.
  @Test(arguments: splitRecordings)
  func aChipShowsTheDotForItsOwnPage(recording: [Bool]) throws {
    let cell = splitCell(recording: recording)
    cell.showHover(false)
    let window = laidOut(cell, width: 300)
    defer { window.contentView = nil }
    for (index, records) in recording.enumerated() {
      let chip = try #require(view("clair.splitChip.\(index)", in: cell) as? SplitChipView)
      let chipFrame = frame(of: chip, in: cell)
      let icon = try #require(chip.subviews.lazy.flatMap(\.subviews).first { $0 is PageIconView })
      let iconFrame = frame(of: icon, in: cell)
      #expect(chip.recordingDot.isHidden == !records, "chip \(index)")
      if records {
        let dot = frame(of: chip.recordingDot, in: cell)
        #expect(dot.minX - chipFrame.minX == 5 && dot.size == NSSize(width: 8, height: 8))
        #expect(nearly(dot.midY, chipFrame.midY, in: cell))
        #expect(iconFrame.minX - dot.maxX == 6)
      } else {
        #expect(iconFrame.minX - chipFrame.minX == SplitChipView.inset)
      }
    }
    // VoiceOver reads a chip's dot before the chip (the ×s show only under
    // the pointer).
    let identifiers = (cell.box.accessibilityChildren() ?? []).compactMap { ($0 as? NSView)?.accessibilityIdentifier() }
    let expected = recording.enumerated().flatMap { index, records in
      (records ? ["clair.recordingDot"] : []) + ["clair.splitChip.\(index)"]
    }
    #expect(identifiers == expected)
  }

  /// A pinned split's row, with its button, and the page that records.
  private func pinnedSplitCell(recording: Int?) -> SplitCell {
    let cell = SplitCell(frame: .zero)
    let pages = (0..<2).map { index in
      SplitChipPage(
        title: Self.long, icon: nil,
        tab: FakeTab(id: TabID(index + 1), title: "Page", indicators: recording == index ? .camera : []), pin: nil)
    }
    cell.show(
      .split(
        SplitCell.Content(
          pages: pages, isActive: true, button: .closeKeepingPins, onActivate: {}, onButton: {},
          menuItems: { [] })), id: "split", indent: 0)
    return cell
  }

  /// split-view, "The pinned split row": under the pointer, the row's
  /// button takes its room from the trailing chip alone, and the
  /// leading chip keeps its half of the row.
  @Test func theRowsButtonNarrowsTheTrailingChipAlone() throws {
    let cell = pinnedSplitCell(recording: nil)
    let window = laidOut(cell, width: 180)
    defer { window.contentView = nil }
    func chips() throws -> [NSRect] {
      cell.layoutSubtreeIfNeeded()
      return try (0..<2).map { frame(of: try #require(view("clair.splitChip.\($0)", in: cell)), in: cell) }
    }
    let rest = try chips()
    #expect(nearly(rest[0].width, rest[1].width, in: cell))
    cell.showHover(true)
    let hovered = try chips()
    #expect(view("clair.pinClose", in: cell) != nil)
    #expect(hovered[0] == rest[0])
    #expect(nearly(hovered[1].minX, rest[1].minX, in: cell))
    #expect(nearly(rest[1].width - hovered[1].width, Metrics.Row.closeSize + Metrics.Split.chipGap, in: cell))
    cell.showHover(false)
    #expect(try chips() == rest)
  }

  /// The − of the open pinned split's row, which keeps the row, kicks it,
  /// unless Reduce Motion is on.
  @Test(arguments: [false, true])
  func theMinusKicksThePinnedSplitsRow(reducesMotion: Bool) throws {
    let cell = pinnedSplitCell(recording: nil)
    let window = laidOut(cell, width: 228)
    defer { window.contentView = nil }
    cell.reducesMotion = { reducesMotion }
    cell.showHover(true)
    (try #require(view("clair.pinClose", in: cell) as? RowButton)).performClick(nil)
    let kick = cell.layer?.animation(forKey: CALayer.scaleKey)
    #expect((kick == nil) == reducesMotion)
    #expect(CATransform3DIsIdentity(try #require(cell.layer).sublayerTransform))
  }

  /// pinned-tabs, "Closing a pinned tab keeps it pinned": the − that keeps
  /// the row kicks it, and the × that takes it away doesn't.
  @Test(arguments: [true, false])
  func theMinusKicksThePinnedTabsRow(isActive: Bool) {
    let cell = PinCell(frame: .zero)
    let pin = FakePin(id: "mail", url: "https://mail.example/", title: "Mail", tab: FakeTab(id: 1))
    cell.show(.pin(PinCell.Content(pin: pin, tab: nil, peek: nil, isActive: isActive)), id: "pin", indent: 0)
    let window = laidOut(cell, width: 228)
    defer {
      window.contentView = nil
      window.close()
    }
    cell.reducesMotion = { false }
    cell.setButtonHidden(false)
    cell.button.performClick(nil)
    #expect((cell.layer?.animation(forKey: CALayer.scaleKey) != nil) == isActive)
  }

  /// split-view, "The split preview while dragging": the slot fades in and the
  /// row's page moves over to make room, they change places with the side, and
  /// all at once under Reduce Motion.
  @Test func theSplitPreviewSlides() throws {
    let cell = fullTabCell()
    let window = laidOut(cell, width: 228)
    defer {
      window.contentView = nil
      window.close()
    }
    let page = SplitChipPage(title: "A", icon: nil, tab: nil, pin: nil)
    func animated() throws -> (slot: String?, chip: String?) {
      let preview = try #require(view("clair.splitPreview", in: cell))
      let chip = try #require(view("clair.splitChip.0", in: preview))
      let slot = try #require(chip.superview?.subviews.first { $0 is PillView })
      let path = { (view: NSView) in
        (view.layer?.animation(forKey: TabListSplitPreview.animationKey) as? CABasicAnimation)?.keyPath
      }
      return (path(slot), path(chip))
    }
    cell.reducesMotion = { false }
    cell.setSplitPreview(page, side: .trailing)
    #expect(try animated() == ("opacity", nil))
    #expect(cell.pill.isHidden)
    cell.setSplitPreview(page, side: .leading)
    #expect(try animated() == ("position.x", "position.x"))
    cell.setSplitPreview(nil, side: .leading)
    #expect(!cell.pill.isHidden)
    cell.setSplitPreview(page, side: .leading)
    #expect(try animated() == ("opacity", "position.x"))
    cell.reducesMotion = { true }
    cell.setSplitPreview(page, side: .trailing)
    #expect(try animated() == (nil, nil))
  }

  /// A press springs the row smaller and back, at once under Reduce Motion,
  /// and a cell given another row drops the spring.
  @Test func aPressSpringsUnlessMotionIsReduced() throws {
    let cell = fullTabCell()
    let window = laidOut(cell, width: 228)
    defer { window.contentView = nil }
    let layer = try #require(cell.layer)
    cell.reducesMotion = { true }
    cell.isPressed = true
    #expect(layer.animation(forKey: CALayer.scaleKey) == nil && !CATransform3DIsIdentity(layer.sublayerTransform))
    cell.reducesMotion = { false }
    cell.isPressed = false
    #expect(layer.animation(forKey: CALayer.scaleKey) is CASpringAnimation)
    #expect(CATransform3DIsIdentity(layer.sublayerTransform))
    cell.show(.tab(TabCell.Content(tab: FakeTab(id: 3, title: "Docs"), isActive: false)), id: "other", indent: 0)
    #expect(layer.animation(forKey: CALayer.scaleKey) == nil)
  }

  /// A chip with less room after its icon than an ellipsis takes shows its
  /// dot and icon without a title, as the trailing chip beside the row's
  /// button in a narrow sidebar, and shows the title again with the room.
  @Test func aChipWithNoRoomShowsNoTitle() throws {
    let cell = pinnedSplitCell(recording: 1)
    let window = laidOut(cell, width: 178)
    defer { window.contentView = nil }
    let leading = try #require(view("clair.splitChip.0", in: cell) as? SplitChipView)
    let trailing = try #require(view("clair.splitChip.1", in: cell) as? SplitChipView)
    #expect(leading.showsTitle && trailing.showsTitle)
    cell.showHover(true)
    cell.layoutSubtreeIfNeeded()
    #expect(leading.showsTitle && !trailing.showsTitle)
    let dot = frame(of: trailing.recordingDot, in: cell), chip = frame(of: trailing, in: cell)
    #expect(!trailing.recordingDot.isHidden && dot.minX - chip.minX == 5 && dot.maxX < chip.maxX)
    cell.showHover(false)
    cell.layoutSubtreeIfNeeded()
    #expect(trailing.showsTitle)
  }

  /// A navigated pinned tab that records: Back to Pinned URL starts where
  /// the dot ends, 6 points before the icon, and is as far past it, so a
  /// press on the dot reaches the row, not the button.
  @Test func aRecordingPinsBackButtonLeavesTheDotUncovered() throws {
    let call = FakeTab(id: 1, title: "Elsewhere", indicators: .camera)
    let pin = FakePin(id: "call", url: "https://call.example/", title: "Call", tab: call, isAtPinnedURL: false)
    let cell = PinCell(frame: .zero)
    cell.show(.pin(PinCell.Content(pin: pin, tab: call, peek: nil, isActive: false)), id: "pin", indent: 0)
    let window = laidOut(cell, width: 300)
    defer { window.contentView = nil }
    let dot = frame(of: try #require(view("clair.recordingDot", in: cell)), in: cell)
    let backView = try #require(view("clair.backToPinnedURL", in: cell))
    let back = frame(of: backView, in: cell)
    let icon = frame(of: try #require(view("clair.tabFavicon", in: cell)), in: cell)
    #expect(back.minX == dot.maxX)
    #expect(icon.minX - back.minX == 6 && back.maxX - icon.maxX == 6)
    #expect(back.width == 30 && back.height == 30)
    let middle = cell.box.convert(NSPoint(x: dot.midX, y: dot.midY), to: cell.box.superview)
    #expect(cell.box.superview?.hitTest(middle) !== backView)
    // Not recording, it's the pill's leading end: as wide as the
    // pill is high, from the pill's edge 9 pt before the icon.
    let away = FakeTab(id: 2, title: "Elsewhere")
    let plain = PinCell(frame: .zero)
    plain.show(
      .pin(
        PinCell.Content(
          pin: FakePin(id: "away", url: "https://away.example/", title: "Away", tab: away, isAtPinnedURL: false),
          tab: away, peek: nil, isActive: false)), id: "pin", indent: 0)
    let plainWindow = laidOut(plain, width: 300)
    defer { plainWindow.contentView = nil }
    let plainBack = frame(of: try #require(view("clair.backToPinnedURL", in: plain)), in: plain)
    let plainIcon = frame(of: try #require(view("clair.tabFavicon", in: plain)), in: plain)
    #expect(plainIcon.minX - plainBack.minX == 9 && plainBack.size == NSSize(width: 36, height: 36))
    #expect(plainBack.minX == 0 && nearly(plainBack.midY, plainIcon.midY, in: plain))
  }

  /// pinned-tabs, "The look of a row away from its pinned URL": what the row shows under the
  /// pointer, selected or not.
  @Test func anAwayPinsRowFillsAfterItsIconUnlessSelected() {
    typealias Look = PinCell.HoverLook
    func look(active: Bool, away: Bool = true, hovered: Bool, back: Bool = false) -> [Bool] {
      let look = Look(isActive: active, isAway: away, isHovered: hovered, isBackHovered: back)
      return [look.fillsPill, look.fillsAfterIcon, look.showsSlash, look.showsButton]
    }
    // Not selected: at rest the "/"; under the pointer the fill after the
    // icon, no "/", and the button; under Back to Pinned URL none of them.
    #expect(look(active: false, hovered: false) == [false, false, true, false])
    #expect(look(active: false, hovered: true) == [false, true, false, true])
    #expect(look(active: false, hovered: true, back: true) == [false, false, false, false])
    // Selected: the pill is the row's, the "/" stays, and Back to Pinned URL
    // takes the button away.
    #expect(look(active: true, hovered: true) == [true, false, true, true])
    #expect(look(active: true, hovered: true, back: true) == [true, false, false, false])
    // At its pinned URL, a row fills whole, as any row.
    #expect(look(active: false, away: false, hovered: true) == [true, false, false, true])
  }

  /// At the narrowest sidebar the title is cut short, and the favicon, the
  /// speaker, the badge and the button keep their sizes, in their order.
  @Test func theTitleGivesWayFirst() throws {
    let cell = fullTabCell()
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 164, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    cell.frame = NSRect(x: 0, y: 0, width: 164, height: 41)
    window.contentView = cell
    cell.layoutSubtreeIfNeeded()
    let favicon = frame(of: try #require(view("clair.tabFavicon", in: cell)), in: cell)
    let speaker = frame(of: try #require(view("clair.tabSpeaker", in: cell)), in: cell)
    let title = try #require(view("clair.tabTitle", in: cell) as? NSTextField)
    let titleFrame = frame(of: title, in: cell)
    let badge = frame(of: try #require(view("clair.peekBadge", in: cell)), in: cell)
    let close = frame(of: try #require(view("clair.tabClose", in: cell)), in: cell)
    #expect(favicon.width == Metrics.Row.iconSize && speaker.width == Metrics.Row.closeSize)
    #expect(badge.width == Metrics.PeekBadge.size && close.width == Metrics.PeekBadge.size)
    #expect(favicon.maxX <= speaker.minX && speaker.maxX <= titleFrame.minX)
    #expect(titleFrame.maxX <= close.minX && close.maxX <= badge.minX && badge.maxX <= cell.box.bounds.width)
    // The badge stays where it is as the button goes.
    cell.setButtonHidden(true)
    cell.layoutSubtreeIfNeeded()
    #expect(frame(of: try #require(view("clair.peekBadge", in: cell)), in: cell) == badge)
    #expect(titleFrame.width < title.intrinsicContentSize.width)
    #expect(title.lineBreakMode == .byTruncatingTail)
  }

  /// A line under the title, as a pinned tab's "Back to Pinned URL", comes
  /// and goes without the two ends of the title's block ever holding at
  /// once.
  @Test func aLineUnderTheTitleComesAndGoesSoundly() async throws {
    let cell = TabCell(frame: NSRect(x: 0, y: 0, width: 228, height: 41))
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = cell
    cell.show(.tab(TabCell.Content(tab: FakeTab(id: 1, title: "Away"), isActive: false)), id: "a", indent: 0)
    cell.showLine("Back to Pinned URL")
    cell.showLine(nil)
    let line = try #require(cell.line)
    cell.layoutSubtreeIfNeeded()
    let start = LayoutLogMark()
    for shows in [true, false, true, false] {
      cell.showLine(shows ? "Back to Pinned URL" : nil)
      cell.layoutSubtreeIfNeeded()
      if shows {
        // Under the title, in the cell's flipped coordinates.
        let lineFrame = cell.convert(line.frame, from: line.superview)
        let titleFrame = cell.convert(cell.titleLabel.frame, from: cell.titleLabel.superview)
        #expect(lineFrame.minY > titleFrame.maxY - 1)
      }
    }
    // Animated, the line is there at once to fade in, and a change without
    // animation ends the fade: the line is gone, whole for its next showing.
    cell.showLine("Back to Pinned URL", animated: true)
    #expect(!line.isHidden)
    cell.showLine(nil)
    #expect(line.isHidden && line.alphaValue == 1)
    cell.layoutSubtreeIfNeeded()
    let errors = try await appKitLayoutErrors(since: start)
    #expect(errors.isEmpty, "\(errors.map { $0.message.prefix(400) })")
  }

  /// "Host and port on a developer mode tab's row" and "Outline of the open
  /// developer mode tab": the row says the page's host and port under the
  /// title, read after it, at the height it had; the outline is the open tab's
  /// alone, and gives way to the shared tab's ring. Both follow the tab and
  /// the setting with nothing telling the row.
  @Test func aDeveloperPagesRow() throws {
    let model = DeveloperModeModel.fake(UserDefaults(suiteName: "TabListRowTests.\(UUID().uuidString)")!)
    let shop = FakeTab(id: 1, title: "Shop", url: "http://localhost:3000/a?b")
    let state = TabRowState(shop)
    let cell = TabCell(frame: .zero)
    func show(isActive: Bool, id: String = "a") {
      cell.show(
        .tab(TabCell.Content(tab: shop, isActive: isActive, state: state, developerMode: model)), id: id, indent: 0)
      cell.layoutSubtreeIfNeeded()
    }
    show(isActive: false)
    let window = laidOut(cell, width: 228)
    defer {
      window.contentView = nil
      window.close()
    }
    let line = try #require(cell.line)
    #expect(!line.isHidden && line.stringValue == "localhost:3000" && cell.developerOutline == nil)
    #expect(frame(of: line, in: cell).minY >= frame(of: cell.titleLabel, in: cell).maxY - 1)
    #expect(frame(of: line, in: cell).maxY <= cell.pill.frame.maxY && cell.pill.frame.height == Metrics.Row.pillHeight)
    // A label's element is its cell.
    let elements = try #require(cell.box.accessibilityChildren()).map { ($0 as? NSCell)?.controlView ?? $0 as? NSView }
    let title = try #require(elements.firstIndex { $0 === cell.titleLabel })
    #expect(elements[title + 1] === line)

    show(isActive: true)
    let outline = try #require(cell.developerOutline)
    #expect(!outline.isHidden && outline.frame == cell.box.convert(cell.pill.bounds, from: cell.pill))
    cell.yieldsToNewTab = true
    #expect(outline.isHidden)
    cell.yieldsToNewTab = false
    state.update(shop.with(indicators: .shared))
    cell.layoutSubtreeIfNeeded()
    #expect(outline.isHidden && cell.sharedRing?.isHidden == false && !line.isHidden)
    state.update(shop)
    cell.layoutSubtreeIfNeeded()
    #expect(!outline.isHidden)
    model.setOn(false, for: shop.url)
    cell.layoutSubtreeIfNeeded()
    #expect(outline.isHidden && line.isHidden)
    model.setOn(true, for: shop.url)
    state.update(shop.with(url: "https://example.com/"))
    cell.layoutSubtreeIfNeeded()
    #expect(outline.isHidden && line.isHidden)
  }

  /// A pinned tab that isn't open goes by its pinned URL, and one away from it
  /// by its page's. "Back to Pinned URL" takes the line's place under the
  /// pointer.
  @Test func aPinnedDeveloperPagesRow() throws {
    let model = DeveloperModeModel.fake(UserDefaults(suiteName: "TabListRowTests.\(UUID().uuidString)")!)
    let cell = PinCell(frame: .zero)
    let window = laidOut(cell, width: 228)
    defer {
      window.contentView = nil
      window.close()
    }
    func show(tab: FakeTab?, isAtPinnedURL: Bool = true) {
      let pin = FakePin(
        id: "admin", url: "http://localhost:4000/", title: "Admin", tab: tab, isAtPinnedURL: isAtPinnedURL)
      cell.show(
        .pin(PinCell.Content(pin: pin, tab: tab, peek: nil, isActive: tab != nil, developerMode: model)), id: "admin",
        indent: 0)
      cell.layoutSubtreeIfNeeded()
    }
    show(tab: nil)
    let line = try #require(cell.line)
    #expect(!line.isHidden && line.stringValue == "localhost:4000" && cell.developerOutline == nil)
    show(tab: FakeTab(id: 1, title: "Users", url: "http://localhost:4001/users"), isAtPinnedURL: false)
    #expect(line.stringValue == "localhost:4001" && cell.developerOutline?.isHidden == false)
    let back = try #require(view("clair.backToPinnedURL", in: cell) as? BackToPinnedURLButton)
    back.takePointer()
    back.hover.update()
    #expect(!line.isHidden && line.stringValue == "Back to Pinned URL")
    back.losePointer()
    back.hover.update()
    #expect(!line.isHidden && line.stringValue == "localhost:4001")
  }

  @Test func aDeveloperPagesRowIsSound() {
    let model = DeveloperModeModel.fake(UserDefaults(suiteName: "TabListRowTests.\(UUID().uuidString)")!)
    let cell = TabCell(frame: .zero)
    cell.show(
      .tab(
        TabCell.Content(
          tab: FakeTab(id: 1, title: Self.long, url: "http://a-long-name-for-one.localhost:3000/", isAudible: true),
          isActive: true, developerMode: model)), id: "tab", indent: 0)
    cell.setButtonHidden(false)
    expectSoundLayout(of: cell, sizes: sizes())
  }

  /// A reused cell shows its new row at once, and keeps nothing of the one
  /// before: its speaker, its rename field, its press, its preview, and the
  /// tab it read.
  @Test func aReusedCellKeepsNothingOfTheRowBefore() throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let cell = TabCell(frame: NSRect(x: 0, y: 0, width: 228, height: 41))
    window.contentView = cell
    let song = FakeTab(id: 1, title: "Song", isAudible: true)
    let songState = TabRowState(song)
    cell.reducesMotion = { false }
    cell.show(
      .tab(
        TabCell.Content(
          tab: song, isActive: true, canPin: true,
          rename: RowRename(row: .tab(1)), state: songState)), id: "a", indent: 0)
    cell.isPressed = true
    cell.setSplitPreview(SplitChipPage(title: "Song", icon: nil, tab: nil, pin: nil), side: .leading)
    cell.layoutSubtreeIfNeeded()
    // The field takes the speaker's room.
    #expect(!cell.showsSpeaker && cell.field != nil)

    let quiet = FakeTab(id: 2, title: "Quiet")
    let quietState = TabRowState(quiet)
    cell.show(
      .tab(TabCell.Content(tab: quiet, isActive: false, state: quietState)), id: "b", indent: 0)
    cell.layoutSubtreeIfNeeded()
    #expect(!cell.showsSpeaker && cell.speakerRoom == TabCell.roomWithoutSpeaker)
    #expect(view("clair.tabSpeaker", in: cell) == nil)
    #expect(cell.field == nil && view("clair.renameField", in: cell) == nil)
    #expect(!cell.isPressed && !cell.showsSplitPreview && !cell.box.isHidden)
    #expect(cell.titleLabel.stringValue == "Quiet")
    #expect(!cell.box.isAccessibilitySelected())

    // The tab it showed before changes: the cell doesn't follow it.
    songState.update(song.with(title: "Song 2"))
    #expect(!isMarked(cell))
    // Its own tab does.
    quietState.update(quiet.with(title: "Quiet 2"))
    #expect(isMarked(cell))
    cell.layoutSubtreeIfNeeded()
    #expect(cell.titleLabel.stringValue == "Quiet 2")
  }

  /// The speaker's coming and going, while it's under way, ends where the
  /// last change says, and a cell reused meanwhile shows its row at once.
  @Test func theSpeakerEndsWhereTheLastChangeSays() throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let cell = TabCell(frame: NSRect(x: 0, y: 0, width: 228, height: 41))
    window.contentView = cell
    window.showOffScreen()
    defer { window.orderOut(nil) }
    cell.reducesMotion = { false }
    func show(_ tab: FakeTab, id: String = "a") {
      cell.show(.tab(TabCell.Content(tab: tab, isActive: false)), id: id, indent: 0)
    }
    let quiet = FakeTab(id: 1, title: "Song")
    show(quiet)
    show(quiet.with(isAudible: true))
    let speaker = try #require(view("clair.tabSpeaker", in: cell) as? SpeakerButtonView)
    #expect(cell.showsSpeaker && speaker.isAccessibilityElement())
    show(quiet)
    // Going, it acts no more at once: clicks pass through it, VoiceOver
    // doesn't list it or press it.
    #expect(!speaker.isHidden, "The speaker is gone before it fades")
    let middle = speaker.convert(NSPoint(x: speaker.bounds.midX, y: speaker.bounds.midY), to: speaker.superview)
    #expect(speaker.hitTest(middle) == nil)
    #expect(!speaker.isAccessibilityElement() && !speaker.accessibilityPerformPress())
    #expect(run(within: 2) { view("clair.tabSpeaker", in: cell) == nil })
    #expect(cell.speakerRoom == TabCell.roomWithoutSpeaker)
    // Shown again before it's gone: it stays.
    show(quiet.with(isAudible: true))
    show(quiet)
    show(quiet.with(isAudible: true))
    RunLoop.main.run(until: .now + WindowMotion.deadline + 0.1)
    #expect(view("clair.tabSpeaker", in: cell)?.alphaValue == 1)
    #expect(cell.speakerRoom == TabCell.roomWithSpeaker)
    // Reused mid-way for a quiet tab: at once.
    show(quiet)
    show(FakeTab(id: 2, title: "Quiet"), id: "b")
    #expect(!cell.showsSpeaker && view("clair.tabSpeaker", in: cell) == nil)
    #expect(cell.speakerRoom == TabCell.roomWithoutSpeaker)
  }

  /// Coming with the sound, the dot takes its place at once, the favicon
  /// with it, while the speaker fades in and the title slides.
  @Test func theDotDoesntSlideWithTheSpeaker() throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let cell = TabCell(frame: NSRect(x: 0, y: 0, width: 228, height: 41))
    window.contentView = cell
    window.showOffScreen()
    defer { window.orderOut(nil) }
    cell.reducesMotion = { false }
    let quiet = FakeTab(id: 1, title: "Call")
    cell.show(.tab(TabCell.Content(tab: quiet, isActive: false)), id: "a", indent: 0)
    cell.layoutSubtreeIfNeeded()
    let icon = try #require(view("clair.tabFavicon", in: cell))
    let start = icon.frame.minX
    cell.show(
      .tab(
        TabCell.Content(
          tab: quiet.with(isAudible: true, indicators: .microphone), isActive: false)), id: "a",
      indent: 0)
    // The speaker is under way, and the favicon is already in its place.
    #expect(cell.showsSpeaker && cell.recordingDot?.isHidden == false)
    #expect(cell.speakerRoom < TabCell.roomWithSpeaker, "The title didn't slide")
    #expect(icon.frame.minX == start + 14)
    #expect(icon.layer?.animationKeys()?.isEmpty ?? true)
  }

  /// Clear stops acting as it starts to fade out, at its full opacity: not
  /// disabled, which would halve it first.
  @Test func clearFadesOutWhole() throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 17), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let divider = TodayDividerView()
    divider.frame = NSRect(x: 0, y: 0, width: 228, height: 17)
    window.contentView = divider
    window.showOffScreen()
    defer { window.orderOut(nil) }
    divider.setShowsClear(true, animated: false)
    divider.layoutSubtreeIfNeeded()
    let clear = try #require(view("clair.clearToday", in: divider) as? ClearButtonView)
    #expect(clear.isAccessibilityElement() && clear.alphaValue == 1)
    divider.setShowsClear(false, animated: true)
    // Still enabled, so `IconButton` doesn't dim it to half while it fades
    // from whole to nothing.
    #expect(clear.isEnabled, "Clear dims before it fades")
    #expect(!clear.isAccessibilityElement() && !clear.accessibilityPerformPress())
    #expect(run(within: 2) { clear.isHidden })
    // Back at once: it acts and shows whole.
    divider.setShowsClear(true, animated: false)
    #expect(!clear.isHidden && clear.alphaValue == 1 && clear.isAccessibilityElement())
    // Shown with its fade, it starts from nothing: faded by its animator in
    // the turn it was shown in, it appeared at once.
    divider.setShowsClear(false, animated: false)
    divider.setShowsClear(true, animated: true)
    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      let fade = try #require(clear.layer?.animation(forKey: "opacity") as? CABasicAnimation)
      #expect(fade.fromValue as? Float == 0 && fade.toValue as? Float == 1)
    }
  }

  /// A closed pinned split's chips have no tab to read: a renamed page's new
  /// title reaches the row's VoiceOver label.
  @Test func aClosedSplitsLabelFollowsItsTitles() {
    let cell = SplitCell(frame: NSRect(x: 0, y: 0, width: 228, height: 41))
    func show(_ titles: [String]) {
      cell.show(
        .split(
          SplitCell.Content(
            pages: titles.map { SplitChipPage(title: $0, icon: nil, tab: nil, pin: nil) }, isActive: false, button: .removePin, onActivate: {}, onButton: {}, menuItems: { [] })),
        id: "split", indent: 0)
      cell.layoutSubtreeIfNeeded()
    }
    show(["Mail", "Docs"])
    #expect(cell.box.accessibilityLabel() == "Mail, Docs")
    show(["Inbox", "Docs"])
    #expect(cell.box.accessibilityLabel() == "Inbox, Docs")
  }

  /// The speaker's glyphs change places moving, or at once under Reduce
  /// Motion, and one turned back on the way ends as it was.
  @Test(arguments: [false, true])
  func theSpeakersGlyphsSwap(reducesMotion: Bool) throws {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 26, height: 26), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let speaker = SpeakerButtonView()
    speaker.pressReducesMotion = { reducesMotion }
    window.contentView = speaker
    defer { window.close() }
    let glyphs = speaker.subviewsOfType(NSImageView.self)
    try #require(glyphs.count == 2)
    func shown() -> [CGFloat] { glyphs.map(\.alphaValue) }
    func moves() -> [Bool] { glyphs.map { $0.layer?.animationKeys()?.isEmpty == false } }
    speaker.setMuted(false, animated: true)
    #expect(shown() == [1, 0] && moves() == [false, false])
    speaker.setMuted(true, animated: true)
    #expect(shown() == [0, 1] && moves() == [!reducesMotion, !reducesMotion])
    speaker.setMuted(false, animated: true)
    #expect(shown() == [1, 0])
    // A cell given another row's content shows it at once.
    speaker.setMuted(true, animated: false)
    #expect(shown() == [0, 1] && moves() == [false, false])
  }

  /// Under Reduce Motion, the speaker comes at once.
  @Test func underReduceMotionTheSpeakerComesAtOnce() {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 228, height: 41), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let cell = TabCell(frame: NSRect(x: 0, y: 0, width: 228, height: 41))
    window.contentView = cell
    window.showOffScreen()
    defer { window.orderOut(nil) }
    cell.reducesMotion = { true }
    let quiet = FakeTab(id: 1, title: "Song")
    cell.show(.tab(TabCell.Content(tab: quiet, isActive: false)), id: "a", indent: 0)
    cell.show(.tab(TabCell.Content(tab: quiet.with(isAudible: true), isActive: false)), id: "a", indent: 0)
    #expect(cell.speakerRoom == TabCell.roomWithSpeaker)
    #expect(view("clair.tabSpeaker", in: cell)?.alphaValue == 1)
  }

  private func run(within timeout: TimeInterval, until condition: () -> Bool) -> Bool {
    let end = Date.now + timeout
    while !condition() {
      guard Date.now < end else { return false }
      RunLoop.main.run(until: .now + 0.01)
    }
    return true
  }
}

/// Whether anything in `view` waits for a layout or a constraints pass.
@MainActor
func isMarked(_ view: NSView) -> Bool {
  view.needsLayout || view.needsUpdateConstraints || view.subviews.contains(where: isMarked)
}

/// The rows follow their own tabs, read where AppKit tracks it: what a row
/// shows changes with its tab, laid out again with nothing telling it, and a
/// change of one tab lays out its row and no other.
@MainActor
@Suite(.serialized)
struct TabListObservationTests {
  let w = PinWindow(suite: "TabListObservationTests")
  let docs: FakeTab
  let mail: FakeTab
  let news: FakeTab

  init() {
    news = w.browser.addTab(title: "News", url: "https://news.example/")
    mail = w.browser.addTab(title: "Mail", url: "https://mail.example/")
    docs = w.browser.addTab(title: "Docs", url: "https://docs.example/")
    w.controller.resize(to: NSSize(width: 1200, height: 800))
    settle()
  }

  var root: NSView { w.controller.rootViewController.view }

  func settle() {
    for _ in 0..<3 {
      runLoopTurn()
      root.layoutSubtreeIfNeeded()
    }
  }

  func table() throws -> TabListTableView {
    func find(_ view: NSView) -> TabListTableView? {
      if let table = view as? TabListTableView { return table }
      return view.subviews.lazy.compactMap(find).first
    }
    return try #require(find(root))
  }

  /// The tab rows' cells, by their tab's ID.
  func cells() throws -> [TabID: TabCell] {
    let table = try table()
    var cells: [TabID: TabCell] = [:]
    for row in 0..<table.numberOfRows {
      guard let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? TabCell,
        let id = cell.rowID, id.hasPrefix("tab-"), let tabID = TabID(id.dropFirst(4))
      else { continue }
      cells[tabID] = cell
    }
    return cells
  }

  func cell(_ tab: FakeTab) throws -> TabCell { try #require(try cells()[tab.tabID]) }

  func icon(of cell: TabCell) throws -> PageIconView? {
    func find(_ view: NSView) -> PageIconView? {
      if let icon = view as? PageIconView, icon.accessibilityIdentifier() == "clair.tabFavicon" { return icon }
      return view.subviews.lazy.compactMap(find).first
    }
    return find(cell)
  }

  @Test func aRowFollowsItsTabsLoading() throws {
    w.browser.change(docs.with(isLoading: true))
    settle()
    #expect(try icon(of: try cell(docs))?.icon == .spinner)
    w.browser.change(docs.with(isLoading: false))
    settle()
    #expect(try icon(of: try cell(docs))?.icon == .blank(.row))
  }

  @Test func aRowFollowsItsTabsSound() throws {
    w.browser.change(mail.with(isAudible: true))
    settle()
    let cell = try cell(mail)
    #expect(cell.showsSpeaker && cell.speakerRoom == TabCell.roomWithSpeaker)
    w.browser.change(mail.with(isAudible: false, isMuted: true))
    settle()
    #expect(cell.showsSpeaker)
    w.browser.change(mail.with(isAudible: false, isMuted: false))
    settle()
    #expect(!cell.showsSpeaker && cell.speakerRoom == TabCell.roomWithoutSpeaker)
  }

  /// The row shows the recording dot while its tab uses the camera or the
  /// microphone, laid out again with nothing telling it, its favicon at its
  /// new place in that pass, without a slide.
  @Test func aRowFollowsItsTabsRecording() throws {
    let cell = try cell(mail)
    let icon = try #require(try icon(of: cell))
    let start = icon.frame.minX
    #expect(cell.recordingDot.map(\.isHidden) ?? true)
    w.browser.change(mail.with(indicators: .microphone))
    settle()
    let dot = try #require(cell.recordingDot)
    #expect(!dot.isHidden)
    #expect(icon.frame.minX == start + 14)
    #expect(icon.layer?.animationKeys() == nil && dot.layer?.animationKeys() == nil)
    #expect(cell.leadingStart.animations.isEmpty)
    // Screen sharing alone shows none.
    w.browser.change(mail.with(indicators: .screenCapture))
    settle()
    #expect(dot.isHidden && icon.frame.minX == start)
    w.browser.change(mail.with(indicators: [.camera, .screenCapture]))
    settle()
    #expect(!dot.isHidden && icon.frame.minX == start + 14)
    #expect(dot.tooltip.text == "This tab is using your camera or microphone")
    // Shared by another page, the row has a ring besides, or alone.
    #expect(cell.sharedRing == nil)
    w.browser.change(mail.with(indicators: [.camera, .shared]))
    settle()
    let ring = try #require(cell.sharedRing)
    #expect(!dot.isHidden && !ring.isHidden && ring.frame == cell.box.convert(cell.pill.frame, from: cell))
    #expect(ring.accessibilityLabel() == "This tab is being shared")
    w.browser.change(mail.with(indicators: .shared))
    settle()
    #expect(dot.isHidden && !ring.isHidden && icon.frame.minX == start)
    w.browser.change(mail.with(indicators: []))
    settle()
    #expect(dot.isHidden && ring.isHidden && icon.frame.minX == start)
    #expect(icon.layer?.animationKeys() == nil)
  }

  /// split-view, "Recording dot on a split": each chip of a Today split's
  /// row follows its own page, laid out again with nothing telling it.
  @Test func aSplitsChipsFollowTheirPagesRecording() throws {
    w.browser.split(tab: mail.tabID, with: news.tabID, side: .trailing)
    settle()
    let table = try table()
    let split = try #require(
      (0..<table.numberOfRows).lazy.compactMap { table.view(atColumn: 0, row: $0, makeIfNecessary: false) as? SplitCell }
        .first)
    func chip(_ title: String) throws -> SplitChipView {
      func find(_ view: NSView) -> SplitChipView? {
        if let chip = view as? SplitChipView, chip.accessibilityLabel() == title { return chip }
        return view.subviews.lazy.compactMap(find).first
      }
      return try #require(find(split))
    }
    func current(_ tab: FakeTab) throws -> FakeTab {
      try #require(w.browser.tabs.first { $0.tabID == tab.tabID } as? FakeTab)
    }
    let leading = try chip("Mail"), trailing = try chip("News")
    #expect(leading.recordingDot.isHidden && trailing.recordingDot.isHidden)
    w.browser.change(try current(news).with(indicators: .camera))
    settle()
    #expect(leading.recordingDot.isHidden && !trailing.recordingDot.isHidden)
    w.browser.change(try current(mail).with(indicators: .microphone))
    settle()
    #expect(!leading.recordingDot.isHidden && !trailing.recordingDot.isHidden)
    w.browser.change(try current(news).with(indicators: []))
    settle()
    #expect(!leading.recordingDot.isHidden && trailing.recordingDot.isHidden)
    // One that's shared has the ring of a tab's row, with the dot or alone.
    #expect(leading.sharedRing.isHidden)
    w.browser.change(try current(mail).with(indicators: [.microphone, .shared]))
    settle()
    #expect(!leading.recordingDot.isHidden && !leading.sharedRing.isHidden && trailing.sharedRing.isHidden)
    #expect(leading.sharedRing.frame == leading.bounds)
    w.browser.change(try current(mail).with(indicators: .shared))
    settle()
    #expect(leading.recordingDot.isHidden && !leading.sharedRing.isHidden)
    w.browser.change(try current(mail).with(indicators: .screenCapture))
    settle()
    #expect(leading.recordingDot.isHidden && trailing.recordingDot.isHidden && leading.sharedRing.isHidden)
  }

  @Test func theSelectedRowFollowsTheActiveTab() throws {
    #expect(try cell(docs).box.isAccessibilitySelected())
    w.browser.setActive(news.tabID)
    settle()
    #expect(try cell(news).box.isAccessibilitySelected())
    #expect(!(try cell(docs).box.isAccessibilitySelected()))
  }

  /// While the command bar is open for a new tab, "New Tab" is drawn as the
  /// open tab, and the active tab's row isn't, though it still says it's
  /// selected.
  @Test func newTabTakesTheActiveRowsLook() throws {
    let cell = try cell(docs)
    #expect(cell.showsActive && cell.pill.fill === SidebarFill.activePillColor)
    w.controller.newTab()
    settle()
    #expect(!cell.showsActive && cell.pill.fill !== SidebarFill.activePillColor && !cell.pill.hasShadow)
    #expect(cell.box.isAccessibilitySelected())
    w.model.commandBar = nil
    settle()
    #expect(cell.showsActive && cell.pill.hasShadow)
  }

  /// A change of one tab's title marks its row for layout, and no other,
  /// and the list's own update, a turn later, lays out no other row.
  @Test func oneTabsTitleLaysOutItsRowAndNoOther() throws {
    let cells = try cells()
    #expect(cells.count == 3)
    #expect(!cells.values.contains(where: isMarked), "A row waits for layout before the change")
    let counter = LayoutCounter(TabListRowBox.self)
    defer { counter.remove() }
    w.browser.change(mail.with(title: "Mail, edited"))
    let mailCell = try #require(cells[mail.tabID])
    #expect(isMarked(mailCell))
    let others = cells.filter { $0.key != mail.tabID }.values
    #expect(!others.contains(where: isMarked))
    settle()
    #expect(mailCell.titleLabel.stringValue == "Mail, edited")
    #expect(counter.count(of: mailCell.box) >= 1)
    #expect(others.allSatisfy { counter.count(of: $0.box) == 0 }, "\(others.map { counter.count(of: $0.box) })")
  }
}

/// A page's icon: drawn in its own bounds, with the spinner centred by
/// constraints, and as big as what it shows. What a row shows of its tab is
/// `TabListObservationTests`'.
@MainActor
@Suite(.readsTheLayoutLogAfterEachTest)
struct PageIconViewTests {

  /// The spinner is a subview only while the page loads, in the middle of
  /// whatever room the icon has, and the layout is sound in a row's 18 pt
  /// and a switcher card's 16 pt.
  @Test func theSpinnerIsCentredByConstraints() throws {
    let icon = PageIconView()
    icon.icon = .spinner
    let spinner = try #require(icon.subviews.first as? NSProgressIndicator)
    #expect(!spinner.translatesAutoresizingMaskIntoConstraints)
    expectSoundLayout(of: icon, sizes: [NSSize(width: 16, height: 16), NSSize(width: 18, height: 18)])
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 40, height: 40), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    let content = NSView(frame: NSRect(x: 0, y: 0, width: 40, height: 40))
    window.contentView = content
    content.addSubview(constrained: icon)
    NSLayoutConstraint.activate([
      icon.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 4),
      icon.topAnchor.constraint(equalTo: content.topAnchor, constant: 4),
      icon.widthAnchor.constraint(equalToConstant: 18), icon.heightAnchor.constraint(equalToConstant: 18),
    ])
    content.layoutSubtreeIfNeeded()
    #expect(nearly(spinner.frame.midX, icon.bounds.midX, in: icon))
    #expect(nearly(spinner.frame.midY, icon.bounds.midY, in: icon))
    icon.icon = .globe(size: PageIconView.symbolSize)
    #expect(icon.subviews.isEmpty)
  }

  /// A symbol it draws is upright: the crossed-out eye's slash runs as an
  /// image view draws it, though the view is flipped (a reflected symbol
  /// runs the other way).
  @Test func itsSymbolsAreUpright() throws {
    let icon = PageIconView()
    icon.frame = NSRect(x: 0, y: 0, width: 36, height: 36)
    icon.icon = .incognito
    let drawn = try SymbolOrientation.slope(of: icon)
    let reference = NSImageView(frame: icon.frame)
    reference.image = NSImage(systemSymbolName: "eye.slash", accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: PageIconView.symbolSize, weight: .regular))
    reference.contentTintColor = .labelColor
    let expected = try SymbolOrientation.slope(of: reference)
    #expect(expected > 0, "the reference's slash doesn't run down from its top-leading corner: \(expected)")
    #expect(drawn * expected > 0, "drawn \(drawn), as an image view draws it \(expected)")
  }

  /// It draws the favicon at its size in its middle, and nothing for none.
  @Test func itDrawsTheFaviconInItsMiddle() throws {
    let icon = PageIconView()
    icon.frame = NSRect(x: 0, y: 0, width: 18, height: 18)
    icon.faviconSize = 10
    let red = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
      NSColor.red.setFill()
      rect.fill()
      return true
    }
    func alpha(at x: Int, _ y: Int) throws -> CGFloat {
      let bitmap = try #require(icon.bitmapImageRepForCachingDisplay(in: icon.bounds))
      icon.cacheDisplay(in: icon.bounds, to: bitmap)
      let scale = CGFloat(bitmap.pixelsWide) / icon.bounds.width
      return bitmap.colorAt(x: Int(CGFloat(x) * scale), y: Int(CGFloat(y) * scale))?.alphaComponent ?? 0
    }
    icon.icon = .favicon(red)
    #expect(try alpha(at: 9, 9) > 0.9)
    #expect(try alpha(at: 2, 2) < 0.1)
    icon.icon = nil
    #expect(try alpha(at: 9, 9) < 0.1)
  }
}

/// `SymbolDrawing` draws upright in a flipped view, an unflipped one and a
/// flipped image, as a drag's image is.
@MainActor
struct SymbolDrawingTests {
  /// An image whose top half is ink.
  private let topHalf = NSImage(size: NSSize(width: 10, height: 10), flipped: false) { rect in
    NSColor.black.setFill()
    NSRect(x: 0, y: rect.midY, width: rect.width, height: rect.height / 2).fill()
    return true
  }

  private final class Host: NSView {
    let drawsFlipped: Bool
    let image: NSImage
    init(flipped: Bool, image: NSImage) {
      drawsFlipped = flipped
      self.image = image
      super.init(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { drawsFlipped }
    override func draw(_ dirtyRect: NSRect) {
      guard let context = NSGraphicsContext.current?.cgContext else { return }
      SymbolDrawing.draw(image, color: .red, in: bounds, scale: 2, context: context)
    }
  }

  /// The ink's alpha in the top and the bottom rows of `bitmap`.
  private func topAndBottom(_ bitmap: NSBitmapImageRep) -> (CGFloat, CGFloat) {
    let x = bitmap.pixelsWide / 2
    return (
      bitmap.colorAt(x: x, y: 1)?.alphaComponent ?? 0, bitmap.colorAt(x: x, y: bitmap.pixelsHigh - 2)?.alphaComponent ?? 0
    )
  }

  @Test func itsInkIsUprightInAFlippedViewAndAnUnflippedOne() throws {
    for flipped in [true, false] {
      let host = Host(flipped: flipped, image: topHalf)
      let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
      host.cacheDisplay(in: host.bounds, to: bitmap)
      let (top, bottom) = topAndBottom(bitmap)
      #expect(top > 0.9 && bottom < 0.1, "flipped: \(flipped), top \(top), bottom \(bottom)")
    }
  }

  @Test func itsInkIsUprightInAFlippedImage() throws {
    let image = topHalf
    let drawn = NSImage(size: NSSize(width: 10, height: 10), flipped: true) { rect in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      SymbolDrawing.draw(image, color: .red, in: rect, scale: 2, context: context)
      return true
    }
    let data = try #require(drawn.tiffRepresentation)
    let bitmap = try #require(NSBitmapImageRep(data: data))
    let (top, bottom) = topAndBottom(bitmap)
    #expect(top > 0.9 && bottom < 0.1, "top \(top), bottom \(bottom)")
  }
}

/// Which way a drawn symbol's ink slopes, from a view's own drawing.
@MainActor
enum SymbolOrientation {
  /// How far across the ink's lowest rows are from its highest ones, over
  /// the ink's width: positive for a slash from the top-leading corner down
  /// to the bottom-trailing one, as `eye.slash`'s, whose ends reach past the
  /// eye, and negative for one reflected top to bottom.
  static func slope(of view: NSView) throws -> CGFloat {
    // At four pixels a point, whatever the display's scale, so a 13 pt
    // symbol's slash has pixels enough to tell its direction.
    let bitmap = try #require(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(view.bounds.width * 4), pixelsHigh: Int(view.bounds.height * 4),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0))
    bitmap.size = view.bounds.size
    view.cacheDisplay(in: view.bounds, to: bitmap)
    var points: [(Int, Int)] = []
    for y in 0..<bitmap.pixelsHigh {
      for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.5 {
        points.append((x, y))
      }
    }
    try #require(points.count > 10)
    let minX = points.map(\.0).min()!, maxX = points.map(\.0).max()!
    let minY = points.map(\.1).min()!, maxY = points.map(\.1).max()!
    let band = max(1, (maxY - minY + 1) / 10)
    func meanX(_ rows: ClosedRange<Int>) -> CGFloat {
      let xs = points.filter { rows.contains($0.1) }.map { CGFloat($0.0) }
      return xs.reduce(0, +) / CGFloat(max(1, xs.count))
    }
    // Down the bitmap: its first row is the top.
    let top = meanX(minY...(minY + band - 1)), bottom = meanX((maxY - band + 1)...maxY)
    return (bottom - top) / CGFloat(max(1, maxX - minX))
  }
}
