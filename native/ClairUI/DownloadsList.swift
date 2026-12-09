// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// What the downloads list says about a download, and what its row offers.
enum DownloadsLogic {
  /// The list shows the newest downloads, at most this many.
  static let maximumRows = 8

  /// What a row offers at its trailing end.
  enum Control: Equatable {
    /// Keep and Delete, for a file Clair warns about.
    case decision
    case cancel
    case retry
    case showInFinder
    case none
  }

  static func control(for download: any ClairDownload) -> Control {
    if download.needsDecision { return .decision }
    switch download.state {
    case .inProgress, .paused: return .cancel
    case .interrupted where download.canResume: return .retry
    case .complete: return .showInFinder
    default: return .none
    }
  }

  /// Whether the row shows a progress bar: while it downloads a file whose
  /// size it knows.
  static func showsProgress(_ download: any ClairDownload) -> Bool {
    download.state == .inProgress && download.totalBytes > 0
  }

  /// The line under the file's name.
  static func status(for download: any ClairDownload) -> String {
    switch download.state {
    case .inProgress:
      if download.totalBytes > 0 {
        let format = ByteCountFormatter()
        let received = format.string(fromByteCount: download.receivedBytes)
        let total = format.string(fromByteCount: download.totalBytes)
        return String(
          localized: "\(received) of \(total)", bundle: #bundle,
          comment: """
            Status of a download in the sidebar's downloads popover. The placeholders are the amount downloaded \
            and the file's size, such as 1.2 MB and 4.5 MB.
            """)
      }
      return String(
        localized: "Downloading…", bundle: #bundle,
        comment: "Status of a download in the sidebar's downloads popover while its size isn't known yet.")
    case .paused:
      return String(
        localized: "Paused", bundle: #bundle,
        comment: "Status of a paused download in the sidebar's downloads popover.")
    case .complete: return ByteCountFormatter.string(fromByteCount: download.totalBytes, countStyle: .file)
    case .cancelled:
      return String(
        localized: "Cancelled", bundle: #bundle,
        comment: "Status of a cancelled download in the sidebar's downloads popover.")
    case .interrupted:
      return String(
        localized: "Failed", bundle: #bundle,
        comment: "Status of a failed download in the sidebar's downloads popover.")
    @unknown default: return ""
    }
  }
}

/// Recent downloads, with their actions, in the popover that hangs from the
/// sidebar's downloads button (migrate-window-to-appkit D5): system controls
/// in stack views, whose sizes differ between macOS versions, so the height
/// follows the downloads as Auto Layout gives it, in the popover's own
/// window. A new one each time it opens.
final class DownloadsListViewController: NSViewController {
  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    let view = DownloadsListView(model: model, actions: actions)
    // Before the popover reads it, which is before the view's first
    // observation: a size set later shows as a jump.
    view.update()
    view.frame = CGRect(origin: .zero, size: view.contentSize)
    preferredContentSize = view.contentSize
    view.onSizeChange = { [weak self] size in
      guard let self, self.preferredContentSize != size else { return }
      self.preferredContentSize = size
    }
    self.view = view
  }

  /// With Full Keyboard Access, the first control has the keyboard, so Tab
  /// starts from it: the window gives it as it becomes key, or the view
  /// takes it as it appears.
  override func viewWillAppear() {
    super.viewWillAppear()
    (view as? DownloadsListView)?.focusFirstControl(initially: true)
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    (view as? DownloadsListView)?.focusFirstControl(initially: false)
  }
}

/// The list: the rows, or a line saying there are none, a line, and "Show
/// All Downloads", 12 pt in from each side of a content 240 pt wide, or
/// wider when a translation of "Show All Downloads" needs more.
final class DownloadsListView: NSView {
  static let minimumWidth: CGFloat = 240
  static let padding: CGFloat = 12
  static let spacing: CGFloat = 8

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let stack = NSStackView()
  private let empty = StackLabel(
    String(
      localized: "No recent downloads", bundle: #bundle,
      comment: "Shown in the popover of the sidebar's downloads button while there are no downloads."),
    font: .systemFont(ofSize: NSFont.systemFontSize), color: .secondaryLabelColor)
  private let divider = SeparatorLine()
  let showAll = LinkButtonView(
    String(
      localized: "Show All Downloads", bundle: #bundle,
      comment: "Button at the bottom of the sidebar's downloads popover. Opens the downloads page."))
  private(set) var rows: [DownloadRowView] = []
  private lazy var observation = ViewObservation(self) { [weak self] in self?.update() }

