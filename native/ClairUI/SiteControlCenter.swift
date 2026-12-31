// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

/// The Site Control Center's rules.
enum SiteControlCenterLogic {
  nonisolated static let columns = 4
  nonisolated static let tileWidth: CGFloat = 48
  nonisolated static let tileHeight: CGFloat = 32
  nonisolated static let spacing: CGFloat = 8

  /// Pinned extensions first, in their pinned order, then the others A to Z.
  static func ordered(_ actions: [any ClairExtensionAction]) -> [any ClairExtensionAction] {
    let others = actions.filter { !$0.isPinned }.sorted {
      $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
    return actions.filter(\.isPinned) + others
  }

  /// Whether Chromium's page info has anything to say about a URL; the same
  /// schemes as `PageInfo::IsFileOrInternalPage`.
  static func showsSiteInfo(url: URL?) -> Bool {
    guard let scheme = url?.scheme?.lowercased() else { return true }
    return !["chrome", "devtools", "view-source", "file"].contains(scheme)
  }

  /// The site whose protected media message the "Settings" section's switch
  /// is for, or nil for no switch: a known service's, or `site`, the page's
  /// own, where the user turned the message off or where it showed because the
  /// page tried to play protected media.
  static func safariSuggestionSite(
    site: String?, entry: ProtectedMediaSites.Entry?, isOff: Bool, showedForAttempt: Bool
  ) -> String? {
    if let entry { return entry.site }
    return isOff || showedForAttempt ? site : nil
  }
}

/// Where the Site Control Center's links go.
enum SiteControlCenterLink {
  static let webStore = URL(string: "https://chromewebstore.google.com/")!
  static let extensions = URL(string: "chrome://extensions")!
  static let siteSettings = URL(string: "chrome://settings/content")!
}

/// The Site Control Center's sizes: a column of 216 pt, or as wide as its
/// longest label needs; the headings, each 10 pt above what it heads; the grid
/// of 48 × 32 pt tiles, four to a row, 8 pt apart; the settings; a line; and the
/// footer, with the connection's pill at its leading end and "…" at its trailing
/// end.
enum SiteControlCenterMetrics {
  static let padding = Metrics.SiteControlsPopover.padding
  /// Between a heading and what it heads.
  static let gap: CGFloat = 10
  /// Between the grid and the next section.
  static let sectionGap: CGFloat = 15
  /// Above the line, whatever is there, and between it and the footer.
  static let lineGapAbove: CGFloat = 13
  static let lineGapBelow: CGFloat = 12
  static let footerHeight: CGFloat = 32
  /// A tile's pin badge reaches this far past its trailing and bottom edges,
  /// and so does the grid past its tiles.
  static let badgeOverhang: CGFloat = 3
  /// The pill's room each side of its lock and text, and between the two.
  static let pillPadding: CGFloat = 12
  static let pillGap: CGFloat = 6
  static let moreSize: CGFloat = 32
  /// The least width of the column the capture button, the headings, the grid,
  /// the settings, the line and the footer are in: four tiles across.
  static let columnWidth: CGFloat = 216
}

/// The popover the site-controls button opens: every extension as a tile, and
/// a footer with Chromium's page info and a menu. A new one each time it
/// opens. Its size is its content's fitting size, set before the popover shows
/// and again as the tiles change.
final class SiteControlCenterViewController: NSViewController {
  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let dismiss: () -> Void
  private var sizeEffect: ModelEffect?

  /// - Parameter dismiss: clears the model's flag, which closes the popover a
  ///   turn later; called before a tile's, the pill's or a menu item's action.
  init(model: BrowserWindowModel, actions: (any WindowActions)?, dismiss: @escaping () -> Void) {
    self.model = model
    self.actions = actions
    self.dismiss = dismiss
    super.init(nibName: nil, bundle: nil)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override func loadView() {
    let view = SiteControlCenterView(model: model, actions: actions, dismiss: dismiss)
    self.view = view
    // Before the popover reads it: a size set later shows as a jump. Then
    // again as the tiles or the settings change, a turn after the model
    // does, outside the view's layout.
    sizeEffect = ModelEffect { [weak self, weak view] in
      guard let view else { return }
      _ = view.tileCount
      _ = view.showsCapture
      _ = view.safariSuggestionSite
      _ = view.blockingSite
      _ = view.developerModeSite
      ModelEffect.untracked { self?.followContentSize() }
    }
  }

  /// The popover's size: the content's, which its constraints make.
  private func followContentSize() {
    guard let view = viewIfLoaded as? SiteControlCenterView else { return }
    let size = view.contentSize()
    if preferredContentSize != size { preferredContentSize = size }
  }

  /// The content has the keyboard, so Esc closes the popover and, with keyboard
  /// navigation on, Tab goes to its first control: the window gives it as it
  /// becomes key, or the view takes it as it appears.
  override func viewWillAppear() {
    super.viewWillAppear()
    (view as? SiteControlCenterView)?.takeFocusAsPopoverOpens(initially: true)
  }

  override func viewDidAppear() {
    super.viewDidAppear()
    (view as? SiteControlCenterView)?.takeFocusAsPopoverOpens(initially: false)
  }
}

/// The Site Control Center's content, one under the other with the same
/// padding all round: the capture button, for a page it works on, the heading, the grid, the "Settings" section while the
/// page's site has a setting, the line and the footer. It's as tall as every
/// row of the grid needs, and wider than four tiles only where what shows has a
/// longer label, as in a longer language. The grid reaches past the column and over the gap
/// below it, for the pin badges. It reads the model as it updates its
/// constraints; tiles are kept by extension, so one under the pointer keeps
/// its hover and its press as the actions change.
final class SiteControlCenterView: NSView {
  private static let headingFont = NSFont.systemFont(ofSize: 14, weight: .bold)
  static let heading = String(
    localized: "Extensions", bundle: #bundle,
    comment: "Heading of the Site Control Center, the toolbar's popover of extensions and site settings.")
  static let settings = String(
    localized: "Settings", bundle: #bundle,
    comment: "Heading in the Site Control Center, above the settings Clair keeps for the page's website.")
  static let suggestSafariTitle = String(
    localized: "Suggest Opening in Safari", bundle: #bundle,
    comment: """
      Label of a switch in the Site Control Center. While it's on, Clair says on this website that it can't play \
      its protected video or audio, and offers to open the page in Safari.
      """)
  static let developerModeTitle = String(
    localized: "Developer Mode", bundle: #bundle,
    comment: """
      Label of a switch in the Site Control Center. While it's on, the pages of this website show under a bar with \
      their full address and developer tools.
      """)
  static let blockAdsTitle = String(
    localized: "Block Ads & Trackers", bundle: #bundle,
    comment: """
      Label of a switch in the Site Control Center. Turned off, Clair blocks nothing on this website: no ads, \
      trackers or cookie banners.
      """)
  static let moreOptions = String(
    localized: "More options", bundle: #bundle,
    comment: """
      Tooltip of the … button in the Site Control Center, which opens a menu of extension and site settings.
      """)

