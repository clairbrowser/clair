// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

// mouse move <x> <y>
// mouse click <x> <y> [<modifier>]...
// mouse doubleclick <x> <y>
// mouse middleclick <x> <y>
// mouse rightclick <x> <y> [<modifier>]...
// mouse path <ms> <x> <y> [<x> <y>]...
// mouse scroll <x> <y> <dx> <dy>
// mouse swipe <x> <y> <dx> <dy> <ms> [<hold ms>]
// mouse where
//
// Moves the real pointer to a point in screen points (as `probe.sh send tree`
// prints frames), and clicks there with `click`, twice with `doubleclick`, or
// with the middle button with `middleclick`, which the probe can't send. For when the probe's own
// `hover` and `click` can't reach: they're relative to the app's first window,
// which is a dialog while one shows, and a SwiftUI hover in a window that isn't
// key (a sidebar row's close button behind a page's alert) didn't appear for
// the probe's hover. Like `drag`, the shell needs permission to post events
// (Privacy & Security > Accessibility). Bring the app forward first
// (`probe.sh send activate`): the click lands on whatever is under the point.
//
// `click` and `rightclick` take modifiers, `cmd`, `shift`, `alt` and `ctrl`,
// held from before the press until after the release: the modifier's own key
// goes down and up around the click, and the click carries its flag, so an
// app that reads either sees it. For a sidebar's Cmd+click and Shift+click,
// in an app the probe's `click … shift` doesn't reach. The keys are let go
// if the tool is interrupted.
//
// `where` prints the pointer's place, as `<x> <y>` in whole screen points. A
// script that drives an app the owner also uses checks it before each step against
// where its last step left the pointer, and stops when the owner has moved
// the mouse: its next click would land on whatever they're doing.
//
// `path` posts one move to each point in turn, <ms> milliseconds apart, and
// prints when it reached each, in milliseconds from the first, so a reveal
// or a hover can be timed against a recording. A point repeated is a move
// that goes nowhere, as a pointer pushed against the screen's edge sends.
// The last point is posted again 150 ms later, unprinted.
//
// `scroll` moves the pointer to the point and scrolls there by <dx> and <dy>
// points, in steps as a wheel sends, for what the probe's `scroll` doesn't
// reach, such as the Space switcher's strip. A positive <dx> shows what is
// before the start, a negative one what is past the end.
//
// `swipe` is `scroll` as two fingers on a trackpad send it, with a start and a
// lift, for a swipe between Spaces: it scrolls by <dx> and <dy> over <ms>
// milliseconds, 60 times a second, and lifts <hold ms> later (0 by default). A
// lift straight after moving is a flick. No momentum follows.

