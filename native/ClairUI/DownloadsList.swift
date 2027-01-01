// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The newest downloads, over the bottom of the tab list while the pointer is on
/// the downloads button or on them: rows alone, with no panel behind them, the
/// newest at the bottom, nearest the button, or a message with none to show. The
/// sidebar's root places it, says how much room it has, and hides what's behind it.
///
/// It reaches down to the button, below its rows, so that a pointer on its way
/// between the two stays over it, and `topReach` above them, so that one that
/// overshoots does too; it takes no clicks there.
///
/// It reads the model's downloads as it updates its constraints, keeping each row
/// by its download. Opening and closing, and saying that they were seen, follow the
/// model in a `ModelEffect`.
final class DownloadsListView: NSView {
  private typealias M = Metrics.DownloadsList
  /// How far below its rows it reaches: over the room under them and the footer's
  /// above the button.
  static let reach = M.bottomInset + (Metrics.Footer.height - Metrics.IconButton.regular) / 2
  static let animationKey = "clair.downloadsList"

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let pointer: DownloadsListHover
  private let stack = NSStackView()
  /// The rows, the newest last.
  private(set) var rows: [DownloadRowView] = []
  /// Stands in the lowest row's place while there are none.
  let message = NSTextField.label(
    String(
      localized: "No recent downloads", bundle: #bundle,
      comment: "Shown in place of the sidebar's downloads list, as the pointer rests on the downloads button with none to list."),
    font: .systemFont(ofSize: M.nameFontSize), color: DownloadsInk.statusColor)
  private let messageRow = NSView()
  /// How many rows there's room for, which the root says as it's laid out.
  var room = DownloadsLogic.maximumRows {
    didSet { if room != oldValue { needsUpdateConstraints = true } }
  }
  /// Runs as it's laid out.
  var onLayout: () -> Void = {}
  /// The system's Reduce Motion, which tests set.
  var reducesMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private var isOpen = false
  private var effect: ModelEffect?
  /// Hides the list once its rows have gone.
  private var closing: Timer?
  /// Counts up how long ago the files came, a second at a time.
  private(set) var clock: Timer?
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] in self?.pointer.isOverList = $0 }

  init(model: BrowserWindowModel, actions: (any WindowActions)?, pointer: DownloadsListHover) {
    self.model = model
    self.actions = actions
    self.pointer = pointer
    super.init(frame: .zero)
    wantsLayer = true
    isHidden = true
    setAccessibilityElement(true)
    setAccessibilityRole(.group)
    setAccessibilityLabel(DownloadsButtonView.name)
    setAccessibilityIdentifier("clair.downloadsList")
    stack.orientation = .vertical
    stack.alignment = .leading
    stack.distribution = .fill
    stack.spacing = M.spacing
    addSubview(constrained: stack)
    messageRow.wantsLayer = true
    messageRow.addSubview(constrained: message)
    stack.addArrangedSubview(messageRow)
    // Gives way in a sidebar with no width, as while it's hidden.
    let trailing = stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -M.inset)
    trailing.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.inset), trailing,
      stack.topAnchor.constraint(equalTo: topAnchor, constant: M.topReach),
      stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.reach),
      messageRow.widthAnchor.constraint(equalTo: stack.widthAnchor),
      messageRow.heightAnchor.constraint(equalToConstant: M.rowHeight),
      message.centerXAnchor.constraint(equalTo: messageRow.centerXAnchor),
      message.centerYAnchor.constraint(equalTo: messageRow.centerYAnchor),
      message.widthAnchor.constraint(lessThanOrEqualTo: messageRow.widthAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  isolated deinit {
    closing?.invalidate()
    clock?.invalidate()
  }

  override var isFlipped: Bool { true }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
    if window == nil {
      effect = nil
      HoverTracker.uncover(self)
      // Closed until it's in a window again, as when a revealed sidebar is docked:
      // it opens there if the model still has it open.
      isOpen = false
      for row in rows { row.isListOpen = false }
      endClosing()
      followClock()
    } else if effect == nil {
      HoverTracker.cover(self)
      effect = ModelEffect { [weak self] in self?.followModel() }
    }
  }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  // MARK: The model

  private func followModel() {
    let isOpen = model.isDownloadsListOpen
    // The clock runs while a finished one shows.
    _ = isOpen ? model.listedDownloads : []
    let hasUnseen = isOpen && model.hasUnseenDownloads
    ModelEffect.untracked { [weak self] in self?.follow(isOpen: isOpen, hasUnseen: hasUnseen) }
  }

  private func follow(isOpen: Bool, hasUnseen: Bool) {
    let changes = isOpen != self.isOpen
    if isOpen, changes || hasUnseen { actions?.downloadsListOpened() }
    if changes {
      self.isOpen = isOpen
      if isOpen { open() } else { close() }
    }
    followClock()
  }

  /// The model's newest downloads, each row kept by its download. What the column
  /// holds changes here, not in a layout pass. A list that's closing keeps the
  /// rows it had.
  override func updateConstraints() {
    if model.isDownloadsListOpen { showDownloads(DownloadsLogic.listed(model.listedDownloads, room: room)) }
    super.updateConstraints()
  }

  override func layout() {
    super.layout()
    onLayout()
  }

  private func showDownloads(_ downloads: [any ClairDownload]) {
    var kept: [String: DownloadRowView] = [:]
    for row in rows { kept[row.downloadID] = row }
    var shown: [DownloadRowView] = []
    for download in downloads {
      let row = kept.removeValue(forKey: download.downloadID) ?? makeRow(download.downloadID)
      row.show(download, file: model.listedFile(ofDownload: download.downloadID))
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
      stack.orderSubviews(shown)
    }
    rows = shown
    if messageRow.isHidden == rows.isEmpty { messageRow.isHidden = !rows.isEmpty }
  }

  /// What comes and goes with the list, the lowest last: its rows, or the message.
  private var moving: [NSView] { rows.isEmpty ? [messageRow] : rows }

  private func makeRow(_ downloadID: String) -> DownloadRowView {
    let row = DownloadRowView(downloadID: downloadID)
    row.actions = actions
    row.isListOpen = isOpen
    row.findFile = { [weak self] in self?.model.file(ofDownload: downloadID) }
    row.onHold = { [weak self] isHeld in
      guard let self else { return }
      // Where the pointer is by now, which decides whether the list stays.
      if !isHeld { self.hover.update() }
      self.pointer.isHeld = isHeld
    }
    return row
  }

  // MARK: Opening and closing

  private func open() {
    closing?.invalidate()
    closing = nil
    isHidden = false
    // The rows are there, and in their places, before they move to them.
    needsUpdateConstraints = true
    superview?.layoutSubtreeIfNeeded()
    for row in rows { row.isListOpen = true }
    // At once: in a window that isn't key, AppKit only asks for the tracking areas
    // with the pointer's next move, and the list would close before it had seen
    // the pointer come from the button.
    hover.update()
    for row in rows { row.followPointer() }
    // Clear since it last closed, even if it's rows that show now.
    messageRow.alphaValue = 1
    for (index, row) in moving.reversed().enumerated() {
      row.alphaValue = 1
      guard let layer = row.layer, !reducesMotion() else { continue }
      // Turned back as it closes, a row goes on from where it is.
      let shown = Shown(of: layer)
      let offset = shown?.offset ?? M.openOffset + M.openStep * CGFloat(index)
      let move = CASpringAnimation(keyPath: "position.y", curve: M.openSpring)
      move.isAdditive = true
      move.fromValue = Self.down(offset, for: layer)
      move.toValue = 0
      let fade = CASpringAnimation(keyPath: "opacity", curve: M.openSpring)
      fade.fromValue = shown?.opacity ?? 0
      fade.toValue = 1
      run(move, fade, on: layer, after: 0)
    }
  }

  private func close() {
    for row in rows { row.isListOpen = false }
    guard !reducesMotion(), window != nil else {
      endClosing()
      return
    }
    for (index, row) in moving.reversed().enumerated() {
      guard let layer = row.layer else { continue }
      let shown = Shown(of: layer)
      row.alphaValue = 0
      let move = CABasicAnimation(keyPath: "position.y")
      move.isAdditive = true
      move.fromValue = Self.down(shown?.offset ?? 0, for: layer)
      move.toValue = Self.down(M.closeOffset, for: layer)
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = shown?.opacity ?? 1
      fade.toValue = 0
      for animation in [move, fade] {
        animation.duration = M.closeDuration
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      }
      run(move, fade, on: layer, after: M.closeStagger * Double(index))
    }
    // By the clock, not by the animation, which a window out of sight may never
    // finish.
    let timer = Timer(timeInterval: M.closeDuration + M.closeStagger * Double(moving.count - 1), repeats: false) {
      [weak self] _ in MainActor.assumeIsolated { self?.endClosing() }
    }
    RunLoop.main.add(timer, forMode: .common)
    closing = timer
  }

  /// The rows have gone: the list is out of sight, and of VoiceOver's.
  private func endClosing() {
    closing?.invalidate()
    closing = nil
    isHidden = true
    for row in rows + [messageRow] { row.layer?.removeAnimation(forKey: Self.animationKey) }
  }

  /// Where a row that moves is drawn now.
  private struct Shown {
    let offset: CGFloat
    let opacity: Float

    init?(of layer: CALayer) {
      guard layer.animation(forKey: DownloadsListView.animationKey) != nil, let shown = layer.presentation() else {
        return nil
      }
      offset = DownloadsListView.down(shown.position.y - layer.position.y, for: layer)
      opacity = shown.opacity
    }
  }

  /// `distance` down the screen, as a translation of `layer` in the layer it's
  /// in, and back.
  private static func down(_ distance: CGFloat, for layer: CALayer) -> CGFloat {
    layer.superlayer?.contentsAreFlipped() == false ? -distance : distance
  }

  private func run(_ move: CAAnimation, _ fade: CAAnimation, on layer: CALayer, after delay: TimeInterval) {
    let group = CAAnimationGroup()
    group.animations = [move, fade]
    group.duration = max(move.duration, fade.duration)
    // Where it starts from until it does.
    group.fillMode = .backwards
    group.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
    layer.add(group, forKey: Self.animationKey)
  }

  // MARK: The clock

  /// Runs while the list is open with a file that came a while ago.
  private func followClock() {
    guard isOpen, window != nil, model.listedDownloads.contains(where: { $0.state == .complete }) else {
      clock?.invalidate()
      clock = nil
      return
    }
    guard clock == nil else { return }
    let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated { self?.rows.forEach { $0.updateStatus() } }
    }
    RunLoop.main.add(timer, forMode: .common)
    clock = timer
  }

  // MARK: The mouse

  /// The rows take the clicks, and the room between them keeps them from the tabs
  /// behind. A list that's closing, and the room over and under the rows, take none.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard model.isDownloadsListOpen, let superview,
      (M.topReach..<bounds.maxY - Self.reach).contains(convert(point, from: superview).y)
    else { return nil }
    return super.hitTest(point)
  }

  override var mouseDownCanMoveWindow: Bool { false }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {}
}