  private let model: BrowserWindowModel
  private weak var actions: (any WindowActions)?
  private let dismiss: () -> Void

  /// Above everything, as the row of buttons in Arc's is.
  let capture = PopoverButton(symbol: "camera.viewfinder", title: PageCaptureLogic.title)
  let headingLabel = NSTextField.label(
    SiteControlCenterView.heading, font: SiteControlCenterView.headingFont, color: .labelColor)
  let grid = SiteControlCenterGridView()
  /// The settings for the page's site and the line, below the grid.
  private let lower = NSStackView()
  let settingsHeading = NSTextField.label(
    SiteControlCenterView.settings, font: SiteControlCenterView.headingFont, color: .labelColor)
  /// First, as in Arc. Every web page has this row and the next, which keep
  /// their places as the last one comes and goes.
  let developerMode = SiteSettingRowView(SiteControlCenterView.developerModeTitle)
  let blockAds = SiteSettingRowView(SiteControlCenterView.blockAdsTitle)
  let suggestSafari = SiteSettingRowView(SiteControlCenterView.suggestSafariTitle)
  /// The site the switch is for, and the page's host it showed for: a switch
  /// turned on again stays while the popover shows the same host.
  private var suggestion: (site: String, host: String?)?
  private let divider = NSBox()
  private let footer = NSView()
  let siteInfo = SiteInfoPillView()
  let more = IconButton(
    glyph: .view(MoreGlyph()),
    size: NSSize(width: SiteControlCenterMetrics.moreSize, height: SiteControlCenterMetrics.moreSize))
  /// From the grid to the settings or, without any, to the line.
  private let belowGrid: NSLayoutConstraint
  /// The heading's top, below the capture button or, without it, at the top.
  private let headingBelowCapture: NSLayoutConstraint
  private var headingAtTop: NSLayoutConstraint!
  /// What comes and goes with the page, each as wide as the column only while it
  /// shows: hidden, its label would widen the column still.
  private let fills: [(view: NSView, constraint: NSLayoutConstraint)]