import CoreGraphics
import Foundation

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments == ["where"] {
  guard let location = CGEvent(source: nil)?.location else { exit(1) }
  print("\(Int(location.x.rounded())) \(Int(location.y.rounded()))")
  exit(0)
}
let numbers = arguments.dropFirst().compactMap { Double($0) }
if arguments.first == "path" {
  guard numbers.count == arguments.count - 1, numbers.count >= 3, numbers.count % 2 == 1,
    numbers[0].isFinite, numbers[0] >= 0, numbers[0] * 1000 <= Double(UInt32.max)
  else {
    FileHandle.standardError.write("usage: mouse path <ms> <x> <y> [<x> <y>]...\n".data(using: .utf8)!)
    exit(2)
  }
  guard CGPreflightPostEventAccess() else {
    FileHandle.standardError.write("mouse: this shell may not post events (Privacy & Security > Accessibility)\n".data(using: .utf8)!)
    exit(1)
  }
  let interval = UInt32(numbers[0] * 1000)
  let start = DispatchTime.now().uptimeNanoseconds
  for index in stride(from: 1, to: numbers.count, by: 2) {
    if index > 1 { usleep(interval) }
    let point = CGPoint(x: numbers[index], y: numbers[index + 1])
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
      .post(tap: .cghidEventTap)
    let elapsed = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    print(String(format: "%.0f %g %g", elapsed, point.x, point.y))
  }
  // The last move again, as `move` does: exiting straight after posting it
  // sometimes lost it, leaving the pointer one point short.
  usleep(150_000)
  let last = CGPoint(x: numbers[numbers.count - 2], y: numbers[numbers.count - 1])
  CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: last, mouseButton: .left)?
    .post(tap: .cghidEventTap)
  exit(0)
}
if arguments.first == "scroll" {
  guard numbers.count == 4, arguments.count == 5, numbers.allSatisfy({ $0.isFinite && abs($0) <= 100_000 }) else {
    FileHandle.standardError.write("usage: mouse scroll <x> <y> <dx> <dy>\n".data(using: .utf8)!)
    exit(2)
  }
  guard CGPreflightPostEventAccess() else {
    FileHandle.standardError.write("mouse: this shell may not post events (Privacy & Security > Accessibility)\n".data(using: .utf8)!)
    exit(1)
  }
  let point = CGPoint(x: numbers[0], y: numbers[1])
  for _ in 0..<2 {
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
      .post(tap: .cghidEventTap)
    usleep(150_000)
  }
  // Ten steps, 20 ms apart.
  let steps = 10
  var sent = (dx: 0, dy: 0)
  for step in 1...steps {
    let dx = Int((numbers[2] * Double(step) / Double(steps)).rounded()) - sent.dx
    let dy = Int((numbers[3] * Double(step) / Double(steps)).rounded()) - sent.dy
    sent = (sent.dx + dx, sent.dy + dy)
    CGEvent(
      scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0)?
      .post(tap: .cghidEventTap)
    usleep(20_000)
  }
  exit(0)
}
if arguments.first == "swipe" {
  guard [5, 6].contains(numbers.count), numbers.count == arguments.count - 1,
    numbers.allSatisfy({ $0.isFinite && abs($0) <= 100_000 }), numbers[4] > 0, numbers.count == 5 || numbers[5] >= 0
  else {
    FileHandle.standardError.write("usage: mouse swipe <x> <y> <dx> <dy> <ms> [<hold ms>]\n".data(using: .utf8)!)
    exit(2)
  }
  guard CGPreflightPostEventAccess() else {
    FileHandle.standardError.write("mouse: this shell may not post events (Privacy & Security > Accessibility)\n".data(using: .utf8)!)
    exit(1)
  }
  let point = CGPoint(x: numbers[0], y: numbers[1])
  for _ in 0..<2 {
    CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
      .post(tap: .cghidEventTap)
    usleep(150_000)
  }
  func send(_ phase: CGScrollPhase, _ dx: Int, _ dy: Int) {
    let event = CGEvent(
      scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2, wheel1: Int32(dy), wheel2: Int32(dx), wheel3: 0)
    event?.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
    event?.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue))
    event?.post(tap: .cghidEventTap)
  }
  let steps = max(2, Int((numbers[4] * 60 / 1000).rounded()))
  var sent = (dx: 0, dy: 0)
  for step in 1...steps {
    let dx = Int((numbers[2] * Double(step) / Double(steps)).rounded()) - sent.dx
    let dy = Int((numbers[3] * Double(step) / Double(steps)).rounded()) - sent.dy
    sent = (sent.dx + dx, sent.dy + dy)
    send(step == 1 ? .began : .changed, dx, dy)
    usleep(UInt32(numbers[4] * 1000) / UInt32(steps))
  }
  if numbers.count == 6 { usleep(UInt32(numbers[5] * 1000)) }
  send(.ended, 0, 0)
  // Exiting straight after posting an event sometimes lost it.
  usleep(150_000)
  exit(0)
}
/// A modifier's name, its flag and its left key's code.
let modifierKeys: [String: (flag: CGEventFlags, key: CGKeyCode)] = [
  "cmd": (.maskCommand, 55), "shift": (.maskShift, 56), "alt": (.maskAlternate, 58), "ctrl": (.maskControl, 59),
]
let takesModifiers = ["click", "rightclick"].contains(arguments.first ?? "")
let modifierNames = takesModifiers ? Array(arguments.dropFirst(3)) : []
guard arguments.count >= 3, arguments.count == 3 + modifierNames.count,
  ["move", "click", "doubleclick", "middleclick", "rightclick"].contains(arguments[0]),
  Double(arguments[1]) != nil, Double(arguments[2]) != nil,
  modifierNames.allSatisfy({ modifierKeys[$0] != nil }), Set(modifierNames).count == modifierNames.count
