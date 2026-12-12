// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ObjectiveC

/// Counts each view's `layout()` calls while it's installed, for the views of
/// a class that overrides it, or with `NSView` for every view, since each
/// `layout()` reaches `NSView`'s through `super`. AppKit calls `layout()`
/// through the Objective-C runtime, whoever asks for the pass.
@MainActor
final class LayoutCounter {
  private(set) var counts: [ObjectIdentifier: Int] = [:]
  private let method: Method
  private let original: IMP

  init(_ type: NSView.Type) {
    method = class_getInstanceMethod(type, #selector(NSView.layout))!
    original = method_getImplementation(method)
    typealias Layout = @convention(c) (AnyObject, Selector) -> Void
    let original = unsafeBitCast(self.original, to: Layout.self)
    let counting: @convention(block) (AnyObject) -> Void = { [weak self] view in
      MainActor.assumeIsolated { self?.counts[ObjectIdentifier(view), default: 0] += 1 }
      original(view, #selector(NSView.layout))
    }
    method_setImplementation(method, imp_implementationWithBlock(counting))
  }

  func count(of view: NSView) -> Int { counts[ObjectIdentifier(view)] ?? 0 }
  var total: Int { counts.values.reduce(0, +) }

  func reset() { counts = [:] }

  /// Puts the method back.
  func remove() { method_setImplementation(method, original) }
}
