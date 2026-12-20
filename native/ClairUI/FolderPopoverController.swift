// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What shows and hides a folder's popover: its panel, or a test's stand-in.
@MainActor
protocol FolderPopoverPresenting: AnyObject {
  /// Shows the popover of `folderID` beside its row `row`, in place of any
  /// other.
  func showPopover(of folderID: FolderID, beside row: NSView)
  /// Hides the popover, giving the window the keyboard back.
  func hidePopover()
  /// Readies the popover of a folder whose row `row` the pointer rests on,
  /// so that it shows as soon as the rest ends.
  func preparePopover(beside row: NSView)
  /// The rest ended without the popover showing.
  func cancelPreparation()
  /// Whether the pointer is between the shown popover's row and the popover,
  /// on its way from one to the other.
  var isPointerBetweenRowAndPopover: Bool { get }
}

/// A wait the controller can cancel.
@MainActor
final class FolderPopoverTimer {
  private let onCancel: () -> Void

  init(cancel: @escaping () -> Void) {
    onCancel = cancel
  }

  func cancel() { onCancel() }
}

/// What the controller waits with: the main actor's clock, or a test's.
@MainActor
protocol FolderPopoverClock {
  /// Runs `body` after `delay`, unless the timer is cancelled first.
  func after(_ delay: Duration, _ body: @escaping @MainActor () -> Void) -> FolderPopoverTimer
}

/// The main actor's clock.
struct FolderPopoverRunLoopClock: FolderPopoverClock {
  /// A timer on the run loop, in its common modes, as the window's other
  /// waits: also during a drag or a live resize.
  func after(_ delay: Duration, _ body: @escaping @MainActor () -> Void) -> FolderPopoverTimer {
    let seconds = Double(delay.components.seconds) + Double(delay.components.attoseconds) / 1e18
    let timer = Timer(timeInterval: seconds, repeats: false) { _ in
      MainActor.assumeIsolated { body() }
    }
    RunLoop.main.add(timer, forMode: .common)
    return FolderPopoverTimer { timer.invalidate() }
  }
}

/// When a closed folder's popover shows and goes (add-folder-hover-list D2,
/// D6), one per window: it shows once the pointer has rested on the folder's
/// row, stays while the pointer is on the row or the popover, or while text
/// is typed in it, and goes a moment after the pointer has left both, or at
/// once for Esc, a click outside, a choice or anything that keeps it from
/// showing.
@MainActor
final class FolderPopoverController {
  private let model: BrowserWindowModel
  private let clock: any FolderPopoverClock
  weak var presenter: (any FolderPopoverPresenting)?
  /// Whether something outside the model keeps the popover from showing: the
  /// window not key, a menu, a drag, a dialog or the tab switcher.
  var isBlocked: () -> Bool = { false }

  /// The folder whose popover shows.
  private(set) var shown: FolderID?
  /// Whether text is typed in the popover's field, which holds it open
  /// wherever the pointer is.
  private(set) var isHeld = false
  private var isPointerInPopover = false
  /// The folder's row under the pointer.
  private var hovered: (folderID: FolderID, row: NSView)?
  /// Every row that reports the pointer over it, the latest last.
  private var hoveredRows: [(folderID: FolderID, row: NSView)] = []
  /// The folder whose row the pointer rests on, and the wait for it.
  private(set) var restingOn: FolderID?
  private var rest: FolderPopoverTimer?
  /// The wait once the pointer has left the row and the popover.
  private var grace: FolderPopoverTimer?
  /// The folder Esc closed the popover of: none shows for it again until the
  /// pointer has left its row.
  private var dismissed: FolderID?
  private var effect: ModelEffect?

  init(model: BrowserWindowModel, clock: any FolderPopoverClock = FolderPopoverRunLoopClock()) {
    self.model = model
    self.clock = clock
    effect = ModelEffect { [weak self] in self?.followModel() }
  }

  /// Whether the popover is leaving: the pointer has left, and it waits.
  var isLeaving: Bool { grace != nil }

  // MARK: The row

  /// The pointer came over the row of `folderID`, or left it. A row that's
  /// renamed reports itself not hovered.
  func rowHoverChanged(_ folderID: FolderID, isHovered: Bool, row: NSView) {
    if isHovered {
      hoveredRows.removeAll { $0.folderID == folderID }
      hoveredRows.append((folderID, row))
      entered(folderID, row: row)
    } else {
      hoveredRows.removeAll { $0.folderID == folderID }
      if dismissed == folderID { dismissed = nil }
      guard hovered?.folderID == folderID else {
        // The shown row's leaving, come after a newer row's arrival: its
        // grace starts, and the newer row's rest goes on.
        if shown == folderID { pointerLeft() }
        return
      }
      hovered = nil
      if restingOn == folderID { cancelRest() }
      if shown == folderID { pointerLeft() }
      // Another row still reports the pointer: events that came late, such
      // as a row crossed on the way, can end after the row it rests on began.
      if let (other, row) = hoveredRows.last { entered(other, row: row) }
    }
  }

