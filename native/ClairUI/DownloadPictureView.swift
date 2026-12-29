// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// What stands at a downloads list's row's leading end: the file's picture, cut to
/// a square with round corners, a running download's progress in a badge, or a
/// warning.
final class DownloadPictureView: NSView {
  enum Content: Equatable {
    case image(NSImage, opacity: CGFloat)
    case progress(Double)
    case warning
    case none
  }

  var content = Content.none {
    didSet { if content != oldValue { needsDisplay = true } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  override var intrinsicContentSize: NSSize {
    NSSize(width: Metrics.DownloadsList.pictureSize, height: Metrics.DownloadsList.pictureSize)
  }

  override func draw(_ dirtyRect: NSRect) {
    switch content {
    case .image(let image, let opacity): draw(image, opacity: opacity)
    case .progress(let progress): drawBadge(progress)
    case .warning: draw(symbol: "exclamationmark.triangle.fill", size: 20, weight: .regular, color: .systemOrange)
    case .none: break
    }
  }

  /// The image fills the square, and what's past it is cut off.
  private func draw(_ image: NSImage, opacity: CGFloat) {
    guard image.size.width > 0, image.size.height > 0, let context = NSGraphicsContext.current?.cgContext else { return }
    let scale = max(bounds.width / image.size.width, bounds.height / image.size.height)
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    let rect = CGRect(
      x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    context.saveGState()
    context.addPath(.continuousRoundedRect(bounds, cornerRadius: Metrics.DownloadsList.pictureCornerRadius))
    context.clip()
    image.draw(
      in: rect, from: .zero, operation: .sourceOver, fraction: opacity, respectFlipped: true,
      hints: [.interpolation: NSImageInterpolation.high.rawValue])
    context.restoreGState()
  }

  /// A pale disc under a ring, faint but for the part downloaded, and an arrow.
  private func drawBadge(_ progress: Double) {
    typealias M = Metrics.DownloadsList
    let disc = CGRect(
      x: bounds.midX - M.badgeSize / 2, y: bounds.midY - M.badgeSize / 2, width: M.badgeSize, height: M.badgeSize)
    DownloadsInk.badgeColor.setFill()
    NSBezierPath(ovalIn: disc).fill()
    let track = NSBezierPath(ovalIn: disc.insetBy(dx: M.badgeRingWidth / 2, dy: M.badgeRingWidth / 2))
    track.lineWidth = M.badgeRingWidth
    DownloadsInk.badgeTrackColor.setStroke()
    track.stroke()
    if progress > 0 {
      // From the top, clockwise: the view is flipped.
      let ring = NSBezierPath()
      ring.appendArc(
        withCenter: CGPoint(x: disc.midX, y: disc.midY), radius: (M.badgeSize - M.badgeRingWidth) / 2, startAngle: -90,
        endAngle: -90 + 360 * progress, clockwise: false)
      ring.lineWidth = M.badgeRingWidth
      ring.lineCapStyle = .round
      NSColor.controlAccentColor.setStroke()
      ring.stroke()
    }
    draw(symbol: "arrow.down", size: 11, weight: .bold, color: .controlAccentColor)
  }

  private func draw(symbol: String, size: CGFloat, weight: NSFont.Weight, color: NSColor) {
    guard
      let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: size, weight: weight)),
      let context = NSGraphicsContext.current?.cgContext
    else { return }
    let scale = window?.backingScaleFactor ?? 2
    SymbolDrawing.draw(
      image, color: color, in: SymbolDrawing.rect(of: image, centredIn: bounds, scale: scale), scale: scale,
      context: context)
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

/// The pictures of downloaded files: Quick Look's thumbnail, or the file's icon
/// until that's made and for a file it can't picture. It keeps the last ones, so
/// a list that opens again shows them at once.
final class DownloadThumbnails {
  static let shared = DownloadThumbnails()
  /// More than the list's rows, as different windows' lists show the same ones.
  private static let limit = 16

  /// A file as it was when it was pictured.
  private struct Key: Equatable {
    let url: URL
    let modified: Date?
  }

  private var kept: [(key: Key, image: NSImage)] = []

  /// The file's picture as far as it's known; `then` gets the thumbnail once it's
  /// made, if that isn't it already.
  func picture(of url: URL, scale: CGFloat, then: @escaping (NSImage) -> Void) -> NSImage {
    let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    let key = Key(url: url, modified: modified)
    if let known = kept.first(where: { $0.key == key }) { return known.image }
    let side = Metrics.DownloadsList.pictureSize
    let request = QLThumbnailGenerator.Request(
      fileAt: url, size: CGSize(width: side, height: side), scale: scale, representationTypes: .thumbnail)
    Task { [weak self] in
      guard let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
      else { return }
      self?.keep(image, for: key)
      then(image)
    }
    return NSWorkspace.shared.icon(forFile: url.path)
  }

  private func keep(_ image: NSImage, for key: Key) {
    kept.removeAll { $0.key.url == key.url }
    kept.append((key, image))
    if kept.count > Self.limit { kept.removeFirst() }
  }

  /// The picture of a file that's gone: its type's.
  static func typeIcon(ofFileNamed name: String) -> NSImage {
    let type = UTType(filenameExtension: (name as NSString).pathExtension) ?? .data
    return NSWorkspace.shared.icon(for: type)
  }
}