/// A download: its picture, its name over its status, and what can be done with it
/// at the trailing end. The whole row takes the pointer's fill. VoiceOver reads it
/// as one element. A click on a finished one, away from its button, opens its file,
/// and a drag takes the file out. Its menu is `DownloadMenu`'s.
final class DownloadRowView: NSView, NSDraggingSource {
  private typealias M = Metrics.DownloadsList

  let downloadID: String
  weak var actions: (any WindowActions)?
  /// Where the file is, as a drag starts or the menu opens, or nil when it's gone,
  /// or not there yet.
  var findFile: () -> URL? = { nil }
  /// The list has to stay open, wherever the pointer is, while the file is dragged
  /// or the menu is open.
  var onHold: (Bool) -> Void = { _ in }

  private let picture = DownloadPictureView()
  let name = NSTextField.label(
    font: .systemFont(ofSize: M.nameFontSize), color: DownloadsInk.nameColor, isElement: false, takesClicks: false)
  let status = NSTextField.label(
    font: .systemFont(ofSize: M.statusFontSize), color: DownloadsInk.statusColor, isElement: false, takesClicks: false)
  let symbolButton = RowSymbolButton()
  /// The text's end: before the button, or the row's own.
  private var textEnds: [NSLayoutConstraint] = []

  /// What it shows.
  private var download: (any ClairDownload)?
  private var file: URL?
  private(set) var control = DownloadsLogic.Control.none
  private var fileName = ""

