// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit

/// One backing pixel of `view`'s window, in points: what Auto Layout rounds
/// a frame's edges to. A point on a 1x display, as the hosted runner's, and
/// half a point on a Retina one; a point too for a view out of a window.
@MainActor
func onePixel(of view: NSView?) -> CGFloat {
  1 / (view?.window?.backingScaleFactor ?? 1)
}

/// Whether two lengths laid out in `view`'s window are the same within one
/// backing pixel, as two edges Auto Layout rounded apart can be.
@MainActor
func nearly(_ a: CGFloat, _ b: CGFloat, in view: NSView?) -> Bool {
  abs(a - b) <= onePixel(of: view) + 0.001
}
