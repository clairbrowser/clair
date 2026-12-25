// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

// keys <step>...
//
// Posts real key events, with Ctrl and Shift held across steps, which
// XCUITest's typeKey can't do: it lets go of its modifiers after each key.
// For Ctrl+Tab's switcher. The steps run in order:
//
//   ctrldown, ctrlup     press or release Control
//   shiftdown, shiftup   press or release Shift
//   cmddown, cmdup       press or release Command
//   tab, esc, return     press and release Tab, Esc or Return, with what's held
//   delete               press and release Delete (Backspace), with what's held
//   space                press and release Space, with what's held, as Ctrl+Space,
//                        which selects the previous input source
//   letters:<a-z>        press and release each letter's key, such as
//                        letters:kana, which an input method takes as it
//                        would typing, where XCUITest's typeText skips it
//   escdown, escup       press or release Esc, to hold it across steps, such
//                        as escdown sleep:2 escup for a press and hold
//   sleep:<seconds>      wait, such as sleep:0.5
//   shot:<png>:<x,y,w,h> capture a screen rectangle in points to <png>
//   gone:<pid>           wait until that process shows fewer normal windows
//                        than when the last key went down, and print the
//                        milliseconds since then, such as cmddown shiftdown
//                        letters:w gone:123 to time a window's close, its
//                        fade included
//
// For example: keys ctrldown tab sleep:0.5 shot:build/probe/s.png:0,0,963,1006 ctrlup
//
// A step that holds a key and no step that lets it go leaves it held: the
// tool releases Control, Shift, Command and Esc at the end. Like `drag` and `mouse`, the
// shell needs permission to post events (Privacy & Security > Accessibility).
// Bring the app forward first (`probe.sh send activate`): the keys go to
// whatever app is active.

import CoreGraphics
import Foundation

let controlKey: CGKeyCode = 59
let shiftKey: CGKeyCode = 56
let commandKey: CGKeyCode = 55
let tabKey: CGKeyCode = 48
let escapeKey: CGKeyCode = 53
let returnKey: CGKeyCode = 36
let deleteKey: CGKeyCode = 51
let spaceKey: CGKeyCode = 49
/// The U.S. layout's key codes for a to z.
let letterKeys: [Character: CGKeyCode] = [
  "a": 0, "b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5, "h": 4, "i": 34, "j": 38, "k": 40, "l": 37, "m": 46,
  "n": 45, "o": 31, "p": 35, "q": 12, "r": 15, "s": 1, "t": 17, "u": 32, "v": 9, "w": 13, "x": 7, "y": 16, "z": 6,
]

func fail(_ message: String, status: Int32 = 2) -> Never {
  FileHandle.standardError.write("keys: \(message)\n".data(using: .utf8)!)
  exit(status)
}

let steps = Array(CommandLine.arguments.dropFirst())
guard !steps.isEmpty else {
  fail(
    "usage: keys ctrldown|ctrlup|shiftdown|shiftup|cmddown|cmdup|tab|esc|return|delete|space|escdown|escup|letters:<a-z>|sleep:<s>"
      + "|shot:<png>:<x,y,w,h>|gone:<pid>...")
}
guard CGPreflightPostEventAccess() else {
  fail("this shell may not post events (Privacy & Security > Accessibility)", status: 1)
}

// Every step is checked before any key goes, so a wrong one leaves nothing
// held.
func isValid(_ step: String) -> Bool {
  if ["ctrldown", "ctrlup", "shiftdown", "shiftup", "cmddown", "cmdup", "tab", "esc", "return", "delete", "space", "escdown", "escup"].contains(step) {
    return true
  }
  if step.hasPrefix("letters:") {
    let letters = step.dropFirst("letters:".count)
    return !letters.isEmpty && letters.allSatisfy { letterKeys[$0] != nil }
  }
  if step.hasPrefix("sleep:") { return Double(step.dropFirst("sleep:".count)).map { $0 >= 0 } ?? false }
  if step.hasPrefix("gone:") { return Int32(step.dropFirst("gone:".count)).map { $0 > 0 } ?? false }
  if step.hasPrefix("shot:") {
    let parts = step.dropFirst("shot:".count).split(separator: ":", maxSplits: 1)
    return parts.count == 2 && !parts[0].isEmpty && parts[1].split(separator: ",").compactMap { Double($0) }.count == 4
  }
  return false
}
if let wrong = steps.first(where: { !isValid($0) }) {
  fail("unknown step \(wrong)")
}

var held: CGEventFlags = []
var escapeHeld = false
/// When the last key that isn't a modifier went down, and the windows each
/// process that a gone step names showed then.
var lastKeyDown = DispatchTime.now()
var windowsAtKeyDown: [Int32: Int] = [:]
let watched = steps.compactMap { $0.hasPrefix("gone:") ? Int32($0.dropFirst("gone:".count)) : nil }