  /// Whether the list is open: a closing one lights no row.
  var isListOpen = false {
    didSet { if isListOpen != oldValue { fillChanged() } }
  }
  private var isPressed = false {
    didSet { if isPressed != oldValue { fillChanged() } }
  }
  private var isMenuOpen = false {
    didSet { if isMenuOpen != oldValue { fillChanged() } }
  }
  private lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in
    self?.fillChanged()
    self?.updateTooltip()
  }
  /// Whether it's drawn for a drag: on the pointer's fill, without its button.
  private var isDrawnForDrag = false

  init(downloadID: String) {
    self.downloadID = downloadID
    super.init(frame: .zero)
    wantsLayer = true
    layerContentsRedrawPolicy = .onSetNeedsDisplay
    translatesAutoresizingMaskIntoConstraints = false
    name.lineBreakMode = .byTruncatingMiddle
    symbolButton.onClick = { [weak self] in self?.symbolButtonClicked() }
    for view in [picture, name, status, symbolButton] as [NSView] { addSubview(constrained: view) }
    // The text is cut short below the sidebar's chosen width, which gives a
    // hidden sidebar's row no width at all.
    for label in [name, status] {
      let end = label.trailingAnchor.constraint(lessThanOrEqualTo: symbolButton.leadingAnchor)
      end.priority = .sidebarWidth - 20
      textEnds.append(end)
    }
    let end = symbolButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -M.buttonInset)
    end.priority = .sidebarWidth - 10
    NSLayoutConstraint.activate(
      textEnds + [
        heightAnchor.constraint(equalToConstant: M.rowHeight), end,
        picture.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.pictureInset),
        picture.centerYAnchor.constraint(equalTo: centerYAnchor),
        name.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.textLeading),
        status.leadingAnchor.constraint(equalTo: leadingAnchor, constant: M.textLeading),
        name.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -M.nameRise),
        status.centerYAnchor.constraint(equalTo: centerYAnchor, constant: M.statusDrop),
        symbolButton.centerYAnchor.constraint(equalTo: centerYAnchor),
      ])
    setAccessibilityIdentifier("clair.downloadRow")
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  // MARK: The download

  /// Whether there's a file to open and to drag.
  private var isFinished: Bool { download?.state == .complete }

  /// Shows the download as it is now, with its file where it was found.
  func show(_ download: any ClairDownload, file: URL?) {
    self.download = download
    let isNewFile = file != self.file
    self.file = file
    // Its present name, once it's finished.
    fileName = file?.lastPathComponent ?? download.fileName
    if name.stringValue != fileName { name.stringValue = fileName }
    control = DownloadsLogic.control(for: download)
    showPicture(of: download, isNewFile: isNewFile)
    let symbol = RowSymbolButton.Symbol(control)
    symbolButton.isHidden = symbol == nil
    if let symbol { symbolButton.show(symbol) }
    for end in textEnds {
      end.constant = (control == .none ? M.buttonSize + M.buttonInset : 0) - M.textTrailing
    }
    updateStatus()
  }

  /// The status as it reads now: a finished file's says how long ago it came.
  func updateStatus() {
    guard let download else { return }
    let text = DownloadsLogic.status(for: download)
    if status.stringValue != text { status.stringValue = text }
    if hover.isHovered { updateTooltip() }
  }

  /// The status in full, when the row has no room for all of it. The room is
  /// worked out from the button's place, which the status doesn't move: its
  /// label has a new status's width only once it's laid out.
  var statusTooltip: Tooltip? {
    let room = symbolButton.frame.minX + (textEnds.last?.constant ?? 0) - M.textLeading
    return status.intrinsicContentSize.width > room + 0.5 ? Tooltip(text: status.stringValue) : nil
  }

  private func updateTooltip() {
    TooltipCenter.shared.pointer(
      isOver: hover.isHovered, self, tooltip: hover.isHovered ? statusTooltip : nil)
  }

  private func showPicture(of download: any ClairDownload, isNewFile: Bool) {
    switch DownloadsLogic.picture(of: download) {
    case .progress(let progress): picture.content = .progress(progress)
    case .none: picture.content = .none
    case .file:
      guard isNewFile, let file else { return }
      let image = DownloadThumbnails.shared.picture(of: file, scale: window?.backingScaleFactor ?? 2) {
        [weak self] image in
        guard let self, self.file == file else { return }
        self.picture.content = .image(image)
      }
      picture.content = .image(image)
    }
  }

  // MARK: Actions

  private func open() { actions?.openDownload(downloadID) }

  /// What the menu, the buttons and VoiceOver do.
  private func run(_ item: DownloadMenu.Item) {
    switch item {
    case .open: open()
    case .copy: actions?.copyDownload(downloadID)
    case .showInFinder: actions?.showDownloadInFinder(downloadID)
    case .moveToTrash: actions?.trashDownload(downloadID)
    case .cancel: actions?.cancelDownload(downloadID)
    case .removeFromList: actions?.discardDownload(downloadID)
    }
  }

  /// The symbol button's click: what it does as the press began, and nothing
  /// when the button has changed since, so a press on Cancel doesn't retry a
  /// download that failed meanwhile.
  private func symbolButtonClicked() {
    let pressed = symbolButton.pressedSymbol ?? symbolButton.symbol
    symbolButton.pressedSymbol = nil
    guard pressed == symbolButton.symbol else { return }
    runSymbolButton()
  }

  private func runSymbolButton() {
    switch control {
    case .cancel: run(.cancel)
    case .retry: actions?.resumeDownload(downloadID)
    case .showInFinder: run(.showInFinder)
    case .none: break
    }
  }

  // MARK: The fill

  private var showsHover: Bool { isListOpen && (hover.isHovered || isMenuOpen) }

  private func fillChanged() {
    needsDisplay = true
    symbolButton.holdsFill = showsHover
  }

  override func draw(_ dirtyRect: NSRect) {
    let fill: NSColor? =
      if isDrawnForDrag { SidebarFill.hoverColor
      } else if isListOpen, isPressed, isFinished { SidebarFill.activePillColor
      } else if showsHover || (isListOpen && isPressed) { SidebarFill.hoverColor
      } else { nil }
    guard let fill, let context = NSGraphicsContext.current?.cgContext else { return }
    context.addPath(.continuousRoundedRect(bounds, cornerRadius: M.cornerRadius))
    context.setFillColor(fill.cgColor)
    context.fillPath()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }

  override func setFrameSize(_ newSize: NSSize) {
    super.setFrameSize(newSize)
    needsDisplay = true
  }

  /// Looks where the pointer is.
  func followPointer() { hover.update() }

  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    hover.update()
  }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    hover.update()
  }

  override func viewDidHide() {
    super.viewDidHide()
    hover.update()
  }

  // MARK: The row's click and drag

  /// Where the press on the row began, until it's a drag.
  private var pressPoint: NSPoint?

  /// The row's, but for its buttons.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit is NSButton ? hit : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override var mouseDownCanMoveWindow: Bool { false }

  override func mouseDown(with event: NSEvent) {
    if event.modifierFlags.contains(.control) {
      if let menu = menu(for: event) { NSMenu.popUpContextMenu(menu, with: event, for: self) }
      return
    }
    pressPoint = event.locationInWindow
    isPressed = true
  }

  override func mouseDragged(with event: NSEvent) {
    guard isFinished, let start = pressPoint else { return }
    let point = event.locationInWindow
    guard hypot(point.x - start.x, point.y - start.y) > M.dragDistance else { return }
    pressPoint = nil
    guard let url = findFile() else {
      isPressed = false
      return
    }
    let item = NSDraggingItem(pasteboardWriter: url as NSURL)
    item.setDraggingFrame(bounds, contents: snapshot())
    onHold(true)
    beginDraggingSession(with: [item], event: event, source: self)
  }

  override func mouseUp(with event: NSEvent) {
    let opens = pressPoint != nil && isFinished && bounds.contains(convert(event.locationInWindow, from: nil))
    pressPoint = nil
    isPressed = false
    if opens { open() }
  }

  /// The whole row on the pointer's fill, for the drag's image.
  func snapshot() -> NSImage? {
    guard let bitmap = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
    isDrawnForDrag = true
    symbolButton.alphaValue = 0
    cacheDisplay(in: bounds, to: bitmap)
    symbolButton.alphaValue = 1
    isDrawnForDrag = false
    let image = NSImage(size: bounds.size)
    image.addRepresentation(bitmap)
    return image
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  ) -> NSDragOperation {
    context == .outsideApplication ? [.copy, .generic] : .copy
  }

  /// The row stays pressed, and the list open, until the drop.
  func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
    isPressed = false
    hover.update()
    onHold(false)
  }

  // MARK: The menu

  /// What can be done with the download now. A finished one's file that's gone since
  /// the list opened leaves nothing, and the row leaves the list.
  private func menuGroups() -> [[DownloadMenu.Item]] {
    download.map { DownloadMenu.groups(for: $0, file: findFile()) } ?? []
  }

  override func menu(for event: NSEvent) -> NSMenu? {
    let groups = menuGroups().map { group in
      group.map { item in MenuBuilder.Entry.action(item.title) { [weak self] in self?.run(item) } }
    }
    return groups.isEmpty ? nil : MenuBuilder.menu(Array(groups.joined(separator: [.separator])))
  }

  override func willOpenMenu(_ menu: NSMenu, with event: NSEvent) {
    super.willOpenMenu(menu, with: event)
    isMenuOpen = true
    onHold(true)
  }

  override func didCloseMenu(_ menu: NSMenu, with event: NSEvent?) {
    super.didCloseMenu(menu, with: event)
    isMenuOpen = false
    onHold(false)
  }

  // MARK: Accessibility

  /// The parts VoiceOver reads, joined.
  private var spokenText: String { [fileName, status.stringValue].joined(separator: ", ") }

  private var progress: Double? {
    if case .progress(let progress) = download.map(DownloadsLogic.picture(of:)) { return progress }
    return nil
  }

  override func isAccessibilityElement() -> Bool { true }
  override func isAccessibilityEnabled() -> Bool { true }
  override func accessibilityChildren() -> [Any]? { [] }
  nonisolated override func accessibilityHitTest(_ point: NSPoint) -> Any? { self }

  /// A progress indicator while it downloads, a button with a file to open, and
  /// text otherwise.
  override func accessibilityRole() -> NSAccessibility.Role? {
    progress != nil ? .progressIndicator : isFinished ? .button : .staticText
  }

  override func accessibilityLabel() -> String? { progress != nil || isFinished ? spokenText : nil }

  override func accessibilityValue() -> Any? {
    if let progress { return NSNumber(value: progress) }
    return isFinished ? nil : spokenText
  }

  override func accessibilityFrame() -> NSRect {
    window.map { $0.convertToScreen(convert(bounds, to: nil)) } ?? .zero
  }

  override func accessibilityPerformPress() -> Bool {
    guard isFinished else { return false }
    open()
    return true
  }

  /// What the row's menu and its button do, for VoiceOver, which doesn't see
  /// them. Only Retry isn't in the menu.
  override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
    var actions = menuGroups().joined().map { item in action(item.title) { $0.run(item) } }
    if control == .retry { actions.insert(action(symbolButton.help) { $0.runSymbolButton() }, at: 0) }
    return actions.isEmpty ? nil : actions
  }

  private func action(_ name: String, _ run: @escaping @MainActor (DownloadRowView) -> Void)
    -> NSAccessibilityCustomAction
  {
    NSAccessibilityCustomAction(name: name) { [weak self] in
      MainActor.assumeIsolated { if let self { run(self) } }
      return true
    }
  }
}

