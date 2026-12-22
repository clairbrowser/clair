// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

// reveal <x,y,w,h> [--trials <n>] [--stay <ms>] [--trace] [@]<ms>:<dx> [[@]<ms>:<dx>]...
//
// Times how long a hidden sidebar takes to show once the pointer arrives at
// the window's leading edge, in Clair or another app. <x,y,w,h> is the window's frame
// in screen points, as `windows` prints it; the window must be key and at
// least 620 points wide, with its sidebar hidden and a still page.
//
// Each trial rests the pointer on the page, then makes the moves given, real
// ones: each <dx> is in points from the window's leading edge (negative is
// beside the window), <ms> after the move before it. The last move is the
// arrival, time 0, or the one marked with @, such as the move that crosses
// the edge in a path that goes on beside the window. The window's leading 320
// points are captured meanwhile, on the same clock, and the first frame that
// differs from the page at rest is the sidebar's first. With `--stay`, the
// pointer goes back to the page that long after the arrival, so the shortest
// stay that still reveals is when the app decides, with no drawing in it, and
// the first frame in which the sidebar goes back is timed from that return.
// `--trace` prints how far the sidebar has come in each frame, for the
// slide's curve.
//
// Frames come at the display's rate, so a single time is up to a frame late;
// the trials start at random moments, and the summary gives their median.
// Leave the pointer alone while it runs: a trial whose pointer isn't where
// the tool left it is dropped. The shell needs permission to post events and
// to record the screen.

import CoreGraphics
import CoreMedia
import Foundation
import ScreenCaptureKit

func fail(_ message: String, _ code: Int32 = 1) -> Never {
  FileHandle.standardError.write("reveal: \(message)\n".data(using: .utf8)!)
  exit(code)
}
let usage = "usage: reveal <x,y,w,h> [--trials <n>] [--stay <ms>] [--trace] [@]<ms>:<dx> [[@]<ms>:<dx>]..."

var arguments = Array(CommandLine.arguments.dropFirst())
guard !arguments.isEmpty else { fail(usage, 2) }
let numbers = arguments.removeFirst().split(separator: ",").compactMap { Double($0) }
guard numbers.count == 4 else { fail(usage, 2) }
guard numbers[2] >= 620 else { fail("the window must be at least 620 points wide, so the pointer can rest clear of the sidebar", 2) }
let window = CGRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3])
var trials = 10
var stay: Double?
var traces = false
var moves: [(wait: Double, dx: Double)] = []
var marked: Int?
while !arguments.isEmpty {
  let argument = arguments.removeFirst()
  switch argument {
  case "--trace": traces = true
  case "--trials", "--stay":
    guard !arguments.isEmpty, let value = Double(arguments.removeFirst()), value >= 0, value <= 10_000 else {
      fail(usage, 2)
    }
    if argument == "--trials" { trials = Int(value) } else { stay = value }
  default:
    if argument.hasPrefix("@") { marked = moves.count }
    let fields = argument.drop { $0 == "@" }.split(separator: ":")
    let parts = fields.compactMap { Double($0) }
    guard fields.count == 2, parts.count == 2, parts[0] >= 0, parts[0] <= 10_000 else { fail(usage, 2) }
    moves.append((parts[0], parts[1]))
  }
}
guard !moves.isEmpty, trials > 0 else { fail(usage, 2) }
if let stay, let marked, moves[(marked + 1)...].reduce(0, { $0 + $1.wait }) > stay {
  fail("--stay ends before the moves after the one marked with @", 2)
}
guard CGPreflightPostEventAccess() else { fail("this shell may not post events (Privacy & Security > Accessibility)") }

/// Now, in milliseconds of the clock the frames' display times are in.
func now() -> Double { CMTimeGetSeconds(CMClockGetTime(CMClockGetHostTimeClock())) * 1000 }
func sleepUntil(_ time: Double) {
  // The last 2 ms are spun: a sleep wakes late by about that much.
  while time - now() > 2 { usleep(UInt32((time - now() - 2) * 1000)) }
  while now() < time {}
}

/// Keeps each frame's middle row band, as bytes, with its display time.
final class Recorder: NSObject, SCStreamOutput, @unchecked Sendable {
  struct Frame { var time: Double, columns: [[UInt8]] }
  private let lock = NSLock()
  private var kept: [Frame] = []
  func take() -> [Frame] { lock.withLock { defer { kept = [] }; return kept } }
  var last: Frame? { lock.withLock { kept.last } }

  func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
    guard
      let info = (CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
        as? [[SCStreamFrameInfo: Any]])?.first,
      let status = info[.status] as? Int, status == SCFrameStatus.complete.rawValue,
      let display = info[.displayTime] as? UInt64, let pixels = buffer.imageBuffer
    else { return }
    CVPixelBufferLockBaseAddress(pixels, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pixels, .readOnly) }
    let base = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
    let stride = CVPixelBufferGetBytesPerRow(pixels)
    let (width, height) = (CVPixelBufferGetWidth(pixels), CVPixelBufferGetHeight(pixels))
    let columns = (0..<width).map { x in
      Swift.stride(from: 0, to: height, by: 8).flatMap { y in (0..<3).map { base[y * stride + x * 4 + $0] } }
    }
    let time = CMTimeGetSeconds(CMClockMakeHostTimeFromSystemUnits(display)) * 1000
    lock.withLock { kept.append(Frame(time: time, columns: columns)) }
  }
}