else {
  FileHandle.standardError.write(
    "usage: mouse move|doubleclick|middleclick <x> <y>\n       mouse click|rightclick <x> <y> [cmd|shift|alt|ctrl]...\n"
      .data(using: .utf8)!)
  exit(2)
}
guard CGPreflightPostEventAccess() else {
  FileHandle.standardError.write("mouse: this shell may not post events (Privacy & Security > Accessibility)\n".data(using: .utf8)!)
  exit(1)
}
let point = CGPoint(x: numbers[0], y: numbers[1])
let modifiers = modifierNames.compactMap { modifierKeys[$0] }
let heldFlags = modifiers.reduce(CGEventFlags()) { $0.union($1.flag) }

func post(_ type: CGEventType, clickCount: Int64 = 1, button: CGMouseButton = .left, flags: CGEventFlags = []) {
  let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
  event?.setIntegerValueField(.mouseEventClickState, value: clickCount)
  if !flags.isEmpty { event?.flags = flags }
  event?.post(tap: .cghidEventTap)
}

/// Presses or lets go of the modifiers' keys, each event with the flags held
/// after it.
func setModifiers(down: Bool) {
  var flags: CGEventFlags = down ? [] : heldFlags
  for modifier in down ? modifiers : modifiers.reversed() {
    if down { flags.insert(modifier.flag) } else { flags.remove(modifier.flag) }
    let event = CGEvent(keyboardEventSource: nil, virtualKey: modifier.key, keyDown: down)
    event?.flags = flags
    event?.post(tap: .cghidEventTap)
    usleep(30_000)
  }
}
// A modifier left down would stay down for the owner's own typing.
signal(SIGINT) { _ in
  for key in [CGKeyCode(55), 56, 58, 59] {
    CGEvent(keyboardEventSource: nil, virtualKey: key, keyDown: false)?.post(tap: .cghidEventTap)
  }
  _exit(130)
}

// Two moves, so a view's hover sees the pointer arrive.
post(.mouseMoved)
usleep(150_000)
post(.mouseMoved)
if arguments[0] == "middleclick" {
  usleep(300_000)
  post(.otherMouseDown, button: .center)
  usleep(60_000)
  post(.otherMouseUp, button: .center)
} else if arguments[0] == "rightclick" {
  usleep(300_000)
  setModifiers(down: true)
  post(.rightMouseDown, button: .right, flags: heldFlags)
  usleep(60_000)
  post(.rightMouseUp, button: .right, flags: heldFlags)
  usleep(60_000)
  setModifiers(down: false)
} else if arguments[0] == "click" && !modifiers.isEmpty {
  usleep(300_000)
  setModifiers(down: true)
  post(.leftMouseDown, flags: heldFlags)
  usleep(60_000)
  post(.leftMouseUp, flags: heldFlags)
  usleep(60_000)
  setModifiers(down: false)
} else if arguments[0] != "move" {
  usleep(300_000)
  // A double-click's second press and release carry a click count of 2.
  for count in Int64(1)...(arguments[0] == "doubleclick" ? 2 : 1) {
    post(.leftMouseDown, clickCount: count)
    usleep(60_000)
    post(.leftMouseUp, clickCount: count)
    usleep(60_000)
  }
}