  init(model: BrowserWindowModel, actions: (any WindowActions)?, dismiss: @escaping () -> Void) {
    self.model = model
    self.actions = actions
    self.dismiss = dismiss
    belowGrid = lower.topAnchor.constraint(equalTo: grid.bottomAnchor)
    headingBelowCapture = headingLabel.topAnchor.constraint(
      equalTo: capture.bottomAnchor, constant: SiteControlCenterMetrics.sectionGap)
    let column = NSLayoutGuide()
    fills = [capture, developerMode, blockAds, suggestSafari].map {
      ($0, $0.widthAnchor.constraint(equalTo: column.widthAnchor))
    }
    super.init(frame: .zero)
    addLayoutGuide(column)
    headingAtTop = headingLabel.topAnchor.constraint(
      equalTo: topAnchor, constant: SiteControlCenterMetrics.padding)
    capture.onClick = { [weak self] in
      guard let self else { return }
      self.dismiss()
      self.actions?.captureFullPage(of: self.model.activeTabID)
    }
    capture.setAccessibilityIdentifier("clair.captureFullPage")
    grid.run = { [weak self] id in
      self?.dismiss()
      self?.actions?.runExtension(id, pinned: false)
    }
    grid.setPinned = { [weak self] id, pinned in self?.actions?.setExtension(id, pinned: pinned) }
    grid.contextMenu = { [weak self] id in self?.actions?.contextMenu(forExtension: id) }
    grid.addExtension = { [weak self] in self?.open(SiteControlCenterLink.webStore) }
    siteInfo.onClick = { [weak self] in
      self?.dismiss()
      self?.actions?.showSiteControls(indicator: [])
    }
    siteInfo.setAccessibilityIdentifier("clair.siteInfo")
    // Arc's round button, filled like the tiles.
    more.cornerRadius = SiteControlCenterMetrics.moreSize / 2
    more.foreground = VibrantSymbolView.grey
    more.pressedForeground = .labelColor
    more.help = Self.moreOptions
    more.setAccessibilityIdentifier("clair.siteControlsMore")
    more.makeMenu = { [weak self] in self?.moreMenu() }
    divider.boxType = .separator
    headingLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    for view in [siteInfo, more] as [NSView] { footer.addSubview(constrained: view) }
    lower.orientation = .vertical
    lower.alignment = .leading
    lower.distribution = .fill
    lower.spacing = SiteControlCenterMetrics.gap
    settingsHeading.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    for view in [settingsHeading, developerMode, blockAds, suggestSafari, divider] as [NSView] {
      lower.addArrangedSubview(view)
    }
    lower.setCustomSpacing(SiteControlCenterMetrics.lineGapAbove, after: suggestSafari)
    for view in [settingsHeading, developerMode, blockAds, suggestSafari] as [NSView] { view.isHidden = true }
    developerMode.onChange = { [weak self] isOn in
      guard let self else { return }
      self.model.developerMode.setOn(isOn, for: self.model.activeTab?.url)
    }
    developerMode.toggle.setAccessibilityIdentifier("clair.developerMode")
    blockAds.onChange = { [weak self] isOn in
      guard let self, let site = self.blockingSite else { return }
      self.actions?.setContentBlocked(isOn, site: site)
    }
    blockAds.toggle.setAccessibilityIdentifier("clair.blockAds")
    suggestSafari.onChange = { [weak self] isOn in
      guard let self, let suggestion = self.suggestion else { return }
      self.model.protectedMedia.setOff(!isOn, for: suggestion.site)
    }
    suggestSafari.toggle.setAccessibilityIdentifier("clair.suggestSafari")
    // In the order VoiceOver reads them.
    for view in [capture, headingLabel, grid, lower, footer] as [NSView] { addSubview(constrained: view) }
    let pad = SiteControlCenterMetrics.padding
    // As narrow as its labels let it be: under their resistance, and over the
    // popover's own width, at 501, which is its last one as the rows change.
    let narrow = column.widthAnchor.constraint(equalToConstant: SiteControlCenterMetrics.columnWidth)
    narrow.priority = .init(600)
    NSLayoutConstraint.activate(
      [settingsHeading, divider].map { $0.widthAnchor.constraint(equalTo: lower.widthAnchor) }
        + [headingLabel, lower, footer].flatMap {
          [
            $0.leadingAnchor.constraint(equalTo: column.leadingAnchor),
            $0.widthAnchor.constraint(equalTo: column.widthAnchor),
          ]
        } + [
        column.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
        column.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -pad),
        column.widthAnchor.constraint(greaterThanOrEqualToConstant: SiteControlCenterMetrics.columnWidth),
        narrow,
        capture.leadingAnchor.constraint(equalTo: column.leadingAnchor),
        capture.topAnchor.constraint(equalTo: topAnchor, constant: pad),
        headingAtTop,
        grid.topAnchor.constraint(equalTo: headingLabel.bottomAnchor, constant: SiteControlCenterMetrics.gap),
        grid.leadingAnchor.constraint(equalTo: leadingAnchor, constant: pad),
        belowGrid,
        footer.topAnchor.constraint(equalTo: lower.bottomAnchor, constant: SiteControlCenterMetrics.lineGapBelow),
        footer.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -pad),
        divider.heightAnchor.constraint(equalToConstant: 1),
        footer.heightAnchor.constraint(equalToConstant: SiteControlCenterMetrics.footerHeight),
        siteInfo.leadingAnchor.constraint(equalTo: footer.leadingAnchor),
        siteInfo.topAnchor.constraint(equalTo: footer.topAnchor),
        siteInfo.bottomAnchor.constraint(equalTo: footer.bottomAnchor),
        more.trailingAnchor.constraint(equalTo: footer.trailingAnchor),
        more.centerYAnchor.constraint(equalTo: footer.centerYAnchor),
      ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  // MARK: The model

  /// The tiles, the + tile among them, as the model has them.
  var tileCount: Int { model.extensionActions.count + 1 }

  /// Whether the page can be captured, one being captured included, which the
  /// button only waits for.
  var showsCapture: Bool { model.activeTab?.canCaptureFullPage == true }

  /// The model's extensions and the active tab's connection, read where
  /// AppKit follows them: what the grid holds changes its rows.
  override func updateConstraints() {
    grid.show(SiteControlCenterLogic.ordered(model.extensionActions))
    capture.isHidden = !showsCapture
    capture.isEnabled = model.pageCaptures.running == nil
    // The one that goes goes first: both can't hold at once.
    let (holds, goes) = showsCapture ? (headingBelowCapture, headingAtTop!) : (headingAtTop!, headingBelowCapture)
    goes.isActive = false
    holds.isActive = true
    let tab = model.activeTab
    siteInfo.isHidden = !SiteControlCenterLogic.showsSiteInfo(url: tab?.url)
    siteInfo.level = tab?.securityLevel ?? .none
    showSettings()
    for fill in fills { fill.constraint.isActive = !fill.view.isHidden }
    let gap = settingsHeading.isHidden ? SiteControlCenterMetrics.lineGapAbove : SiteControlCenterMetrics.sectionGap
    // Measured from the tiles, which end short of the grid.
    belowGrid.constant = gap - SiteControlCenterMetrics.badgeOverhang
    super.updateConstraints()
  }

  /// The switches for the page's site, those it has.
  private func showSettings() {
    showBlocking()
    let url = model.activeTab?.url
    developerMode.isHidden = developerModeSite == nil
    developerMode.isOn = model.developerMode.isOn(for: url)
    let host = ProtectedMediaSites.webHost(of: url)
    if let site = safariSuggestionSite {
      suggestion = (site, host)
    } else if suggestion?.host != host {
      suggestion = nil
    }
    suggestSafari.isHidden = suggestion == nil
    if let suggestion { suggestSafari.isOn = !model.protectedMedia.offSites.contains(suggestion.site) }
    settingsHeading.isHidden = developerMode.isHidden && blockAds.isHidden && suggestSafari.isHidden
    // Above the line when it's the last row.
    lower.setCustomSpacing(
      suggestSafari.isHidden ? SiteControlCenterMetrics.lineGapAbove : SiteControlCenterMetrics.gap, after: blockAds)
  }

  /// On while something is blocked on the site; with every category off
  /// there is nothing to turn off for one site.
  private func showBlocking() {
    let blocking = model.contentBlocking
    let site = blockingSite
    blockAds.isHidden = site == nil
    guard let site else { return }
    blockAds.isEnabled = blocking.isAnyOn
    blockAds.isOn = blocking.isAnyOn && !blocking.excludedSites.contains(site)
  }

  /// The site "Developer Mode" is for: a web page's own.
  var developerModeSite: String? { model.developerMode.site(for: model.activeTab?.url) }

  /// The site "Block Ads & Trackers" is for: a web page's own.
  var blockingSite: String? { model.contentBlocking.site(for: model.activeTab?.url) }

  /// The site the switch is for, as the model has it: what else changes the
  /// content's size with the tiles.
  var safariSuggestionSite: String? {
    let url = model.activeTab?.url
    let media = model.protectedMedia
    return SiteControlCenterLogic.safariSuggestionSite(
      site: media.site(for: url), entry: media.sites.entry(for: url), isOff: media.isOff(for: url),
      showedForAttempt: media.showedForAttempt(in: model.activeTabID, url: url))
  }

  /// The content's size, laid out as the model has it.
  func contentSize() -> CGSize {
    layoutSubtreeIfNeeded()
    return fittingSize
  }

  private func open(_ url: URL) {
    dismiss()
    actions?.openInNewTab(url)
  }

  /// It has the keyboard as the popover opens, rather than its first control,
  /// which would show a focus ring before anyone pressed a key. Also with
  /// keyboard navigation off, macOS's default: Esc reaches the popover only
  /// while something in it has the keyboard. Tab doesn't stop at it.
  override var acceptsFirstResponder: Bool { true }
  override var canBecomeKeyView: Bool { false }
  override func keyDown(with event: NSEvent) {
    if !tabsThroughPopover(event) { super.keyDown(with: event) }
  }

  private func moreMenu() -> NSMenu {
    MenuBuilder.menu([
      .action(
        String(
          localized: "Manage Extensions…", bundle: #bundle,
          comment: "Site Control Center's … menu item. Opens the page that lists the installed extensions.")
      ) { [weak self] in self?.open(SiteControlCenterLink.extensions) },
      .action(
        String(
          localized: "Add Extension…", bundle: #bundle,
          comment: "Site Control Center's … menu item. Opens the Chrome Web Store to find extensions.")
      ) { [weak self] in self?.open(SiteControlCenterLink.webStore) },
      .separator,
      .action(
        String(
          localized: "All Site Settings…", bundle: #bundle,
          comment: "Site Control Center's … menu item. Opens the settings for what every website may do.")
      ) { [weak self] in self?.open(SiteControlCenterLink.siteSettings) },
    ])
  }
}

/// A setting for the page's site: its label, and the system's switch at the
/// trailing edge, which VoiceOver reads by the label. The label is whole, and
/// the popover as wide as it needs. A click on the label turns the switch as
/// one on the switch does. Disabled, it's dimmed and takes
/// neither.
final class SiteSettingRowView: NSView {
  let label: NSTextField
  let toggle = NSSwitch()
  var onChange: (Bool) -> Void = { _ in }