  private func entered(_ folderID: FolderID, row: NSView) {
    hovered = (folderID, row)
    if shown == folderID {
      cancelGrace()
      return
    }
    // While text is typed, other rows do nothing.
    guard !isHeld, dismissed != folderID else { return }
    startRest(on: folderID, row: row)
  }

  /// A click on the row of `folderID`, which has opened or closed it: one
  /// that closed it under the pointer starts a new rest.
  func rowClicked(_ folderID: FolderID) {
    cancelRest()
    if shown != nil { hide() }
    guard let hovered, hovered.folderID == folderID, dismissed != folderID else { return }
    startRest(on: folderID, row: hovered.row)
  }

  private func startRest(on folderID: FolderID, row: NSView) {
    rest?.cancel()
    restingOn = folderID
    // The panel readied for another row moves to this one.
    if canShow(folderID) {
      presenter?.preparePopover(beside: row)
    } else {
      presenter?.cancelPreparation()
    }
    rest = clock.after(Metrics.FolderPopover.delay) { [weak self] in self?.restEnded() }
  }

  private func cancelRest() {
    rest?.cancel()
    rest = nil
    if restingOn != nil { presenter?.cancelPreparation() }
    restingOn = nil
  }

  private func restEnded() {
    rest = nil
    guard let folderID = restingOn else { return }
    restingOn = nil
    guard let hovered, hovered.folderID == folderID, canShow(folderID) else {
      presenter?.cancelPreparation()
      return
    }
    if shown != nil { hide() }
    shown = folderID
    isHeld = false
    isPointerInPopover = false
    presenter?.showPopover(of: folderID, beside: hovered.row)
  }

  /// Whether the popover of `folderID` may show: the folder is closed and
  /// has a tab, isn't renamed, and nothing else holds the window.
  private func canShow(_ folderID: FolderID) -> Bool {
    guard let folder = folder(folderID), FolderPopoverList.showsPopover(for: folder) else { return false }
    return model.renaming?.row != .folder(folderID) && model.commandBar == nil && model.isWindowKey && !isBlocked()
  }

  private func folder(_ folderID: FolderID) -> (any ClairFolder)? {
    PinsLogic.allFolders(model.pinnedItems).first { $0.folderID == folderID }
  }

  // MARK: The popover

  /// The pointer came into the popover, or left it.
  func pointerInPopoverChanged(_ isInside: Bool) {
    isPointerInPopover = isInside
    if isInside {
      cancelGrace()
    } else {
      pointerLeft()
    }
  }

  /// The field's text changed: while it holds text, the popover stays
  /// wherever the pointer is.
  func textChanged(isEmpty: Bool) {
    guard shown != nil else { return }
    isHeld = !isEmpty
    if isHeld {
      cancelGrace()
      cancelRest()
    } else {
      pointerLeft()
    }
  }

  /// Esc: the popover goes, and doesn't show again until the pointer has
  /// left the row.
  func escape() {
    if let shown, hovered?.folderID == shown { dismissed = shown }
    hide()
  }

  /// A click outside the popover, a choice, or anything else that ends it
  /// at once.
  func dismiss() {
    cancelRest()
    hide()
  }

  /// The pointer may have left both the row and the popover: with nothing
  /// typed, it goes after the grace, unless the pointer is then between
  /// them, as in Arc, where the grace starts again
  /// (match-arc-folder-popover-motion D9).
  private func pointerLeft() {
    guard let shown, !isHeld, !isPointerInPopover, hovered?.folderID != shown, grace == nil else { return }
    grace = clock.after(Metrics.FolderPopover.grace) { [weak self] in
      guard let self else { return }
      self.grace = nil
      guard self.shown == shown, !self.isHeld, !self.isPointerInPopover, self.hovered?.folderID != shown else { return }
      if self.presenter?.isPointerBetweenRowAndPopover == true {
        self.pointerLeft()
      } else {
        self.hide()
      }
    }
  }

  private func cancelGrace() {
    grace?.cancel()
    grace = nil
  }

  private func hide() {
    cancelGrace()
    guard shown != nil else { return }
    shown = nil
    isHeld = false
    isPointerInPopover = false
    presenter?.hidePopover()
  }

  /// The popover goes as its folder opens, loses its last tab or is deleted,
  /// is renamed, or the command bar opens. A rest isn't stopped: its folder
  /// may be closing under the pointer, which the engine reports later, and
  /// its end checks again.
  private func followModel() {
    let items = model.pinnedItems
    let renaming = model.renaming
    let hasCommandBar = model.commandBar != nil
    let isWindowKey = model.isWindowKey
    guard let shown else { return }
    let folder = PinsLogic.allFolders(items).first { $0.folderID == shown }
    let holds =
      folder.map(FolderPopoverList.showsPopover(for:)) == true && renaming?.row != .folder(shown) && !hasCommandBar
      && isWindowKey
    guard !holds else { return }
    // Not while the effect reads the model: hiding writes to it.
    ModelEffect.untracked { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.shown == shown else { return }
        self.hide()
      }
    }
  }
}
