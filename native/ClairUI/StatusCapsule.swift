// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import Foundation

/// When the link status capsule shows and hides: it shows once the pointer
/// has rested on links for `showDelay`, and hides `hideDelay` after it leaves
/// them. While it shows, a new link replaces its text at once. A long address
/// is cut short until the pointer has been on its link for `growDelay`.
struct StatusCapsuleState: Equatable {
  static let showDelay: TimeInterval = 0.5
  static let hideDelay: TimeInterval = 0.5
  static let growDelay: TimeInterval = 1

  /// What the capsule shows, or nil while it's hidden.
  private(set) var shownText: String?
  /// What Chromium last reported.
  private(set) var reportedText: String?
  /// When the waiting change is due, if one is waiting.
  private(set) var deadline: TimeInterval?
  /// The link's address, without the words the modifier keys put around it.
  /// Off the links it's the last one's while the capsule still shows.
  private(set) var link: String?
  /// Whether the capsule shows the whole address, however long.
  private(set) var showsWhole = false
  /// When it will, while the pointer is on the link and it doesn't.
  private var growth: TimeInterval?
  /// When `tick` next has something to do.
  var nextDeadline: TimeInterval? { [deadline, growth].compactMap { $0 }.min() }

  /// Chromium reported `text` (nil when the pointer left the link) at `now`:
  /// `link` in the words of the modifier keys held, or as it is.
  mutating func report(_ text: String?, link: String? = nil, at now: TimeInterval) {
    follow(text == nil ? nil : link ?? text, at: now)
    reportedText = text
    switch (shownText, text) {
    case (nil, nil):
      // Left the link before the capsule showed.
      deadline = nil
    case (nil, .some):
      // Moving between links while waiting keeps the wait going.
      if deadline == nil {
        deadline = now + Self.showDelay
      }
    case (.some, .some(let text)):
      shownText = text
      deadline = nil
    case (.some, nil):
      deadline = now + Self.hideDelay
    }
  }

  /// Another link is cut short, and waits to be shown whole; new words around
  /// the same one change nothing. Off the links the wait ends, and the
  /// capsule stays as it is while it fades out.
  private mutating func follow(_ link: String?, at now: TimeInterval) {
    guard let link else {
      growth = nil
      return
    }
    if link != self.link {
      self.link = link
      showsWhole = false
      growth = nil
    }
    if !showsWhole, growth == nil { growth = now + Self.growDelay }
  }

  /// Applies what's due at `now`; returns whether the capsule changed.
  mutating func tick(at now: TimeInterval) -> Bool {
    var changed = false
    if let deadline, now >= deadline {
      self.deadline = nil
      shownText = reportedText
      changed = true
      // Hidden: the next link starts over, the same one too.
      if shownText == nil { reset() }
    }
    if let growth, now >= growth {
      self.growth = nil
      showsWhole = true
      changed = true
    }
    return changed
  }

  /// Hides the capsule at once, as when the command bar opens.
  mutating func reset() {
    self = StatusCapsuleState()
  }
}