  var isOn: Bool {
    get { toggle.state == .on }
    set { if newValue != isOn { toggle.state = newValue ? .on : .off } }
  }

  var isEnabled: Bool {
    get { toggle.isEnabled }
    set {
      guard newValue != isEnabled else { return }
      toggle.isEnabled = newValue
      label.textColor = newValue ? .labelColor : .disabledControlTextColor
    }
  }

  init(_ title: String) {
    label = NSTextField.label(title, isElement: false, takesClicks: false)
    super.init(frame: .zero)
    label.setContentCompressionResistancePriority(.control, for: .horizontal)
    toggle.controlSize = .small
    toggle.target = self
    toggle.action = #selector(toggled)
    toggle.setAccessibilityLabel(title)
    toggle.setContentCompressionResistancePriority(.control, for: .horizontal)
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.hugsItsViewsAcross()
    // Over the popover's own height, at 501, which is its last one as it
    // changes: the row would take the room of a row that went, and keep the
    // popover tall. Under its views' own priorities, which it mustn't squeeze.
    row.setHuggingPriority(.init(600), for: .vertical)
    label.setContentHuggingPriority(.init(1), for: .horizontal)
    for view in [label, toggle] as [NSView] {
      row.addArrangedSubview(view)
      row.holds(view)
    }
    addSubview(constrained: row)
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: leadingAnchor), row.trailingAnchor.constraint(equalTo: trailingAnchor),
      row.topAnchor.constraint(equalTo: topAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  /// AppKit's switch turns for `performClick(_:)`, as an accessibility client
  /// may send, even while it's disabled.
  @objc private func toggled() {
    if isEnabled { onChange(isOn) } else { isOn.toggle() }
  }

  // MARK: The label's click

  /// The row's, but for the switch.
  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit.isDescendant(of: toggle) ? hit : self
  }

  /// Takes the press, for its release to be this view's.
  override func mouseDown(with event: NSEvent) {}

  override func mouseUp(with event: NSEvent) {
    if isEnabled, bounds.contains(convert(event.locationInWindow, from: nil)) { toggle.performClick(nil) }
  }
}

/// The grid's tiles: one for each extension, in order, then the + tile, four
/// to a row. Each cell is a tile and its badge's overhang, 51 × 35 pt, 5 pt
/// apart, so the tiles are 8 pt apart; the rows are built again only when the
/// tiles change. A tile stays in the grid, and in its window, as its place
/// changes, which would otherwise end its hover, its press and its keyboard
/// focus. A cell's `contentView` is never set to a view another cell still
/// holds, which throws.
final class SiteControlCenterGridView: NSView {
  /// A cell: a tile and its badge's overhang.
  static let cellSize = NSSize(
    width: SiteControlCenterLogic.tileWidth + SiteControlCenterMetrics.badgeOverhang,
    height: SiteControlCenterLogic.tileHeight + SiteControlCenterMetrics.badgeOverhang)