/// A row's Cancel, Retry or Show in Finder: its glyph alone, in a box that takes a
/// fill while the pointer is over the row. It remembers which of them it was when a
/// press began, which its row compares with what it is at the click.
final class RowSymbolButton: IconButton {
  enum Symbol: Equatable {
    case cancel, retry, showInFinder

    /// The button of a row that offers one thing.
    init?(_ control: DownloadsLogic.Control) {
      switch control {
      case .cancel: self = .cancel
      case .retry: self = .retry
      case .showInFinder: self = .showInFinder
      case .none: return nil
      }
    }

    fileprivate var name: String {
      switch self {
      case .cancel: "xmark"
      case .retry: "arrow.clockwise"
      case .showInFinder: "magnifyingglass"
      }
    }

    var help: String {
      switch self {
      case .cancel:
        String(
          localized: "Cancel", bundle: #bundle,
          comment: "Tooltip of the button that cancels a download in the sidebar's downloads list.")
      case .retry:
        String(
          localized: "Retry", bundle: #bundle,
          comment: "Tooltip of the button on a failed download, in the sidebar's downloads list. Resumes it.")
      case .showInFinder:
        String(
          localized: "Show in Finder", bundle: #bundle,
          comment: "Tooltip of the button on a finished download, in the sidebar's downloads list, and a download's menu item.")
      }
    }
  }

  private(set) var symbol = Symbol.cancel
  /// What it was as the press under way began.
  var pressedSymbol: Symbol?

  init() {
    typealias M = Metrics.DownloadsList
    super.init(
      glyph: .symbol(Symbol.cancel.name, size: M.buttonGlyphSize, weight: .regular),
      size: NSSize(width: M.buttonSize, height: M.buttonSize))
    foreground = DownloadsInk.statusColor
  }

  func show(_ symbol: Symbol) {
    self.symbol = symbol
    glyph = .symbol(symbol.name, size: Metrics.DownloadsList.buttonGlyphSize, weight: .regular)
    help = symbol.help
  }

  override func pressChanged() {
    if isPressed { pressedSymbol = symbol }
  }
}
