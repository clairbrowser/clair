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
/// sidebar's downloads button: system controls in stack views
/// (adopt-idiomatic-appkit-window D6), whose sizes differ between macOS versions, so the
/// popover's size is the content's fitting size, set before the popover
/// shows and again as the downloads change (adopt-idiomatic-appkit-window
/// D6). A new one each time it opens.
final class DownloadsListViewController: NSViewController {
  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private var sizeEffect: ModelEffect?
  /// How many times the popover's size was set, for tests: each set can
  /// start the popover's resize.
  private(set) var sizeSets = 0

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    let view = DownloadsListView(model: model, actions: actions)
    self.view = view
    // Before the popover reads it: a size set later shows as a jump. Then
    // again as the downloads change, a turn after the model does, outside
    // the view's layout (D9).
    sizeEffect = ModelEffect { [weak self, weak model] in
      _ = model?.downloads
      ModelEffect.untracked { self?.followContentSize() }
    }
  }

  /// The popover's size: the content's, which its constraints make, set
  /// only when it changed.
  private func followContentSize() {
    guard let view = viewIfLoaded as? DownloadsListView else { return }
    let size = view.contentSize()
    guard preferredContentSize != size else { return }
    preferredContentSize = size
    sizeSets += 1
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

/// The list: a column of the rows, or a line saying there are none, a line,
/// and "Show All Downloads", 12 pt in from each side of a content 240 pt
/// wide, or wider when a translation of "Show All Downloads" needs more.
/// It reads the model's downloads as it updates its constraints, keeping
/// each row by its download (adopt-idiomatic-appkit-window D9).
final class DownloadsListView: NSView {
  static let minimumWidth: CGFloat = 240
  static let padding: CGFloat = 12
  static let spacing: CGFloat = 8

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let stack = NSStackView()
  let empty = NSTextField.label(
    String(
      localized: "No recent downloads", bundle: #bundle,
      comment: "Shown in the popover of the sidebar's downloads button while there are no downloads."),
    color: .secondaryLabelColor)
  private let divider = NSBox()
  let showAll = LinkButtonView(
    String(
      localized: "Show All Downloads", bundle: #bundle,
      comment: "Button at the bottom of the sidebar's downloads popover. Opens the downloads page."))
  private(set) var rows: [DownloadRowView] = []

  init(model: BrowserWindowModel, actions: (any WindowActions)?) {
    self.model = model
    self.actions = actions
    super.init(frame: NSRect(x: 0, y: 0, width: Self.minimumWidth, height: 0))
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.distribution = .fill
    stack.spacing = Self.spacing
    addSubview(constrained: stack)
    divider.boxType = .separator
    showAll.onClick = { [weak self] in self?.actions?.openDownloadsPage() }
    for view in [empty, divider, showAll] as [NSView] { stack.addArrangedSubview(view) }
    // 240 pt wide, above what the rows' text would take and below what "Show
    // All Downloads" needs. The bottom isn't required: the popover resizes
    // the view over several frames, and a required bottom would fight it.
    let width = widthAnchor.constraint(equalToConstant: Self.minimumWidth)
    width.priority = .init(300)
    let bottom = stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.padding)
    bottom.priority = .init(999)
    NSLayoutConstraint.activate([
      width, widthAnchor.constraint(greaterThanOrEqualToConstant: Self.minimumWidth), bottom,
      stack.topAnchor.constraint(equalTo: topAnchor, constant: Self.padding),
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.padding),
      stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -Self.padding),
      divider.widthAnchor.constraint(equalTo: stack.widthAnchor),
      divider.heightAnchor.constraint(equalToConstant: 1),
      empty.widthAnchor.constraint(lessThanOrEqualTo: stack.widthAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// The model's downloads, the newest eight, each row kept by its download.
  /// What the column holds changes here, not in a layout pass.
  override func updateConstraints() {
    let downloads = model.downloads.prefix(DownloadsLogic.maximumRows)
    var kept: [String: DownloadRowView] = [:]
    for row in rows { kept[row.downloadID] = row }
    var shown: [DownloadRowView] = []
    for download in downloads {
      let row = kept.removeValue(forKey: download.downloadID) ?? makeRow(download.downloadID)
      row.show(download)
      shown.append(row)
    }
    for row in kept.values { row.removeFromSuperview() }
    // In order, and only when that changed: a row taken out of its window
    // loses its press. The stack's views are put in order where they are,
    // which is also VoiceOver's.
    if shown.map(ObjectIdentifier.init) != rows.map(ObjectIdentifier.init) {
      for (index, row) in shown.enumerated() {
        if row.superview !== stack {
          stack.insertArrangedSubview(row, at: index)
          row.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        } else if stack.arrangedSubviews.firstIndex(of: row) != index {
          stack.removeArrangedSubview(row)
          stack.insertArrangedSubview(row, at: index)
        }
      }
      stack.orderSubviews(shown + [empty, divider, showAll])
    }
    rows = shown
    empty.isHidden = !shown.isEmpty
    super.updateConstraints()
  }

  private func makeRow(_ downloadID: String) -> DownloadRowView {
    let row = DownloadRowView(downloadID: downloadID)
    row.actions = actions
    return row
  }

  /// The content's size, laid out as the model has it: twice, since a status
  /// that wraps learns its width in the first pass, and its height from it
  /// in the second.
  func contentSize() -> CGSize {
    layoutSubtreeIfNeeded()
    layoutSubtreeIfNeeded()
    return fittingSize
  }

  /// Gives the keyboard to the first control while Full Keyboard Access is
  /// on, so the keyboard can work the popover from the start.
  func focusFirstControl(initially: Bool) {
    layoutSubtreeIfNeeded()
    (rows.lazy.compactMap(\.firstControl).first ?? showAll).takeFocusAsPopoverOpens(initially: initially)
  }
}

/// A download: its icon, its name, its status and its bar, and what can be
/// done with it at the trailing end, in a row of system controls. VoiceOver
/// reads it as one element, as it read SwiftUI's row. A click on it,
/// away from its buttons, opens a download that's done.
final class DownloadRowView: NSView {
  static let spacing: CGFloat = 8
  static let textSpacing: CGFloat = 2

  let downloadID: String
  weak var actions: (any WindowActions)?

  private let row = NSStackView()
  private let icon = VibrantSymbolView()
  private let column = NSStackView()
  let name = NSTextField.label(color: .labelColor, isElement: false, takesClicks: false)
  /// The caption's size, 10 pt, wrapped to the room the row leaves it.
  let status = WrappingLabel.make(font: .systemFont(ofSize: 10), maximumLines: 0, color: .secondaryLabelColor)
  let bar = NSProgressIndicator()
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
  let symbolButton = RowSymbolButton()

  /// What it shows.
  private var isComplete = false
  private(set) var control = DownloadsLogic.Control.none
  private var showsProgress = false
  private var fraction = 0.0
  private var fileName = ""
  private var statusText = ""

  init(downloadID: String) {
    self.downloadID = downloadID
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.spacing = Self.spacing
    addSubview(constrained: row)
    NSLayoutConstraint.activate([
      row.topAnchor.constraint(equalTo: topAnchor),
      row.bottomAnchor.constraint(equalTo: bottomAnchor),
      row.leadingAnchor.constraint(equalTo: leadingAnchor),
      row.trailingAnchor.constraint(equalTo: trailingAnchor),
    ])
    column.orientation = .vertical
    column.alignment = .leading
    column.distribution = .fill
    column.spacing = Self.textSpacing
    name.lineBreakMode = .byTruncatingMiddle
    status.setAccessibilityElement(false)
    // The status wraps rather than widen the list.
    status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    bar.style = .bar
    bar.isIndeterminate = false
    bar.minValue = 0
    bar.maxValue = 1
    bar.translatesAutoresizingMaskIntoConstraints = false
    for view in [name, status, bar] as [NSView] { column.addArrangedSubview(view) }
    // As wide as its widest text, or with a bar as wide as the row lets it
    // be: its hugging, set as it shows a download, is the gap's rival.
    for view in [name, status, bar] as [NSView] { column.holds(view) }
    // A spacer, with 8 pt each side of it: it takes the room the text
    // leaves, but none from a bar, which fills the text's room.
    let noGap = gap.widthAnchor.constraint(equalToConstant: 0)
    noGap.priority = .init(2)
    NSLayoutConstraint.activate([
      bar.widthAnchor.constraint(equalTo: column.widthAnchor),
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
    symbolButton.onClick = { [weak self] in self?.symbolButtonClicked() }
    for view in [icon, column, gap, keep, delete, symbolButton] as [NSView] { row.addArrangedSubview(view) }
    row.hugsItsViewsAcross()
    for view in [icon, column, keep, delete, symbolButton] as [NSView] { row.holds(view) }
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
    control = DownloadsLogic.control(for: download)
    showsProgress = DownloadsLogic.showsProgress(download)
    fraction = download.totalBytes > 0 ? Double(download.receivedBytes) / Double(download.totalBytes) : 0
    if name.stringValue != fileName { name.stringValue = fileName }
    if status.stringValue != statusText { status.stringValue = statusText }
    let warns = download.needsDecision
    icon.show(warns ? "exclamationmark.triangle.fill" : "doc", size: NSFont.systemFontSize)
    icon.contentTintColor = warns ? .systemOrange : .secondaryLabelColor
    icon.isVibrant = !warns
    bar.isHidden = !showsProgress
    bar.doubleValue = fraction
    // With a bar, the text takes all its room; without one, only its own.
    column.setHuggingPriority(showsProgress ? .init(1) : .init(249), for: .horizontal)
    keep.isHidden = control != .decision
    delete.isHidden = control != .decision
    symbolButton.isHidden = Self.symbols[control] == nil
    if let (symbol, help) = Self.symbols[control] {
      symbolButton.show(symbol, help: help)
    }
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

  /// The symbol button's click: what it does as the press began, and nothing
  /// when the button has changed since, so a press on Cancel doesn't retry a
  /// download that failed meanwhile.
  private func symbolButtonClicked() {
    let pressed = symbolButton.pressedFor ?? control
    symbolButton.pressedFor = nil
    guard pressed == control else { return }
    runSymbolButton()
  }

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

/// A row's Cancel, Retry or Show in Finder: its symbol alone, in the label's
/// colour, as large as its image, on `IconButton`
/// (adopt-idiomatic-appkit-window D8). It remembers which of them it was
/// when a press began, which its row compares with what it is at the click.
final class RowSymbolButton: IconButton {
  /// What the row's control was as the press under way began.
  var pressedFor: DownloadsLogic.Control?
  /// What the row's control is now, which a press takes.
  private var current = DownloadsLogic.Control.none

  init() {
    super.init(glyph: .symbol("xmark.circle", size: NSFont.systemFontSize, weight: .regular), size: .zero)
    hasHoverBackground = false
    foreground = .labelColor
  }

  /// Shows `symbol`, with `help` as its tooltip, as large as its image.
  func show(_ symbol: String, help: String) {
    glyph = .symbol(symbol, size: NSFont.systemFontSize, weight: .regular)
    buttonSize = image?.size ?? .zero
    self.help = help
    current = Self.control(of: symbol)
  }

  private static func control(of symbol: String) -> DownloadsLogic.Control {
    switch symbol {
    case "xmark.circle": .cancel
    case "arrow.clockwise": .retry
    case "magnifyingglass": .showInFinder
    default: .none
    }
  }

  override func pressChanged() {
    if isPressed { pressedFor = current }
  }
}

/// "Show All Downloads": its text in the accent colour, as large as the text,
/// dimmed while pressed. On `IconButton` (adopt-idiomatic-appkit-window D8),
/// as big as its label.
final class LinkButtonView: IconButton {
  let label: NSTextField

  init(_ title: String) {
    label = NSTextField.label(
      title, color: OverlayStyle.accentColor, isElement: false, takesClicks: false)
    // The text is whole: the list is as wide as it needs.
    label.setContentCompressionResistancePriority(.control, for: .horizontal)
    super.init(glyph: .view(label), size: .zero)
    hasHoverBackground = false
    showsTooltip = false
    accessibilityText = title
  }

  /// Its label's size, not a fixed one.
  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }

  /// Whether it has the keyboard, which VoiceOver and XCUITest read.
  override func isAccessibilityFocused() -> Bool { window?.firstResponder === self }
}