  var run: (String) -> Void = { _ in }
  var setPinned: (String, Bool) -> Void = { _, _ in }
  var contextMenu: (String) -> NSMenu? = { _ in nil }
  var addExtension: () -> Void = {}

  private(set) var tiles: [SiteControlCenterTileView] = []
  let addTile = AddExtensionTileView()
  let gridView = NSGridView()
  /// The tiles the rows were built for.
  private var built: [ObjectIdentifier]?
  /// How many times the rows were built, for tests.
  private(set) var builds = 0

  override init(frame: NSRect) {
    super.init(frame: frame)
    translatesAutoresizingMaskIntoConstraints = false
    let spacing = SiteControlCenterLogic.spacing - SiteControlCenterMetrics.badgeOverhang
    gridView.rowSpacing = spacing
    gridView.columnSpacing = spacing
    gridView.xPlacement = .leading
    gridView.yPlacement = .top
    addTile.onClick = { [weak self] in self?.addExtension() }
    addSubview(constrained: gridView)
    NSLayoutConstraint.activate([
      gridView.leadingAnchor.constraint(equalTo: leadingAnchor),
      gridView.trailingAnchor.constraint(equalTo: trailingAnchor),
      gridView.topAnchor.constraint(equalTo: topAnchor), gridView.bottomAnchor.constraint(equalTo: bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }

  /// Shows the actions in order, keeping each one's tile.
  func show(_ actions: [any ClairExtensionAction]) {
    var kept: [String: SiteControlCenterTileView] = [:]
    for tile in tiles { kept[tile.extensionID] = tile }
    var shown: [SiteControlCenterTileView] = []
    for action in actions {
      let id = action.extensionID
      let tile = kept.removeValue(forKey: id) ?? SiteControlCenterTileView(extensionID: id)
      tile.button.run = { [weak self] in self?.run(id) }
      tile.button.contextMenu = { [weak self] in self?.contextMenu(id) }
      tile.badge.onClick = { [weak self, weak tile] in
        guard let tile else { return }
        self?.setPinned(id, !tile.isPinned)
      }
      tile.show(action)
      shown.append(tile)
    }
    for tile in kept.values { tile.removeFromSuperview() }
    tiles = shown
    let ids = (shown as [NSView] + [addTile]).map(ObjectIdentifier.init)
    if built != ids {
      build()
      built = ids
    }
  }

  /// Puts the tiles and the + tile in rows of four. A view taken out of a
  /// row stays in the grid view, and so in its window, until the new rows
  /// take it; the grid's subviews are then put in the tiles' order, which is
  /// VoiceOver's.
  private func build() {
    builds += 1
    while gridView.numberOfRows > 0 { gridView.removeRow(at: 0) }
    while gridView.numberOfColumns > 0 { gridView.removeColumn(at: 0) }
    let cells: [NSView] = tiles + [addTile]
    let columns = SiteControlCenterLogic.columns
    for start in stride(from: 0, to: cells.count, by: columns) {
      let row = Array(cells[start..<min(start + columns, cells.count)])
      gridView.addRow(with: row + Array(repeating: NSGridCell.emptyContentView, count: columns - row.count))
    }
    for index in 0..<gridView.numberOfColumns { gridView.column(at: index).width = Self.cellSize.width }
    for index in 0..<gridView.numberOfRows { gridView.row(at: index).height = Self.cellSize.height }
    gridView.orderSubviews(cells)
  }
}

/// An extension in the Site Control Center: its 48 × 32 pt tile, dimmed while
/// its action is off for the tab, and its pin badge at the bottom-trailing
/// corner, solid when pinned and faint under the pointer otherwise. The
/// pointer over the tile or the badge's overhang darkens the tile and shows
/// the badge, fading over 0.15 s but under Reduce Motion. The tile at its
/// top-leading corner and the badge over its corner, by constraints; the view
/// is as big as both.
final class SiteControlCenterTileView: NSView {
  /// Measured in Arc: the badge's corner from the tile's.
  static let badgeOrigin = CGPoint(x: 37, y: 21)

  let extensionID: String
  let button: ExtensionButtonView
  let badge = PinBadgeButton()
  private(set) var isPinned = false
  /// Whether the badge shows, or is fading in.
  private var showsBadge = false
  private(set) lazy var hover = HoverTracker(self, staysWithoutKey: true) { [weak self] _ in self?.hoverChanged() }

  init(extensionID: String) {
    self.extensionID = extensionID
    button = ExtensionButtonView(extensionID: extensionID)
    super.init(frame: .zero)
    translatesAutoresizingMaskIntoConstraints = false
    badge.isHidden = true
    badge.alphaValue = 0
    for view in [button, badge] as [NSView] { addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      button.leadingAnchor.constraint(equalTo: leadingAnchor), button.topAnchor.constraint(equalTo: topAnchor),
      badge.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.badgeOrigin.x),
      badge.topAnchor.constraint(equalTo: topAnchor, constant: Self.badgeOrigin.y),
      trailingAnchor.constraint(equalTo: badge.trailingAnchor), bottomAnchor.constraint(equalTo: badge.bottomAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  var isHovered: Bool { hover.isHovered }

  func show(_ action: any ClairExtensionAction) {
    button.show(action)
    isPinned = action.isPinned
    badge.isPinned = action.isPinned
    updateBadge()
  }

  // MARK: Hover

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

  override func viewDidUnhide() {
    super.viewDidUnhide()
    hover.update()
  }

  private var animates: Bool { window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  private func hoverChanged() {
    button.setFieldHovered(hover.isHovered, animated: animates)
    updateBadge()
  }

  /// Fades the badge in or out as the pointer comes and goes. Once it's out,
  /// it's hidden, which takes it out of VoiceOver's way, unless it came back
  /// meanwhile. The fade's end is a timer's, not the animation's: a window
  /// out of sight may never run it to its end.
  private func updateBadge() {
    let shows = isPinned || hover.isHovered
    guard shows != showsBadge else { return }
    showsBadge = shows
    if shows { badge.isHidden = false }
    guard animates else {
      badge.alphaValue = shows ? 1 : 0
      badge.isHidden = !shows
      return
    }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = IconButton.hoverFade
      context.timingFunction = CAMediaTimingFunction(name: .easeOut)
      badge.animator().alphaValue = shows ? 1 : 0
    }
    guard !shows else { return }
    let timer = Timer(timeInterval: IconButton.hoverFade, repeats: false) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, !self.showsBadge else { return }
        self.badge.isHidden = true
      }
    }
    RunLoop.main.add(timer, forMode: .common)
  }
}

/// A tile's pin badge: a 14 pt circle with a leaning pin, the accent's with a
/// white pin while pinned, else faint with a grey one. Its click pins or
/// unpins the extension and leaves the popover open. On `IconButton`,
/// drawing its own circle and pin.
final class PinBadgeButton: IconButton {
  static let size = NSSize(width: 14, height: 14)
  static let pin = String(
    localized: "Pin", bundle: #bundle,
    comment: """
      Tooltip of the pin badge on an extension in the Site Control Center. Keeps its button in the toolbar.
      """)
  static let unpin = String(
    localized: "Unpin", bundle: #bundle,
    comment: """
      Tooltip of the pin badge on a pinned extension in the Site Control Center. Removes it from the toolbar.
      """)

  private let glyphView = PinBadgeGlyph()

  var isPinned = false {
    didSet {
      glyphView.isPinned = isPinned
      help = isPinned ? Self.unpin : Self.pin
    }
  }

  init() {
    super.init(glyph: .view(glyphView), size: Self.size)
    hasHoverBackground = false
    // The circle and the pin dim each on its own, in `draw(_:)`.
    showsPress = false
    cornerRadius = Self.size.height / 2
    help = Self.pin
    // Named after its image.
    setAccessibilityIdentifier("pin.fill")
  }

  override func pressChanged() {
    glyphView.isPressed = isPressed
  }

  override func drawFocusRingMask() { NSBezierPath(ovalIn: bounds).fill() }
}

/// The badge's circle and its pin, turned 45° clockwise, head up and to the
/// right, as Arc's.
private final class PinBadgeGlyph: NSView {
  private static let image = NSImage(systemSymbolName: "pin.fill", accessibilityDescription: nil)?
    .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: 8, weight: .semibold))

  var isPinned = false {
    didSet { if isPinned != oldValue { needsDisplay = true } }
  }
  var isPressed = false {
    didSet { if isPressed != oldValue { needsDisplay = true } }
  }

  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// An unpinned badge's greys are the popover's vibrant ones, as the
  /// popover's other semantic greys are; the accent and white aren't.
  override var allowsVibrancy: Bool { !isPinned }

  /// A drawing in the view's own bounds: the circle, and the pin centred on
  /// it by its alignment rectangle, then turned about its middle.
  override func draw(_ dirtyRect: NSRect) {
    guard let context = NSGraphicsContext.current?.cgContext else { return }
    let opacity = isPressed ? IconButton.pressedOpacity : 1
    let circle = isPinned ? OverlayStyle.accentColor : NSColor.primary(opacity: 0.12)
    let pin = isPinned ? NSColor.white : NSColor.secondaryLabelColor
    circle.withAlphaComponent(circle.alphaComponent * opacity).setFill()
    NSBezierPath(ovalIn: bounds).fill()
    guard let image = Self.image else { return }
    let ink = image.alignmentRect
    let size = image.size
    context.saveGState()
    context.translateBy(x: bounds.midX, y: bounds.midY)
    context.rotate(by: -.pi / 4)
    // The image's rectangle with its alignment rectangle's middle at the
    // origin.
    let rect = CGRect(x: -ink.midX, y: -ink.midY, width: size.width, height: size.height)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    image.draw(in: rect)
    pin.withAlphaComponent(pin.alphaComponent * opacity).setFill()
    rect.fill(using: .sourceAtop)
    context.endTransparencyLayer()
    context.restoreGState()
  }

  override func viewDidChangeEffectiveAppearance() {
    super.viewDidChangeEffectiveAppearance()
    needsDisplay = true
  }
}

/// The tile that ends the grid, which opens the Chrome Web Store: the tiles'
/// fill, darker under the pointer, with a grey +. On `IconButton`.
final class AddExtensionTileView: IconButton {
  static let title = String(
    localized: "Add Extension", bundle: #bundle,
    comment: """
      Tooltip of the + tile at the end of the Site Control Center's extensions. Opens the Chrome Web Store to \
      find extensions.
      """)

