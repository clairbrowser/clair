// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// A field that runs `onWindow` once, after it joins a window: before then, it
/// can't take the keyboard.
class FocusingField: NSTextField {
  var onWindow: (@MainActor () -> Void)?

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    guard window != nil, let onWindow else { return }
    self.onWindow = nil
    Task { @MainActor in onWindow() }
  }
}

/// A row's title as a field (tab-names spec, design D11): the same font, no
/// border, on the row's pill. Return keeps the text; Esc discards it, and
/// clicking elsewhere keeps it.
final class RenameField: FocusingField, NSTextFieldDelegate {
  /// What a draft does to the current name: a row's name clears when emptied,
  /// a folder's stays (add-tab-folders D6).
  typealias Change = (_ draft: String, _ current: String?) -> PinsLogic.NameChange

  /// What the field edits.
  struct Content {
    let rename: RowRename
    let text: String
    /// What an empty field shows: the page's title.
    let placeholder: String
    /// The custom name now, which an unchanged draft keeps.
    var current: String?
    /// A folder's name is semibold (add-tab-folders D4).
    var font = Metrics.Row.titleFont
    var change: Change = { PinsLogic.nameChange(draft: $0, current: $1) }
    let onEnd: (PinsLogic.NameChange) -> Void
  }

  /// The edit, as the row last described it.
  var content: Content {
    didSet { placeholderString = content.placeholder }
  }
  /// The end of an edit before the field has the keyboard is no edit at all.
  private var isEditing = false
  private var ended = false

  init(_ content: Content) {
    self.content = content
    super.init(frame: .zero)
    stringValue = content.text
    isBordered = false
    drawsBackground = false
    focusRingType = .none
    font = content.font
    placeholderString = content.placeholder
    lineBreakMode = .byTruncatingTail
    cell?.usesSingleLineMode = true
    delegate = self
    setAccessibilityIdentifier("clair.renameField")
    onWindow = { [weak self] in self?.takeKeyboard() }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  private func takeKeyboard() {
    guard let window, window.makeFirstResponder(self), let editor = currentEditor() else { return }
    let length = (stringValue as NSString).length
    if content.rename.selectsAll {
      editor.selectedRange = NSRange(location: 0, length: length)
    } else {
      editor.selectedRange = NSRange(location: min(content.rename.caret ?? length, length), length: 0)
    }
    isEditing = true
  }

  /// The caret's offset in `title`, as `NSRange` counts, for a click `x`
  /// points from its start.
  static func caret(in title: String, at x: CGFloat) -> Int {
    let attributes: [NSAttributedString.Key: Any] = [.font: Metrics.Row.titleFont]
    var offset = 0
    for index in title.indices {
      let prefix = String(title[..<title.index(after: index)])
      let width = (prefix as NSString).size(withAttributes: attributes).width
      let previous = (String(title[..<index]) as NSString).size(withAttributes: attributes).width
      if x < (previous + width) / 2 {
        return offset
      }
      offset += title[index].utf16.count
    }
    return title.utf16.count
  }

  // MARK: NSTextFieldDelegate

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    switch selector {
    case #selector(NSResponder.insertNewline(_:)):
      end(content.change(textView.string, content.current))
      return true
    case #selector(NSResponder.cancelOperation(_:)):
      end(.unchanged)
      return true
    default:
      return false
    }
  }

  func controlTextDidEndEditing(_ notification: Notification) {
    // Clicking elsewhere keeps the edit, as in Arc (tab-names spec).
    guard isEditing else { return }
    end(content.change(stringValue, content.current))
  }

  private func end(_ change: PinsLogic.NameChange) {
    guard !ended else { return }
    ended = true
    content.onEnd(change)
  }
}