  /// Runs when the content's height changes, for the popover.
  var onSizeChange: (CGSize) -> Void = { _ in }
  private(set) var contentSize = CGSize(width: DownloadsListView.minimumWidth, height: 0)

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: NSRect(x: 0, y: 0, width: Self.minimumWidth, height: 0))
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.spacing = Self.spacing
    stack.translatesAutoresizingMaskIntoConstraints = false
    // As tall as what it holds.
    stack.setHuggingPriority(.defaultHigh, for: .vertical)
    addSubview(stack)
    // Not to the bottom: the popover resizes the view over several frames,
    // and a required bottom would fight it.
    NSLayoutConstraint.activate([
      stack.topAnchor.constraint(equalTo: topAnchor, constant: Self.padding),
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
    ])
    divider.translatesAutoresizingMaskIntoConstraints = false
    divider.heightAnchor.constraint(equalToConstant: 1).isActive = true
    showAll.onClick = { [weak self] in self?.actions?.openDownloadsPage() }
    for view in [empty, divider, showAll] as [NSView] { stack.addArrangedSubview(view) }
    divider.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    observation.viewDidMoveToWindow()
  }

  /// Shows the model's downloads, keeping each row by its download.
  func update() {
    let downloads = model.downloads.prefix(DownloadsLogic.maximumRows)
    var kept: [String: DownloadRowView] = [:]
    for row in rows { kept[row.downloadID] = row }
    var shown: [DownloadRowView] = []
    for download in downloads {
      let row = kept.removeValue(forKey: download.downloadID) ?? makeRow(download.downloadID)
      row.show(download)
      shown.append(row)
    }
    for row in kept.values { stack.removeArrangedSubview(row); row.removeFromSuperview() }
    // In order, and only when that changed: a row taken out of its window
    // loses its press.
    if shown.map(ObjectIdentifier.init) != rows.map(ObjectIdentifier.init) {
      for row in shown where row.superview != nil { stack.removeArrangedSubview(row); row.removeFromSuperview() }
      for (index, row) in shown.enumerated() {
        stack.insertArrangedSubview(row, at: index)
        row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
      }
      // VoiceOver reads the stack's views in the order they were added, not
      // in the order they show.
      for view in [empty, divider, showAll] as [NSView] where view.superview === stack {
        stack.addSubview(view, positioned: .above, relativeTo: nil)
      }
    }
    rows = shown
    empty.isHidden = !shown.isEmpty
    updateSize()
  }

  private func makeRow(_ downloadID: String) -> DownloadRowView {
    let row = DownloadRowView(downloadID: downloadID)
    row.translatesAutoresizingMaskIntoConstraints = false
    row.actions = actions
    return row
  }

  /// The list's width: the minimum, or what "Show All Downloads" needs with
  /// the padding, whichever is wider.
  var width: CGFloat { Self.width(showAllWidth: showAll.intrinsicContentSize.width) }

  static func width(showAllWidth: CGFloat) -> CGFloat {
    max(minimumWidth, (showAllWidth + 2 * padding).rounded(.up))
  }

  /// The height the stack takes at the list's width, and the popover's size
  /// from it, set only when it changed: each set can start the popover's
  /// resize.
  private func updateSize() {
    let width = self.width
    if frame.width != width { setFrameSize(NSSize(width: width, height: frame.height)) }
    // Twice: a status that wraps learns its width in the first pass, and its
    // height from it in the second.
    layoutSubtreeIfNeeded()
    layoutSubtreeIfNeeded()
    let size = CGSize(width: width, height: stack.frame.height + 2 * Self.padding)
    guard size != contentSize else { return }
    contentSize = size
    onSizeChange(size)
  }

  /// Gives the keyboard to the first control while Full Keyboard Access is
  /// on, so the keyboard can work the popover from the start.
  func focusFirstControl(initially: Bool) {
    (rows.lazy.compactMap(\.firstControl).first ?? showAll).takeFocusAsPopoverOpens(initially: initially)
  }
}