  private let content = FieldContent(cornerRadius: ExtensionButtonView.tileCornerRadius)

  init() {
    super.init(
      glyph: .view(content),
      size: NSSize(width: SiteControlCenterLogic.tileWidth, height: SiteControlCenterLogic.tileHeight))
    content.symbol.show("plus", size: 14, weight: .medium)
    foreground = VibrantSymbolView.grey
    hasHoverBackground = false
    // The fill and the + dim each on their own while pressed.
    showsPress = false
    cornerRadius = ExtensionButtonView.tileCornerRadius
    help = Self.title
    setAccessibilityIdentifier("clair.addExtension")
    content.showFill(hovered: false, animated: false)
  }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    content.showFill(hovered: isHovered, animated: window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }

  override func pressChanged() {
    content.isPressed = isPressed
  }

  override func isAccessibilityFocused() -> Bool { window?.firstResponder === self }

  override func drawFocusRingMask() {
    NSBezierPath(
      roundedRect: bounds, xRadius: ExtensionButtonView.tileCornerRadius, yRadius: ExtensionButtonView.tileCornerRadius
    ).fill()
  }
}

/// The footer's pill, which opens Chromium's page info and says how secure
/// Chromium rates the page: a closed lock and "Secure", the red crossed-out
/// lock (`NotSecureMark`) and "Not Secure", or, for a page it rates neither
/// way, "Site Info" alone. On the tiles' fill, darker under the pointer, with
/// 12 pt each side of what it shows, as high as the footer. On `IconButton`,
/// as big as its content.
final class SiteInfoPillView: IconButton {
  static let secure = String(
    localized: "Secure", bundle: #bundle,
    comment: """
      Button in the Site Control Center, beside a closed lock: the page came over a secure connection. Shows the \
      page's connection, cookies and permissions.
      """)
  static let notSecure = String(
    localized: "Not Secure", bundle: #bundle,
    comment: """
      Button in the Site Control Center, beside a crossed-out lock: the page's connection isn't secure. Shows the \
      page's connection, cookies and permissions.
      """)
  static let siteInfo = String(
    localized: "Site Info", bundle: #bundle,
    comment: """
      Button in the Site Control Center. Shows the page's connection, cookies and permissions. Also VoiceOver's \
      hint for the button while it reads "Secure" or "Not Secure" instead.
      """)