/// The process's normal windows on screen, a fading one included, and not a
/// tooltip or another small panel.
func shownWindows(_ pid: Int32) -> Int {
  let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
  return list.filter { window in
    let bounds = window[kCGWindowBounds as String] as? [String: Double] ?? [:]
    return (window[kCGWindowOwnerPID as String] as? Int32) == pid
      && (window[kCGWindowLayer as String] as? Int) == 0
      && (window[kCGWindowAlpha as String] as? Double ?? 0) > 0
      && (bounds["Width"] ?? 0) >= 200 && (bounds["Height"] ?? 0) >= 200
  }.count
}
let source = CGEventSource(stateID: .hidSystemState)

func post(_ key: CGKeyCode, down: Bool) {
  let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down)
  event?.flags = held
  event?.post(tap: .cghidEventTap)
  usleep(15_000)
}

func modifier(_ key: CGKeyCode, _ flag: CGEventFlags, down: Bool) {
  if down { held.insert(flag) } else { held.remove(flag) }
  post(key, down: down)
}

/// Lets go of what's held, so a failure leaves no key down.
func releaseHeld() {
  if escapeHeld { holdEscape(false) }
  if held.contains(.maskShift) { modifier(shiftKey, .maskShift, down: false) }
  if held.contains(.maskCommand) { modifier(commandKey, .maskCommand, down: false) }
  if held.contains(.maskControl) { modifier(controlKey, .maskControl, down: false) }
}

func releaseAndFail(_ message: String) -> Never {
  releaseHeld()
  fail(message, status: 1)
}

func holdEscape(_ down: Bool) {
  escapeHeld = down
  post(escapeKey, down: down)
}

func press(_ key: CGKeyCode) {
  for pid in watched { windowsAtKeyDown[pid] = shownWindows(pid) }
  lastKeyDown = DispatchTime.now()
  post(key, down: true)
  usleep(30_000)
  post(key, down: false)
}

/// screencapture's rectangle, from "x,y,w,h" in points.
func shoot(_ argument: Substring) {
  let parts = argument.split(separator: ":", maxSplits: 1)
  let numbers = parts.count == 2 ? parts[1].split(separator: ",").compactMap { Double($0) } : []
  guard parts.count == 2, !parts[0].isEmpty, numbers.count == 4 else {
    releaseAndFail("shot needs <png>:<x,y,w,h>, got \(argument)")
  }
  let rect = numbers.map { String(Int($0.rounded())) }.joined(separator: ",")
  let capture = Process()
  capture.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
  capture.arguments = ["-x", "-R", rect, String(parts[0])]
  do {
    try capture.run()
    capture.waitUntilExit()
  } catch {
    releaseAndFail("screencapture didn't run: \(error)")
  }
  // screencapture exits 0 when it can't write the file.
  guard capture.terminationStatus == 0, FileManager.default.fileExists(atPath: String(parts[0])) else {
    releaseAndFail("screencapture didn't write \(parts[0])")
  }
}

/// Waits until the process shows fewer windows than at the last key down,
/// and prints how long that took.
func waitUntilGone(_ pid: Int32) {
  let before = windowsAtKeyDown[pid] ?? shownWindows(pid)
  guard before > 0 else { releaseAndFail("process \(pid) showed no window to wait for") }
  let deadline = DispatchTime.now() + .seconds(10)
  while DispatchTime.now() < deadline {
    if shownWindows(pid) < before {
      let elapsed = DispatchTime.now().uptimeNanoseconds - lastKeyDown.uptimeNanoseconds
      print("gone after \(elapsed / 1_000_000) ms")
      return
    }
    usleep(2_000)
  }
  releaseAndFail("process \(pid) still showed \(before) windows after 10 s")
}

for step in steps {
  switch step {
  case "ctrldown": modifier(controlKey, .maskControl, down: true)
  case "ctrlup": modifier(controlKey, .maskControl, down: false)
  case "shiftdown": modifier(shiftKey, .maskShift, down: true)
  case "shiftup": modifier(shiftKey, .maskShift, down: false)
  case "cmddown": modifier(commandKey, .maskCommand, down: true)
  case "cmdup": modifier(commandKey, .maskCommand, down: false)
  case "tab": press(tabKey)
  case "esc": press(escapeKey)
  case "return": press(returnKey)
  case "delete": press(deleteKey)
  case "space": press(spaceKey)
  case "escdown": holdEscape(true)
  case "escup": holdEscape(false)
  default:
    if step.hasPrefix("sleep:"), let seconds = Double(step.dropFirst("sleep:".count)), seconds >= 0 {
      usleep(useconds_t(seconds * 1_000_000))
    } else if step.hasPrefix("letters:") {
      for letter in step.dropFirst("letters:".count) {
        if let key = letterKeys[letter] { press(key) }
      }
    } else if step.hasPrefix("gone:"), let pid = Int32(step.dropFirst("gone:".count)) {
      waitUntilGone(pid)
    } else if step.hasPrefix("shot:") {
      shoot(step.dropFirst("shot:".count))
    } else {
      fail("unknown step \(step)")
    }
  }
}

// Nothing stays held once the tool is done.
releaseHeld()
