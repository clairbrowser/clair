// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

// drag [shots:<dir>:<x,y,w,h>] <x1> <y1> <x2> <y2> [<x3> <y3>]... [<hold seconds>]
//
// Drags with the mouse's own events, in screen points (as `probe.sh send tree`
// prints frames), at a hand's speed: press, hold, move in steps through each
// point, hold, let go. For SwiftUI drag gestures in Clair, which the probe's
// XCUITest `drag` doesn't reach. It holds 0.3 s at the end before letting go,
// or as long as a last odd number gives, which leaves time to screenshot the
// drag. It moves the real pointer, and the shell it runs from needs
// permission to post events (Privacy & Security > Accessibility). Bring the
// app forward first (`probe.sh send activate`). Arc takes these drags too,
// though the probe's `drag` doesn't start one there.
//
// With `shots:<dir>:<x,y,w,h>` first, it stops for a moment at every point
// after the first and captures that screen rectangle, in points, to
// <dir>/p<nn>-<x>-<y>.png with the button still down: the drop feedback at each
// place of a slow sweep across a row, say. A drag that ends where it began
// drops nothing.

import CoreGraphics
import Foundation

func fail(_ message: String, code: Int32 = 2) -> Never {
  FileHandle.standardError.write("\(message)\n".data(using: .utf8)!)
  exit(code)
}

var arguments = Array(CommandLine.arguments.dropFirst())
/// Where each point's screenshot goes, and the screen rectangle it shows.
var shots: (directory: String, rect: String)?
if let first = arguments.first, first.hasPrefix("shots:") {
  let parts = first.dropFirst("shots:".count).split(separator: ":", maxSplits: 1)
  let rect = parts.count == 2 ? parts[1].split(separator: ",").compactMap { Double($0) } : []
  guard parts.count == 2, !parts[0].isEmpty, rect.count == 4 else {
    fail("drag: shots needs <dir>:<x,y,w,h>, got \(first)")
  }
  shots = (String(parts[0]), rect.map { String(Int($0.rounded())) }.joined(separator: ","))
  arguments.removeFirst()
}
let numbers = arguments.compactMap { Double($0) }
guard numbers.count == arguments.count, numbers.count >= 4 else {
  fail("usage: drag [shots:<dir>:<x,y,w,h>] <x1> <y1> <x2> <y2> [<x3> <y3>]... [<hold seconds>]")
}
// Checked before the button goes down: a screenshot's name is made of them.
guard numbers.allSatisfy({ $0.isFinite && abs($0) < 100_000 }) else {
  fail("drag: a number is out of range")
}
guard CGPreflightPostEventAccess() else {
  fail("drag: this shell may not post events (Privacy & Security > Accessibility)", code: 1)
}
if let shots {
  do {
    try FileManager.default.createDirectory(atPath: shots.directory, withIntermediateDirectories: true)
  } catch {
    fail("drag: can't make \(shots.directory): \(error)")
  }
}
let hold = numbers.count % 2 == 1 ? max(numbers[numbers.count - 1], 0) : 0.3
let points = stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }

func post(_ type: CGEventType, _ point: CGPoint) {
  CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
    .post(tap: .cghidEventTap)
}

/// Captures the drag as it stands at `point`, the `index`th of the path. A
/// failed capture is reported once the button is up, so the drag still ends.
var failedShots: [String] = []
func shoot(_ index: Int, _ point: CGPoint) {
  guard let shots else { return }
  // Time for the app to draw the feedback for this place.
  usleep(250_000)
  let name = String(format: "p%02d-%d-%d.png", index, Int(point.x.rounded()), Int(point.y.rounded()))
  let path = (shots.directory as NSString).appendingPathComponent(name)
  // An earlier run's file of the same name would pass for this capture.
  try? FileManager.default.removeItem(atPath: path)
  guard !FileManager.default.fileExists(atPath: path) else {
    failedShots.append(name)
    return
  }
  let capture = Process()
  capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
  capture.arguments = ["-x", "-R", shots.rect, path]
  do {
    try capture.run()
  } catch {
    failedShots.append(name)
    return
  }
  // The button is down, so a capture that hangs mustn't hold it: give up on
  // it after 5 s and carry on to the release.
  let deadline = Date().addingTimeInterval(5)
  while capture.isRunning && Date() < deadline {
    usleep(20_000)
  }
  guard !capture.isRunning else {
    capture.terminate()
    failedShots.append(name)
    return
  }
  // screencapture exits 0 when it can't write the file.
  if capture.terminationStatus != 0 || !FileManager.default.fileExists(atPath: path) {
    failedShots.append(name)
  }
}

post(.mouseMoved, points[0])
usleep(200_000)
post(.leftMouseDown, points[0])
usleep(300_000)
let steps = 30
for (index, (from, to)) in zip(points, points.dropFirst()).enumerated() {
  for step in 1...steps {
    let t = Double(step) / Double(steps)
    post(.leftMouseDragged, CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t))
    usleep(16_000)
  }
  shoot(index + 1, to)
}
usleep(useconds_t(hold * 1_000_000))
post(.leftMouseUp, points[points.count - 1])
if !failedShots.isEmpty {
  fail("drag: screencapture didn't write \(failedShots.joined(separator: ", "))", code: 1)
}