/// A download: its icon, its name, its status and its bar, and what can be
/// done with it at the trailing end. VoiceOver reads it as one element
/// (migrate-window-to-appkit D5). A click on it, away from its buttons, opens
/// a download that's done.
final class DownloadRowView: NSView {
  static let spacing: CGFloat = 8
  static let textSpacing: CGFloat = 2

  let downloadID: String
  weak var actions: (any WindowActions)?

  private let row = NSStackView()
  private let icon = SymbolImageView()
  private let column = NSStackView()
  private let name = StackLabel(font: .systemFont(ofSize: NSFont.systemFontSize), color: .labelColor)
  /// The caption's size, 10 pt.
  private let status = StatusLabel(font: .systemFont(ofSize: 10), color: .secondaryLabelColor)
  private let bar = NSProgressIndicator()
  /// The room between the text and the controls, which grows.
  private let gap = NSView()
  private let keep = NSButton(
    title: String(
      localized: "Keep", bundle: #bundle,
      comment: "Button on a download Clair warns about, in the sidebar's downloads popover. Keeps the file."),
    target: nil, action: nil)
  private let delete = NSButton(
    title: String(
      localized: "Delete", bundle: #bundle,
      comment: "Button or menu item that deletes the thing it's on, after confirming where the dialog says so."),
    target: nil, action: nil)
  private let symbolButton = RowButtonView(
    glyph: .symbol("xmark.circle", size: NSFont.systemFontSize, weight: .regular), size: .zero)
  private var barWidth: NSLayoutConstraint?

  /// What it shows.
  private var isComplete = false
  private var control = DownloadsLogic.Control.none
  private var showsProgress = false
  private var fraction = 0.0
  private var fileName = ""
  private var statusText = ""

  init(downloadID: String) {
    self.downloadID = downloadID
    super.init(frame: .zero)
    row.orientation = .horizontal
    row.alignment = .centerY
    row.spacing = Self.spacing
    row.translatesAutoresizingMaskIntoConstraints = false
    addSubview(row)
    NSLayoutConstraint.activate([
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
    ])
    column.orientation = .vertical
    column.alignment = .leading
    column.spacing = Self.textSpacing
    name.label.lineBreakMode = .byTruncatingMiddle
    bar.style = .bar
    bar.isIndeterminate = false
    bar.minValue = 0
    bar.maxValue = 1
    for view in [name, status, bar] as [NSView] { column.addArrangedSubview(view) }
    barWidth = bar.widthAnchor.constraint(equalTo: column.widthAnchor)
    barWidth?.isActive = true
    // A spacer, with 8 pt each side of it: it takes the room the text
    // leaves, but none from a bar, which fills the text's room.
    let noGap = gap.widthAnchor.constraint(equalToConstant: 0)
    noGap.priority = .init(2)
    NSLayoutConstraint.activate([
      gap.widthAnchor.constraint(greaterThanOrEqualToConstant: 0), noGap, gap.heightAnchor.constraint(equalToConstant: 0),
    ])
    for button in [keep, delete] {
      button.bezelStyle = .push
      button.target = self
      button.setContentHuggingPriority(.required, for: .horizontal)
      button.setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    keep.action = #selector(keepDownload)
    delete.action = #selector(discardDownload)
    symbolButton.hasHoverBackground = false
    symbolButton.foreground = .labelColor
    symbolButton.onClick = { [weak self] in self?.runSymbolButton() }
    icon.setContentHuggingPriority(.required, for: .horizontal)
    icon.setContentCompressionResistancePriority(.required, for: .horizontal)
    symbolButton.setContentHuggingPriority(.required, for: .horizontal)
    symbolButton.setContentCompressionResistancePriority(.required, for: .horizontal)
    for view in [icon, column, gap, keep, delete, symbolButton] as [NSView] { row.addArrangedSubview(view) }
    setAccessibilityIdentifier("clair.downloadRow")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// The first control that takes the keyboard.
  var firstControl: NSView? {
    switch control {
    case .decision: keep
    case .cancel, .retry, .showInFinder: symbolButton
    case .none: nil
    }
  }

  /// Shows the download as it is now.
  func show(_ download: any ClairDownload) {
    fileName = download.fileName
    statusText = download.warningText ?? DownloadsLogic.status(for: download)
    isComplete = download.state == .complete
    let control = DownloadsLogic.control(for: download)
    if control != self.control {
      // A press on Cancel doesn't go on to retry a download that failed
      // meanwhile: the button ends the press it's tracking as it goes off.
      symbolButton.isEnabled = false
      symbolButton.isEnabled = true
      self.control = control
    }
    showsProgress = DownloadsLogic.showsProgress(download)
    fraction = download.totalBytes > 0 ? Double(download.receivedBytes) / Double(download.totalBytes) : 0
    name.stringValue = fileName
    status.stringValue = statusText
    // Wrapped again in the room it gets now, which the controls change.
    status.preferredMaxLayoutWidth = 0
    status.invalidateIntrinsicContentSize()
    icon.show(
      download.needsDecision ? "exclamationmark.triangle.fill" : "doc",
      color: download.needsDecision ? .systemOrange : .secondaryLabelColor, isVibrant: !download.needsDecision)
    bar.isHidden = !showsProgress
    bar.doubleValue = fraction
    // With a bar, the text takes all its room; without one, only its own.
    column.setHuggingPriority(showsProgress ? .init(1) : .init(249), for: .horizontal)
    keep.isHidden = control != .decision
    delete.isHidden = control != .decision
    symbolButton.isHidden = !Self.symbols.keys.contains(control)
    if let (symbol, help) = Self.symbols[control] {
      symbolButton.glyph = .symbol(symbol, size: NSFont.systemFontSize, weight: .regular)
      symbolButton.symbol = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
        .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: NSFont.systemFontSize, weight: .regular))
      symbolButton.buttonSize = Self.size(of: symbol)
      symbolButton.help = help
    }
    needsLayout = true
  }