/// How many leading points differ from `rest`, up to the last column that
/// does: about where the sidebar's trailing edge is.
func extent(_ frame: Recorder.Frame, from rest: Recorder.Frame) -> Int {
  for x in frame.columns.indices.reversed() {
    let changed = zip(frame.columns[x], rest.columns[x]).count { abs(Int($0) - Int($1)) > 6 }
    if changed * 10 > frame.columns[x].count { return x + 1 }
  }
  return 0
}

let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
let middle = CGPoint(x: window.midX, y: window.midY)
/// Where the pointer rests on the page: a revealed sidebar, 500 points wide
/// at most and 5 in from the edge, stays up to 75 points past itself, so
/// further out than that, which the middle of a narrow window isn't.
let resting = CGPoint(x: max(window.midX, window.minX + 600), y: window.midY)
guard let display = content.displays.first(where: { $0.frame.contains(middle) }) else { fail("no display holds the window") }
let configuration = SCStreamConfiguration()
let strip = CGRect(x: window.minX, y: window.minY + window.height * 0.25, width: 320, height: window.height * 0.5)
configuration.sourceRect = strip.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
configuration.width = Int(strip.width)
configuration.height = Int(strip.height)
configuration.pixelFormat = kCVPixelFormatType_32BGRA
configuration.showsCursor = false
configuration.minimumFrameInterval = .zero
configuration.queueDepth = 8
let recorder = Recorder()
let stream = SCStream(
  filter: SCContentFilter(display: display, excludingWindows: []), configuration: configuration, delegate: nil)
try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: DispatchQueue(label: "frames"))
// Top-level code would take the synchronous forms, which hide a failure.
func start(_ stream: SCStream) async throws { try await stream.startCapture() }
func stop(_ stream: SCStream) async throws { try await stream.stopCapture() }
try await start(stream)

@discardableResult
func move(_ point: CGPoint) -> Double {
  let time = now()
  CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?
    .post(tap: .cghidEventTap)
  return time
}
func pointerIs(at point: CGPoint) -> Bool {
  guard let found = CGEvent(source: nil)?.location else { return false }
  return abs(found.x - point.x) < 2 && abs(found.y - point.y) < 2
}

var found: [Double] = []
var hidden: [Double] = []
var missed = 0
var rest: Recorder.Frame?
for trial in 1...trials {
  // To the page by way of the sidebar, as a hand goes, since one revealed
  // hides once the pointer has been over it and left; then at rest there,
  // long enough for it to hide.
  for dx in [20, 60, 100] {
    move(CGPoint(x: window.minX + Double(dx), y: resting.y))
    usleep(30_000)
  }
  move(resting)
  usleep(1_100_000 + UInt32.random(in: 0..<50_000))
  if let frame = recorder.take().last { rest = frame }
  guard let rest else { fail("no frame arrived: may this shell record the screen?") }
  var dropped = !pointerIs(at: resting)
  var arrival = now()
  var last = arrival
  var left: Double?
  var place = resting
  for (index, step) in moves.enumerated() {
    sleepUntil(last + (index == 0 ? 0 : step.wait))
    place = CGPoint(x: window.minX + step.dx, y: window.midY)
    last = move(place)
    if index == marked ?? moves.count - 1 { arrival = last }
  }
  if let stay {
    sleepUntil(arrival + stay)
    dropped = dropped || !pointerIs(at: place)
    left = move(resting) - arrival
    place = resting
  }
  usleep(900_000)
  dropped = dropped || !pointerIs(at: place)
  let frames = recorder.take().map { (time: $0.time - arrival, extent: extent($0, from: rest)) }
  if dropped {
    print("trial \(trial): dropped, the pointer was moved")
    continue
  }
  let first = frames.first { $0.extent > 0 }
  if let first { found.append(first.time) } else { missed += 1 }
  print("trial \(trial): " + (first.map { String(format: "%.0f ms", $0.time) } ?? "not revealed"))
  if let left, let full = frames.map(\.extent).max(), full > 0,
    let back = frames.first(where: { $0.time > left && $0.extent < full * 95 / 100 })
  {
    hidden.append(back.time - left)
  }
  if traces {
    print("  " + frames.filter { $0.time > 0 }.map { String(format: "%.0f:%d", $0.time, $0.extent) }.joined(separator: " "))
  }
}
move(resting)
try await stop(stream)
let sorted = found.sorted()
print(
  "revealed \(found.count) of \(found.count + missed)"
    + (sorted.isEmpty
      ? "" : String(format: ", first frame %.0f ms (median; %.0f to %.0f)", sorted[sorted.count / 2], sorted[0], sorted.last!)))
if !hidden.isEmpty {
  hidden.sort()
  print(String(format: "hides from %.0f ms after leaving (median; %.0f to %.0f)", hidden[hidden.count / 2], hidden[0], hidden.last!))
}
