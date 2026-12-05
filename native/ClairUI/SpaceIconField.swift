// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import SwiftUI

/// A Space's icon, where choosing one opens macOS's emoji picker (add-spaces
/// design D10). It wraps `IconPickerView`, which holds the behavior.
struct SpaceIconField: NSViewRepresentable {
  /// The icon it shows, or nil for none.
  let icon: String?
  /// The point size of the emoji.
  var size: CGFloat = 18
  /// Whether it takes focus, and opens the emoji picker, as it appears or
  /// when this becomes true.
  var isEditing: Bool
  /// The icon changed: a new emoji, or nil once deleted.
  let onChange: (String?) -> Void
  /// The edit ended, by Return, Esc or focus leaving it.
  var onEnd: () -> Void = {}

  func makeNSView(context: Context) -> IconPickerView {
    let view = IconPickerView()
    view.setAccessibilityIdentifier("clair.spaceIconField")
    return view
  }

  func updateNSView(_ view: IconPickerView, context: Context) {
    view.size = size
    view.icon = icon
    view.onChange = onChange
    view.onEnd = onEnd
    if isEditing {
      view.beginPicking()
    } else {
      view.cancelPicking()
    }
  }
}

/// A Space's icon that only the emoji picker changes: no visible text field,
/// caret or typing. The picker needs a text view to insert into, so while
/// picking an invisible field behind the icon has focus; whatever arrives in
/// it is cleared at once, and the first emoji kept (`SpaceIcon.edit(for:)`).
/// Delete removes the icon, Return or Esc ends the edit, and other keys do
/// nothing. Clicks pass through to the views behind it.
final class IconPickerView: NSView, NSTextFieldDelegate {
  /// The icon it shows, or nil for none.
  var icon: String? {
    didSet {
      label.stringValue = icon ?? ""
      needsLayout = true
    }
  }

  /// The point size of the emoji.
  var size: CGFloat = 18 {
    didSet {
      label.font = .systemFont(ofSize: size)
      needsLayout = true
    }
  }

  /// The picker chose an emoji, different from `icon`, or Delete removed it.
  var onChange: (String?) -> Void = { _ in }
  /// The edit ended, by Return, Esc or focus leaving the view.
  var onEnd: () -> Void = {}

  /// Whether an edit is under way.
  private(set) var isPicking = false
  /// An edit started, and the view takes focus once it's in a window.
  private var wantsFocus = false
  private let label = NSTextField(labelWithString: "")
  /// Where the picker inserts its emoji. Never drawn.
  let input = NSTextField()
  /// Opens macOS's emoji picker; tests replace it.
  var openPicker: () -> Void = { NSApp.orderFrontCharacterPalette(nil) }

  override init(frame: NSRect) {
    super.init(frame: frame)
    input.alphaValue = 0
    input.isBordered = false
    input.drawsBackground = false
    input.focusRingType = .none
    input.isEditable = false
    input.isSelectable = false
    input.cell?.usesSingleLineMode = true
    // The picker points at the insertion point: centered, it points at the
    // icon.
    input.alignment = .center
    input.delegate = self
    input.setAccessibilityElement(false)
    addSubview(input)

    label.font = .systemFont(ofSize: size)
    label.alignment = .center
    label.lineBreakMode = .byClipping
    label.setAccessibilityElement(false)
    addSubview(label)
    setAccessibilityElement(true)
    setAccessibilityRole(.image)
    setAccessibilityLabel(
      String(
        localized: "Space Icon", bundle: #bundle,
        comment: "What VoiceOver reads for the field that takes a Space's emoji icon."))
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override func accessibilityValue() -> Any? {
    icon
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    nil
  }

  /// The field across the view and the icon in its middle, laid out by hand:
  /// constraints would turn on Auto Layout for the whole window, where a view
  /// moved twice in one pass asks for another.
  override func layout() {
    super.layout()
    // By their alignment rectangles, as constraints placed them: a text
    // field's frame reaches past its text.
    let inputHeight = input.intrinsicContentSize.height
    input.frame = backingAlignedRect(
      input.frame(
        forAlignmentRect: NSRect(
          x: 0, y: (bounds.height - inputHeight) / 2, width: bounds.width, height: inputHeight)),
      options: .alignAllEdgesNearest)
    let size = label.intrinsicContentSize
    label.frame = backingAlignedRect(
      label.frame(
        forAlignmentRect: NSRect(
          x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2, width: size.width,
          height: size.height)),
      options: .alignAllEdgesNearest)
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsLayout = true
  }

  /// Starts an edit: focuses the invisible field and opens the emoji picker,
  /// now if the view is in a window, or else once SwiftUI puts it in one.
  func beginPicking() {
    guard !isPicking else { return }
    isPicking = true
    wantsFocus = true
    input.isEditable = true
    DispatchQueue.main.async { [weak self] in self?.takeFocusIfWanted() }
  }

  /// Ends an edit that something else ended, without reporting it.
  func cancelPicking() {
    guard isPicking else { return }
    isPicking = false
    wantsFocus = false
    stopEditing()
  }

  /// Text arrived: the picker's emoji, or typing, which changes nothing.
  func receive(_ text: String) {
    guard isPicking, case .set(let emoji) = SpaceIcon.edit(for: text), emoji != icon else { return }
    icon = emoji
    onChange(emoji)
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    DispatchQueue.main.async { [weak self] in self?.takeFocusIfWanted() }
  }

  private func takeFocusIfWanted() {
    guard wantsFocus, isPicking, let window, window.makeFirstResponder(input) else { return }
    wantsFocus = false
    openPicker()
  }

  private func stopEditing() {
    if input.currentEditor() != nil {
      window?.makeFirstResponder(nil)
    }
    input.stringValue = ""
    input.isEditable = false
  }

  /// Ends the edit and reports it, once.
  private func finish() {
    guard isPicking else { return }
    isPicking = false
    wantsFocus = false
    stopEditing()
    onEnd()
  }

  // MARK: NSTextFieldDelegate, for the invisible field

  func controlTextDidChange(_ notification: Notification) {
    let text = input.stringValue
    // Through the field editor: setting the field's value would end the
    // edit, and the picker would lose its place to insert.
    if let editor = input.currentEditor() {
      editor.string = ""
    } else {
      input.stringValue = ""
    }
    receive(text)
  }

  func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
    switch selector {
    case #selector(NSResponder.insertNewline(_:)), #selector(NSResponder.cancelOperation(_:)):
      finish()
    case #selector(NSResponder.deleteBackward(_:)), #selector(NSResponder.deleteForward(_:)):
      if isPicking, icon != nil {
        icon = nil
        onChange(nil)
      }
    case #selector(NSResponder.insertTab(_:)), #selector(NSResponder.insertBacktab(_:)):
      // Focus moves on, which ends the edit.
      return false
    default:
      // Moving, selecting and the rest have nothing to act on.
      break
    }
    return true
  }

  /// Focus left the field.
  func controlTextDidEndEditing(_ notification: Notification) {
    finish()
  }
}