  /// The symbol and tooltip of each button that is a symbol.
  private static let symbols: [DownloadsLogic.Control: (String, String)] = [
    .cancel: (
      "xmark.circle",
      String(
        localized: "Cancel", bundle: #bundle,
        comment: "Tooltip of the button that cancels a download in the sidebar's downloads list.")
    ),
    .retry: (
      "arrow.clockwise",
      String(
        localized: "Retry", bundle: #bundle,
        comment: "Tooltip of the button on a failed download, in the sidebar's downloads popover. Resumes it.")
    ),
    .showInFinder: (
      "magnifyingglass",
      String(
        localized: "Show in Finder", bundle: #bundle,
        comment: "Tooltip of the button on a finished download, in the sidebar's downloads popover.")
    ),
  ]

  /// A symbol's size at the body font: the button is as large as its image.
  private static func size(of symbol: String) -> NSSize {
    NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
      .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: NSFont.systemFontSize, weight: .regular))?.size
      ?? .zero
  }

  /// What VoiceOver calls a symbol button: the symbol's own name, with its
  /// first letter capitalized.
  private static func spokenName(of symbol: String) -> String? {
    guard let name = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.accessibilityDescription,
      let first = name.first
    else { return nil }
    return String(first).uppercased() + name.dropFirst()
  }

  // MARK: Actions

  @objc private func keepDownload() { actions?.keepDownload(downloadID) }
  @objc private func discardDownload() { actions?.discardDownload(downloadID) }

  private func runSymbolButton() {
    switch control {
    case .cancel: actions?.cancelDownload(downloadID)
    case .retry: actions?.resumeDownload(downloadID)
    case .showInFinder: actions?.showDownloadInFinder(downloadID)
    case .decision, .none: break
    }
  }

  // MARK: The row's click

  private var isTracking = false

  /// The row's, but for its buttons.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit is NSControl && !(hit is NSTextField) ? hit : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    isTracking = true
  }

  override func mouseUp(with event: NSEvent) {
    let inside = bounds.contains(convert(event.locationInWindow, from: nil))
    if isTracking, inside { open() }
    isTracking = false
  }

  /// Opens a download that's done; any other does nothing.
  private func open() {
    if isComplete { actions?.openDownload(downloadID) }
  }

  // MARK: Accessibility

  /// The parts VoiceOver reads, joined: the name, the status, and the
  /// buttons' names.
  private var spokenParts: [String] {
    var parts = [fileName, statusText]
    switch control {
    case .decision: parts += [keep.title, delete.title]
    case .cancel, .retry, .showInFinder:
      if let (symbol, _) = Self.symbols[control], let name = Self.spokenName(of: symbol) { parts.append(name) }
    case .none: break
    }
    return parts
  }

  override func isAccessibilityElement() -> Bool { true }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

  /// A progress indicator while it shows a bar, a button while it has a
  /// control, and text otherwise.
  override func accessibilityRole() -> NSAccessibility.Role? {
    showsProgress ? .progressIndicator : control == .none ? .staticText : .button
  }

  override func accessibilityLabel() -> String? {
    control == .none && !showsProgress ? nil : spokenParts.joined(separator: ", ")
  }

  override func accessibilityValue() -> Any? {
    if showsProgress { return NSNumber(value: fraction) }
    return control == .none ? spokenParts.joined(separator: ", ") : nil
  }

  override func accessibilityFrame() -> NSRect {
    window.map { $0.convertToScreen(convert(bounds, to: nil)) } ?? .zero
  }

  override func accessibilityPerformPress() -> Bool {
    open()
    return true
  }

  /// What the row's controls do, for VoiceOver, which doesn't see the
  /// controls themselves.
  override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
    func action(_ name: String, _ run: @escaping @MainActor () -> Void) -> NSAccessibilityCustomAction {
      NSAccessibilityCustomAction(name: name) {
        MainActor.assumeIsolated { run() }
        return true
      }
    }
    switch control {
    case .decision:
      return [
        action(keep.title) { [weak self] in self?.keepDownload() },
        action(delete.title) { [weak self] in self?.discardDownload() },
      ]
    case .cancel, .retry, .showInFinder:
      guard let (_, help) = Self.symbols[control] else { return nil }
      return [action(help) { [weak self] in self?.runSymbolButton() }]
    case .none:
      return nil
    }
  }

  /// Its control's keyboard focus is the row's, since VoiceOver doesn't see
  /// the control.
  override func isAccessibilityFocused() -> Bool {
    guard let responder = window?.firstResponder as? NSView else { return false }
    return responder.isDescendant(of: self)
  }
}

