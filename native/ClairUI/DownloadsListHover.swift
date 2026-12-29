// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// When the downloads list opens and closes: it opens as the pointer rests on
/// the downloads button, or at once while the button shows a download running or
/// one not seen, and closes once the pointer has left the button and the list. In
/// the rest of the footer it waits longer, so that a pointer that cuts the corner
/// on its way up to a download still finds the list.
///
/// It only sets `model.isDownloadsListOpen`. The footer and the list say where
/// the pointer is.
final class DownloadsListHover {
  /// How long the pointer rests on the button before the list opens.
  static let openDelay: TimeInterval = 0.125
  /// How long the list stays once the pointer has left, and while it's in the
  /// footer.
  static let closeDelay: TimeInterval = 0.07
  static let footerCloseDelay: TimeInterval = 0.5

  enum Place: Equatable {
    case button, list, footer, elsewhere
  }

  /// What the pointer's place asks of the list.
  enum Step: Equatable {
    case open(after: TimeInterval)
    case close(after: TimeInterval)
    /// It stays as it is, whatever was on its way.
    case stay
  }

  static func step(at place: Place, isOpen: Bool, isMarked: Bool) -> Step {
    switch place {
    case .button: isOpen ? .stay : .open(after: isMarked ? 0 : openDelay)
    case .list: .stay
    case .footer: isOpen ? .close(after: footerCloseDelay) : .stay
    case .elsewhere: isOpen ? .close(after: closeDelay) : .stay
    }
  }

  /// Whether the pointer is over the downloads button, the footer around it and
  /// the list.
  var isOverButton = false {
    didSet {
      guard isOverButton != oldValue else { return }
      if isOverButton {
        // Looks at once, and again as the button's marks change under a pointer that
        // rests there.
        marks.start()
      } else {
        marks.stop()
        isDismissed = false
        pointerMoved()
      }
    }
  }
  var isOverFooter = false {
    didSet { if isOverFooter != oldValue { pointerMoved() } }
  }
  var isOverList = false {
    didSet { if isOverList != oldValue { pointerMoved() } }
  }
  /// Keeps the list open wherever the pointer is, while a file is dragged out of
  /// it.
  var isHeld = false {
    didSet { if isHeld != oldValue { pointerMoved() } }
  }

  private let model: BrowserWindowModel
  /// Whether a click on the button put the list away, until the pointer leaves
  /// the button.
  private var isDismissed = false
  private var pending: Task<Void, Never>?
  /// Follows what the button shows while the pointer is on it.
  private lazy var marks = ModelEffect(starts: false) { [weak self] in
    guard let self else { return }
    _ = (self.isMarked, self.model.downloads.isEmpty)
    ModelEffect.untracked { [weak self] in self?.pointerMoved() }
  }
  /// The pointer asked for the list, but the file of every download is gone: there's
  /// none left for the button to mark.
  var onNothingLeft: () -> Void = {}
  /// Waits out a delay; tests replace it so they don't depend on the clock.
  var wait: (TimeInterval) async -> Void = { try? await Task.sleep(for: .seconds($0)) }

  init(model: BrowserWindowModel) {
    self.model = model
  }

  private var place: Place {
    isOverButton ? .button : isOverList ? .list : isOverFooter ? .footer : .elsewhere
  }

  /// Whether the button shows a download that runs, or one not seen.
  private var isMarked: Bool { model.downloadProgress != nil || model.hasUnseenDownloads }

  private func pointerMoved() {
    pending?.cancel()
    pending = nil
    guard !isHeld, !isDismissed else { return }
    switch Self.step(at: place, isOpen: model.isDownloadsListOpen, isMarked: isMarked) {
    case .open(let delay): set(true, after: delay)
    case .close(let delay): set(false, after: delay)
    case .stay: break
    }
  }

  private func set(_ isOpen: Bool, after delay: TimeInterval) {
    guard delay > 0 else { return show(isOpen) }
    let wait = wait
    pending = Task { [weak self] in
      await wait(delay)
      guard !Task.isCancelled, let self else { return }
      self.pending = nil
      self.show(isOpen)
    }
  }

  private func show(_ isOpen: Bool) {
    model.showDownloadsList(isOpen)
    if isOpen, !model.isDownloadsListOpen, model.hasUnseenDownloads { onNothingLeft() }
  }

  /// A click on the button does something else, and puts the list away until the
  /// pointer comes back to it.
  func buttonClicked() {
    pending?.cancel()
    pending = nil
    isDismissed = isOverButton
    model.showDownloadsList(false)
  }

  /// VoiceOver, which has no pointer to rest on the button, opens the list and
  /// closes it with an action.
  func toggle() {
    pending?.cancel()
    pending = nil
    show(!model.isDownloadsListOpen)
  }
}
