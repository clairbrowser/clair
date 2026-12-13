// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import Observation

/// Checks at launch that AppKit keeps views up to date with the observable
/// objects they read (adopt-idiomatic-appkit-window D9; `native-layer`, "The
/// window follows its state on every supported macOS"). Views read the model
/// in `layout()` and the other methods AppKit tracks, and rely on AppKit
/// laying them out again when what they read changes. On macOS 15 that
/// depends on `NSObservationTrackingEnabled` in the app's Info.plist, which
/// `package.sh` sets; the owner has run Clair there and it works, but no CI
/// job runs macOS 15. When it doesn't,
/// the window still shows, but stops following its state, so the check logs
/// an error with the macOS version.
@MainActor
enum ObservationCheck {
  @Observable
  final class Probe {
    var value = 0
  }

  /// A view that reads the probe in `layout()`, as the window's views read
  /// the model.
  final class ProbeView: NSView {
    let probe: Probe

    init(_ probe: Probe) {
      self.probe = probe
      super.init(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layout() {
      _ = probe.value
      super.layout()
    }
  }

  /// Whether `view`, laid out in a window that never shows, is marked for
  /// layout once `change` has changed what it read. When it isn't, `report`
  /// gets an error naming the macOS version.
  @discardableResult
  static func run(view: NSView, change: () -> Void, report: (String) -> Void) -> Bool {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 10, height: 10), styleMask: .borderless, backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = view
    view.needsLayout = true
    window.layoutIfNeeded()
    change()
    let tracks = view.needsLayout
    window.contentView = nil
    if !tracks {
      report(
        """
        AppKit didn't mark a view for layout when an observable object it read in layout() changed, on macOS \
        \(ProcessInfo.processInfo.operatingSystemVersionString): the browser window won't follow its state. \
        Check NSObservationTrackingEnabled in Clair's Info.plist.
        """)
    }
    return tracks
  }

  /// The launch check, which logs its error.
  @discardableResult
  static func runAtLaunch() -> Bool {
    let probe = Probe()
    return run(view: ProbeView(probe), change: { probe.value += 1 }) { message in
      NativeLayer.logger.error("\(message, privacy: .public)")
    }
  }
}
