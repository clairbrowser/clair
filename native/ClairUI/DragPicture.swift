// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// The picture a sidebar drag shows over a view, in place of the row or tile
/// that was lifted: the favorites' tile, or the page's card.
@MainActor
final class DragPicture {
  private unowned let view: NSView
  /// Each dragging item's own picture, and how far from the pointer it was.
  private var originals: [Int: (offset: CGPoint, size: CGSize, components: [NSDraggingImageComponent])] = [:]

  init(over view: NSView) {
    self.view = view
  }

  /// Shows `image`, centred on the pointer, for every dragging item.
  func show(_ image: NSImage?, for drag: any NSDraggingInfo) {
    guard let image else { return }
    let point = view.convert(drag.draggingLocation, from: nil)
    let size = image.size
    enumerateItems(of: drag) { [self] item, index in
      if originals[index] == nil {
        let frame = item.draggingFrame
        originals[index] = (
          CGPoint(x: frame.minX - point.x, y: frame.minY - point.y), frame.size, item.imageComponents ?? []
        )
      }
      item.setDraggingFrame(
        NSRect(x: point.x - size.width / 2, y: point.y - size.height / 2, width: size.width, height: size.height),
        contents: image)
    }
  }

  /// Puts each dragging item's own picture back, as far from the pointer as
  /// it was.
  func restore(for drag: any NSDraggingInfo) {
    guard !originals.isEmpty else { return }
    let point = view.convert(drag.draggingLocation, from: nil)
    enumerateItems(of: drag) { [self] item, index in
      guard let original = originals[index] else { return }
      let components = original.components
      item.draggingFrame = NSRect(
        origin: CGPoint(x: point.x + original.offset.x, y: point.y + original.offset.y), size: original.size)
      item.imageComponentsProvider = { components }
    }
    forget()
  }

  /// Another drag came, or this one ended.
  func forget() { originals = [:] }

  private func enumerateItems(of drag: any NSDraggingInfo, _ body: @escaping (NSDraggingItem, Int) -> Void) {
    drag.enumerateDraggingItems(
      options: [], for: view, classes: [NSPasteboardItem.self], searchOptions: [:]
    ) { item, index, _ in body(item, index) }
  }
}