/// "Show All Downloads": its text in the accent colour, as large as the text,
/// dimmed while pressed.
final class LinkButtonView: IconButtonView {
  private let label: TextLabel

  init(_ title: String) {
    label = TextLabel(title, font: .systemFont(ofSize: NSFont.systemFontSize), color: OverlayStyle.accentColor)
    label.setAccessibilityElement(false)
    let size = label.intrinsicContentSize
    super.init(glyph: .view(label), size: size)
    hasHoverBackground = false
    showsTooltip = false
    accessibilityText = title
  }

  override func viewDidChangeBackingProperties() {
    super.viewDidChangeBackingProperties()
    buttonSize = label.intrinsicContentSize
  }

  /// Whether it has the keyboard, which VoiceOver and XCUITest read.
  override func isAccessibilityFocused() -> Bool { window?.firstResponder === self }
}

/// A `TextLabel` for a stack view, which places a view by its alignment
/// rectangle: a text field's is 2 pt in from each side, where the text needs
/// none, so its frame is its text's own box.
private final class StackLabel: NSView {
  let label: TextLabel

  init(_ text: String = "", font: NSFont, color: NSColor) {
    label = TextLabel(text, font: font, color: color)
    super.init(frame: .zero)
    addSubview(label)
    setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    setContentHuggingPriority(.defaultHigh, for: .horizontal)
    setContentHuggingPriority(.defaultHigh, for: .vertical)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  var stringValue: String {
    get { label.stringValue }
    set {
      guard newValue != label.stringValue else { return }
      label.stringValue = newValue
      invalidateIntrinsicContentSize()
    }
  }

  override var intrinsicContentSize: NSSize { label.intrinsicContentSize }

  override func layout() {
    super.layout()
    label.frame = bounds
  }
}

/// An SF Symbol in one colour, as large as its image, for a stack view.
private final class SymbolImageView: NSView {
  private let symbol = VibrantSymbolView()

