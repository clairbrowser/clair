// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI
import TipKit

/// Whether the tip on the downloads button has shown, on this Mac.
struct DownloadsTipPreference {
  static let key = "ClairDownloadsTipShown"

  let defaults: UserDefaults

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  var hasShown: Bool {
    get { defaults.bool(forKey: Self.key) }
    nonmutating set { defaults.set(newValue, forKey: Self.key) }
  }
}

/// What the downloads button does, for the first download that starts.
struct DownloadsTip: Tip {
  var title: Text {
    Text(
      "Your Downloads", bundle: #bundle,
      comment: "Title of the tip on the sidebar's downloads button, which shows once, as the first download starts.")
  }
  var message: Text? {
    Text(
      "Point at this button to see your downloads. Click it to show the latest one in Finder.", bundle: #bundle,
      comment: "Text of the tip on the sidebar's downloads button, which shows once, as the first download starts.")
  }
  var image: Image? { Image(systemName: "arrow.down.circle") }
}

/// Shows the tip on the downloads button once: for the first download that lands on
/// it. The preference remembers that it has, rather than TipKit's own store, which
/// would be a folder beside Clair's data that a reset leaves behind; so TipKit isn't
/// configured, and only draws the tip and says when its close button is clicked.
final class DownloadsTipPresenter: NSObject, NSPopoverDelegate {
  /// The symbol's, smaller than TipKit's own.
  private static let imageSize = CGSize(width: 26, height: 26)

  private let preference: DownloadsTipPreference
  private(set) var popover: NSPopover?
  /// Follows the tip until its close button is clicked.
  private var closing: Task<Void, Never>?
  /// Closes the tip as the downloads list, which it's about, opens, and as its
  /// button goes.
  private var listEffect: ModelEffect?

  init(preference: DownloadsTipPreference) {
    self.preference = preference
  }

  isolated deinit { close() }

  /// Shows the tip over `button`, unless it has shown before or the list is open,
  /// whose rows it would cover: the user has found it then.
  func show(on button: NSView, model: BrowserWindowModel) {
    guard !preference.hasShown, button.window != nil, !button.isHiddenOrHasHiddenAncestor else { return }
    preference.hasShown = true
    close()
    guard !model.isDownloadsListOpen else { return }
    let tip = DownloadsTip()
    let popover = TipNSPopover(tip)
    popover.imageSize = Self.imageSize
    // A click outside doesn't close it, as a page being used would at once.
    popover.behavior = .applicationDefined
    popover.appearance = button.window?.effectiveAppearance
    popover.delegate = self
    let keyboard = button.window?.firstResponder
    popover.show(relativeTo: button.bounds, of: button, preferredEdge: button.isFlipped ? .minY : .maxY)
    self.popover = popover
    // A popover takes the keyboard within its window as it opens, for its close
    // button. Nobody asked for this one: whoever is typing in the page types on.
    if let window = button.window, window.firstResponder !== keyboard { window.makeFirstResponder(keyboard) }
    closing = Task { [weak self] in
      for await status in tip.statusUpdates {
        if case .invalidated = status { self?.close() }
      }
    }
    listEffect = ModelEffect { [weak self, weak model] in
      let isDone =
        model.map {
          $0.isDownloadsListOpen || $0.newSpaceForm != nil || $0.isPageFullscreen
            || !($0.sidebar.isShownInPlace || $0.sidebar.isRevealed)
        } ?? true
      ModelEffect.untracked { if isDone { self?.close() } }
    }
  }

  func close() {
    closing?.cancel()
    closing = nil
    listEffect = nil
    popover?.close()
    popover = nil
  }

  /// It closed by itself, as with its button's window.
  func popoverDidClose(_ notification: Notification) { close() }
}