  private static let color = NSColor.primary(opacity: 0.85)
  private let content = FieldContent(cornerRadius: ExtensionButtonView.tileCornerRadius)
  let lock = VibrantSymbolView()
  let label = NSTextField.label(
    font: .systemFont(ofSize: 13, weight: .medium), color: SiteInfoPillView.color, isElement: false, takesClicks: false)

  /// How secure Chromium rates the page, which the lock and the text say.
  var level = SecurityLevel.none {
    didSet { if level != oldValue { showLevel() } }
  }

  init() {
    super.init(glyph: .view(content), size: .zero)
    content.symbol.isHidden = true
    // The text is whole: the pill is as wide as it and the lock.
    label.setContentCompressionResistancePriority(.control, for: .horizontal)
    // Of one colour with the text over what shows through the popover.
    lock.isVibrant = label.allowsVibrancy
    // It leaves the lock out while that's hidden.
    let row = NSStackView()
    row.orientation = .horizontal
    row.alignment = .centerY
    row.distribution = .fill
    row.spacing = SiteControlCenterMetrics.pillGap
    row.hugsItsViewsAcross()
    for view in [lock, label] as [NSView] {
      row.addArrangedSubview(view)
      row.holds(view)
    }
    content.addSubview(constrained: row)
    let padding = SiteControlCenterMetrics.pillPadding
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: padding),
      row.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -padding),
      row.centerYAnchor.constraint(equalTo: content.centerYAnchor),
      heightAnchor.constraint(equalToConstant: SiteControlCenterMetrics.footerHeight),
    ])
    hasHoverBackground = false
    showsPress = false
    cornerRadius = ExtensionButtonView.tileCornerRadius
    // It has no tooltip.
    showsTooltip = false
    content.showFill(hovered: false, animated: false)
    showLevel()
  }

  private func showLevel() {
    switch level {
    case .secure: show(Self.secure, lock: "lock.fill", color: Self.color)
    case .warning, .dangerous: show(Self.notSecure, lock: NotSecureMark.symbolName, color: NotSecureMark.color)
    default: show(Self.siteInfo)
    }
  }

  private func show(_ text: String, lock name: String? = nil, color: NSColor? = nil) {
    lock.isHidden = name == nil
    if let name {
      lock.show(name, size: 12, weight: .semibold)
      lock.contentTintColor = color
    }
    label.stringValue = text
    accessibilityText = text
    // What a click shows, where the text says something else.
    setAccessibilityHelp(text == Self.siteInfo ? nil : Self.siteInfo)
  }

  /// Its content's size, not a fixed one.
  override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric) }

  override func hoverChanged(_ isHovered: Bool) {
    super.hoverChanged(isHovered)
    content.showFill(hovered: isHovered, animated: window != nil && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
  }

  override func pressChanged() {
    content.isPressed = isPressed
    for view in [lock, label] as [NSView] { view.alphaValue = isPressed ? IconButton.pressedOpacity : 1 }
  }

  override func drawFocusRingMask() {
    NSBezierPath(
      roundedRect: bounds, xRadius: ExtensionButtonView.tileCornerRadius, yRadius: ExtensionButtonView.tileCornerRadius
    ).fill()
  }
}

/// A tile's fill, the URL field's, with a symbol in its middle in its
/// button's grey, each by constraints.
private final class FieldContent: NSView, TintedGlyph {
  private let fill: FadingFillView
  let symbol = VibrantSymbolView()

  var tint = NSColor.secondaryLabelColor {
    didSet { symbol.contentTintColor = tint }
  }
  var isPressed = false {
    didSet {
      let opacity = isPressed ? IconButton.pressedOpacity : 1
      fill.alphaValue = opacity
      symbol.alphaValue = opacity
    }
  }

  init(cornerRadius: CGFloat) {
    fill = FadingFillView(cornerRadius: cornerRadius)
    super.init(frame: .zero)
    for view in [fill, symbol] as [NSView] { addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      fill.leadingAnchor.constraint(equalTo: leadingAnchor), fill.trailingAnchor.constraint(equalTo: trailingAnchor),
      fill.topAnchor.constraint(equalTo: topAnchor), fill.bottomAnchor.constraint(equalTo: bottomAnchor),
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor), symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  func showFill(hovered: Bool, animated: Bool) {
    fill.show(SidebarFill.fieldColor(hovered: hovered), animated: animated)
  }
}

/// "…"'s glyph: the ellipsis on a circle of the tiles' fill, inside the
/// button. Its fill doesn't darken: the button's own hover background shows
/// under it.
private final class MoreGlyph: NSView, TintedGlyph {
  private let fill = FadingFillView(cornerRadius: SiteControlCenterMetrics.moreSize / 2)
  private let symbol = VibrantSymbolView()