  override init(frame: NSRect) {
    super.init(frame: frame)
    addSubview(symbol)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the symbol `name` at the body font's size, with the popover's
  /// vibrancy unless it has a colour of its own.
  func show(_ name: String, color: NSColor, isVibrant: Bool) {
    let old = symbol.image?.size
    symbol.show(name, size: NSFont.systemFontSize)
    symbol.color = color
    symbol.isVibrant = isVibrant
    if symbol.image?.size != old { invalidateIntrinsicContentSize() }
    needsLayout = true
  }

  override var intrinsicContentSize: NSSize { symbol.image?.size ?? .zero }

  override func layout() {
    super.layout()
    symbol.place(in: bounds)
  }
}

/// A row's Cancel, Retry or Show in Finder: its symbol alone, in the label's
/// colour. Its focus ring goes round the symbol's ink, not its image's box
/// (migrate-window-to-appkit D5): a magnifying glass's is 2 pt narrower.
private final class RowButtonView: IconButtonView {
  /// The symbol it shows, whose ink the ring goes round.
  var symbol: NSImage? {
    didSet { noteFocusRingMaskChanged() }
  }

  private var inkRect: NSRect {
    guard let symbol else { return bounds }
    let scale = window?.backingScaleFactor ?? 2
    let frame = SymbolView.frame(of: symbol, in: bounds, scale: scale)
    return SymbolView.inkBox(of: symbol, scale: scale).offsetBy(dx: frame.minX, dy: frame.minY)
  }

  override var focusRingMaskBounds: NSRect { inkRect }
  override func drawFocusRingMask() { inkRect.fill() }
}

/// Text that wraps to its width, placed as `TextLabel` places a line: its
/// frame is the text's own box, with no margin. Its width comes from the stack it's in,
/// and its height from that width.
private final class StatusLabel: NSTextField {
  override class var cellClass: AnyClass? {
    get { StatusLabelCell.self }
    set {}
  }

  init(font: NSFont, color: NSColor) {
    super.init(frame: .zero)
    isEditable = false
    isSelectable = false
    isBordered = false
    drawsBackground = false
    lineBreakMode = .byWordWrapping
    maximumNumberOfLines = 0
    cell?.wraps = true
    cell?.usesSingleLineMode = false
    setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    self.font = font
    alignment = .left
    textColor = color
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Its frame is its text's: a text field's alignment rectangle, which a
  /// stack view places, is 2 pt in from each side.
  override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsetsZero }

  override var stringValue: String {
    didSet { if stringValue != oldValue { invalidateIntrinsicContentSize() } }
  }

  /// The text's size, wrapped at the width it was given, its width rounded
  /// up to a whole pixel and its height to a whole point.
  override var intrinsicContentSize: NSSize {
    let scale = window?.backingScaleFactor ?? 2
    func measured(in width: CGFloat) -> NSSize {
      let size = attributedStringValue.boundingRect(
        with: NSSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin]
      ).size
      return NSSize(width: (size.width * scale).rounded(.up) / scale, height: size.height.rounded(.up))
    }
    // One line, in a room as wide as the line in whole pixels: wrapped at
    // that width, the last word may not fit to a fraction of a point.
    let line = measured(in: .greatestFiniteMagnitude)
    guard preferredMaxLayoutWidth > 0, line.width > preferredMaxLayoutWidth else { return line }
    return measured(in: preferredMaxLayoutWidth)
  }

  override func layout() {
    super.layout()
    if preferredMaxLayoutWidth != bounds.width {
      preferredMaxLayoutWidth = bounds.width
      invalidateIntrinsicContentSize()
    }
  }
}

/// Draws the text from its frame's edge, without a text field's 2 pt.
private final class StatusLabelCell: NSTextFieldCell {
  override func drawingRect(forBounds rect: NSRect) -> NSRect { rect }
  override func titleRect(forBounds rect: NSRect) -> NSRect { rect }

  override func drawInterior(withFrame cellFrame: NSRect, in controlView: NSView) {
    // A line that its frame was made for, to a pixel, stays one line.
    var rect = cellFrame
    if attributedStringValue.size().width <= cellFrame.width + 0.5 { rect.size.width = .greatestFiniteMagnitude }
    attributedStringValue.draw(with: rect, options: [.usesLineFragmentOrigin], context: nil)
  }
}