  var tint = NSColor.secondaryLabelColor {
    didSet { symbol.contentTintColor = tint }
  }

  init() {
    super.init(frame: .zero)
    symbol.show("ellipsis", size: Metrics.IconButton.glyphSize, weight: .medium)
    fill.show(SidebarFill.fieldColor(hovered: false), animated: false)
    for view in [fill, symbol] as [NSView] { addSubview(constrained: view) }
    NSLayoutConstraint.activate([
      fill.leadingAnchor.constraint(equalTo: leadingAnchor), fill.trailingAnchor.constraint(equalTo: trailingAnchor),
      fill.topAnchor.constraint(equalTo: topAnchor), fill.bottomAnchor.constraint(equalTo: bottomAnchor),
      symbol.centerXAnchor.constraint(equalTo: centerXAnchor), symbol.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var isFlipped: Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension NSView {
  /// For a popover's content: Tab gives the keyboard to the next control that
  /// takes it, or the first when the content itself has it, and Shift+Tab to
  /// the one before, or the last, going round the ends. AppKit doesn't move it
  /// between a popover's controls on its own. Answers whether `event` was one
  /// of them.
  func tabsThroughPopover(_ event: NSEvent) -> Bool {
    let modifiers = event.modifierFlags.intersection([.shift, .command, .control, .option])
    guard event.keyCode == 48, modifiers.isEmpty || modifiers == .shift else { return false }
    func controls(in view: NSView) -> [NSView] {
      view.subviews.filter { !$0.isHidden }.flatMap { ($0.canBecomeKeyView ? [$0] : []) + controls(in: $0) }
    }
    let controls = controls(in: self)
    guard let window, !controls.isEmpty else { return false }
    let isBack = modifiers == .shift
    var next = isBack ? controls.count - 1 : 0
    if let current = controls.firstIndex(where: { $0 === window.firstResponder }) {
      next = (current + (isBack ? controls.count - 1 : 1)) % controls.count
    }
    return window.makeFirstResponder(controls[next])
  }

  /// Takes the keyboard in a popover that opens, as its content or its first
  /// control, while the view accepts it and nothing else has it.
  /// `initially`, before the popover shows, it's the window's first responder
  /// for when it's first made key, which draws a control's focus ring as the
  /// popover appears; else, as the popover appears, it takes the keyboard if
  /// the window didn't give it, and a control's ring is drawn again as the
  /// window becomes key.
  func takeFocusAsPopoverOpens(initially: Bool) {
    guard let window, acceptsFirstResponder else { return }
    window.autorecalculatesKeyViewLoop = true
    // Where it shows, before its ring is worked out: a ring drawn for a frame
    // the popover's layout then moves stays where it was drawn.
    window.contentView?.layoutSubtreeIfNeeded()
    if initially {
      window.initialFirstResponder = self
      return
    }
    if window.firstResponder !== self {
      guard window.firstResponder === window || window.firstResponder == nil, window.makeFirstResponder(self) else {
        return
      }
    }
    // The ring, drawn again now, after the popover's layout, and once the
    // window is key: one asked for earlier may not show.
    noteFocusRingMaskChanged()
    RunLoop.main.perform(inModes: [.common]) { [weak self] in
      MainActor.assumeIsolated {
        guard let self, self.window?.firstResponder === self else { return }
        self.noteFocusRingMaskChanged()
      }
    }
    guard !SystemInput.current.hasKeyboard(window) else { return }
    let observer = FocusRingRedraw(self)
    observer.token = NotificationCenter.default.addObserver(
      forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main
    ) { _ in
      MainActor.assumeIsolated { observer.redraw() }
    }
  }
}

/// Draws a control's ring again once, then stops listening.
@MainActor
private final class FocusRingRedraw {
  private weak var view: NSView?
  var token: NSObjectProtocol?

  init(_ view: NSView) {
    self.view = view
  }

  func redraw() {
    if let view, view.window?.firstResponder === view { view.noteFocusRingMaskChanged() }
    if let token { NotificationCenter.default.removeObserver(token) }
    token = nil
  }
}

/// An SF Symbol in one colour, at its own size, drawn with the vibrancy of
/// the popover it's in, as a semantic grey is: over a page that shows
/// through the popover, it darkens what's behind it rather than covering it. A colour of its own, such as the warning's
/// orange, isn't vibrant. An image view.
final class VibrantSymbolView: NSImageView {
  /// A semantic grey, for a button whose glyph this is: the icon buttons' own
  /// grey isn't one, and nearly vanishes over a page that shows through.
  static let grey = NSColor.secondaryLabelColor

  /// Whether it's drawn with vibrancy.
  var isVibrant = true {
    didSet { if isVibrant != oldValue { needsDisplay = true } }
  }

  override init(frame: NSRect) {
    super.init(frame: frame)
    imageScaling = .scaleNone
    contentTintColor = Self.grey
    translatesAutoresizingMaskIntoConstraints = false
    for orientation in [NSLayoutConstraint.Orientation.horizontal, .vertical] {
      setContentHuggingPriority(.defaultHigh, for: orientation)
      setContentCompressionResistancePriority(.control, for: orientation)
    }
    setAccessibilityElement(false)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

  override var allowsVibrancy: Bool { isVibrant }
  override func hitTest(_ point: NSPoint) -> NSView? { nil }

  /// Shows the symbol `name` at a font's size and weight.
  func show(_ name: String, size: CGFloat, weight: NSFont.Weight = .regular) {
    image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
    symbolConfiguration = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
  }
}
