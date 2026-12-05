// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// Which of the toolbar's groups a page header shows (add-page-toolbar D4,
/// add-split-view D9).
enum PageHeaderContent: Equatable {
  /// The tab's toolbar: everything, with the split button at the trailing
  /// end.
  case tab
  /// A Peek's: back, forward, reload, the link icon and the host.
  case peek
  /// A split's pane's header: the sidebar toggle with `toggle` (the leading
  /// pane's, while the toolbar preference is on), back, forward, the link
  /// icon, the host and ×; with `expanded`, while the pane is focused or
  /// under the pointer, also reload, the split button, site controls, pinned
  /// extensions and indicators.
  case pane(leading: Bool, toggle: Bool, expanded: Bool)

  /// The leading controls that always show before reload.
  var leadingCount: Int {
    switch self {
    case .tab: 3
    case .peek: 2
    case .pane(_, let toggle, _): toggle ? 3 : 2
    }
  }
  var showsSidebarToggle: Bool { leadingCount == 3 }
  var showsReload: Bool {
    if case .pane(_, _, let expanded) = self { return expanded }
    return true
  }
  private var showsAll: Bool {
    switch self {
    case .tab: true
    case .peek: false
    case .pane(_, _, let expanded): expanded
    }
  }
  var showsSiteControls: Bool { showsAll }
  var showsExtensions: Bool { showsAll }
  var showsIndicators: Bool { showsAll }
  var showsSplitButton: Bool { showsAll }
  var showsClose: Bool {
    if case .pane = self { return true }
    return false
  }
  /// The trailing controls that always show, from the trailing edge: ×, the
  /// split button and the site controls, as each shows.
  var trailingFixedCount: Int {
    (showsClose ? 1 : 0) + (showsSplitButton ? 1 : 0) + (showsSiteControls ? 1 : 0)
  }

  var identifier: String {
    switch self {
    case .tab: "clair.toolbar"
    case .peek: "clair.peekToolbar"
    case .pane(let leading, _, _): "clair.paneToolbar.\(leading ? 0 : 1)"
    }
  }
}

/// Which page header a toolbar host shows: a page's, which is a split's pane
/// while split, or a Peek's.
enum PageHeaderSlot: Equatable {
  /// The card of a split's pane by its index; the first is the single
  /// page's card outside a split.
  case pane(Int)
  case peek
}

/// The toolbar's coordinate space, which its hosting view's is.
let toolbarCoordinateSpace = "clair.toolbar"

/// Records a control's frame for `AnchorResolver`, in the toolbar's
/// coordinate space (add-page-toolbar D6). The sidebar's AppKit controls
/// report their own (migrate-sidebar-to-appkit D22).
struct AnchorFramesKey: PreferenceKey {
  static let defaultValue: [AnchorControl: CGRect] = [:]
  static func reduce(value: inout [AnchorControl: CGRect], nextValue: () -> [AnchorControl: CGRect]) {
    value.merge(nextValue()) { $1 }
  }
}

extension View {
  func anchorFrame(_ control: AnchorControl) -> some View {
    modifier(AnchorFrameReporter(control: control))
  }
}

private struct AnchorFrameReporter: ViewModifier {
  let control: AnchorControl

  func body(content: Content) -> some View {
    content.background(
      GeometryReader { proxy in
        Color.clear.preference(
          key: AnchorFramesKey.self, value: [control: proxy.frame(in: .named(toolbarCoordinateSpace))])
      })
  }
}

/// How fast hover backgrounds and buttons fade in the SwiftUI views that
/// remain: the toolbar and the Site Control Center (`HoverTracker`'s views
/// fade at `IconButtonView.hoverFade`).
let sidebarHoverFade = Animation.easeOut(duration: 0.15)

/// The toolbar's fills (add-page-toolbar D4): Arc's fixed grey, and the line
/// over the page's top row, about 5% black.
enum ToolbarFill {
  static let background = NSColor(name: "clair.toolbar") { appearance in
    appearance.isDark ? NSColor(white: 0.17, alpha: 1) : NSColor(white: 238 / 255, alpha: 1)
  }
  static let line = NSColor(name: "clair.toolbarLine") { appearance in
    appearance.isDark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.05)
  }
  /// The host's background under the pointer.
  static func hostHover(_ scheme: ColorScheme) -> Color {
    scheme == .dark ? Color.white.opacity(0.1) : Color.black.opacity(0.07)
  }
}

/// The toolbar above a page (add-page-toolbar D2, D4): the sidebar's browser
/// controls, moved. Its blank areas move the window and act as a title bar
/// whatever the window dragging preference, and right-clicking them, or the
/// host, offers Copy URL and Hide Toolbar.
struct PageToolbar: View {
  let model: BrowserWindowModel
  let slot: PageHeaderSlot
  weak var actions: (any SidebarActions)?

  @State private var width: CGFloat = 0
  @State private var isHostHovered = false
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// What the toolbar shows: a page's toolbar, a split's pane's header,
  /// expanded while focused or under the pointer, or a Peek's.
  var content: PageHeaderContent {
    switch slot {
    case .peek: return .peek
    case .pane(let index):
      guard let split = model.shownSplit else { return .tab }
      return .pane(
        leading: index == 0, toggle: model.headerPolicy.togglePane == index,
        expanded: split.focusedIndex == index || model.hoveredPane == index)
    }
  }

  /// The pane's tab while split, or nil.
  private var paneTabID: TabID? {
    guard case .pane(let index) = slot, let split = model.shownSplit else { return nil }
    return split.paneIDs[index]
  }

  /// Whether the pane isn't the focused one: its controls focus it first.
  private var isOtherPane: Bool {
    guard case .pane(let index) = slot, let split = model.shownSplit else { return false }
    return split.focusedIndex != index
  }

  /// Runs `action` on the pane's tab: the pane is focused first, and the
  /// bubble it opens attaches to the header, not the sidebar.
  private func onPane(_ action: @escaping () -> Void) -> () -> Void {
    { [weak actions] in
      if isOtherPane, let paneTabID { actions?.focusPane(paneTabID) }
      model.usedSidebarControls = false
      action()
    }
  }

  /// Copies the URL of the pane's tab, or the active tab's.
  private func copyURL() {
    if let paneTabID { actions?.copyURL(of: paneTabID) } else { actions?.copyURL() }
  }

  /// The pane's history menu, which focuses it first so the menu and what
  /// it navigates are the pane's.
  private func historyMenu(_ direction: HistoryDirection) -> HistoryMenuBuilder? {
    onPane {}()
    return actions?.historyMenu(direction)
  }

  /// The tab whose state the toolbar shows: the parent page's behind a Peek,
  /// or the Peek's own, or the pane's.
  private var tab: (any ClairTab)? {
    switch slot {
    case .peek: return model.peekTab
    case .pane(let index): return model.shownSplit == nil ? model.toolbarTab : model.paneTab(index)
    }
  }

  var body: some View {
    let content = self.content
    let tab = self.tab
    let display = URLDisplay.text(for: tab)
    let hostText = display ?? URLDisplay.placeholder
    let notSecure = URLDisplay.showsNotSecure(for: tab)
    let indicators =
      content.showsIndicators ? URLFieldView.indicatorSymbols.filter { tab?.indicators.contains($0.0) == true } : []
    let extensions = content.showsExtensions ? model.pinnedExtensionActions : []
    let layoutContent = ToolbarArrangement.Content(
      leadingCount: content.leadingCount, hasReload: content.showsReload, hasLink: display != nil,
      hasNotSecure: notSecure, hostWidth: ToolbarArrangement.hostWidth(for: hostText),
      trailingFixedCount: content.trailingFixedCount, extensionCount: extensions.count,
      indicatorCount: indicators.count)
    let arrangement = ToolbarArrangement(width: width, content: layoutContent)
    // The trailing slots, from the edge: ×, then the split button, then the
    // site controls (add-split-view D9).
    let closeSlot = 0
    let splitSlot = content.showsClose ? 1 : 0
    let siteSlot = splitSlot + (content.showsSplitButton ? 1 : 0)
    ToolbarLayout(content: layoutContent) {
      leadingControls(content: content, tab: tab, arrangement: arrangement)
      if arrangement.notSecure != nil {
        Image(systemName: "lock.slash.fill")
          .font(.system(size: 11))
          .foregroundStyle(Color.red)
          .frame(width: ToolbarArrangement.notSecureWidth, height: ToolbarArrangement.hostHeight)
          .tooltip(
            String(
              localized: "Site is not secure", bundle: #bundle,
              comment: "Tooltip of the red open-lock icon in the toolbar, shown when the page isn't served securely."))
          .accessibilityLabel(
            String(
              localized: "Site is not secure", bundle: #bundle,
              comment: "Tooltip of the red open-lock icon in the toolbar, shown when the page isn't served securely."))
          .accessibilityIdentifier("clair.notSecure")
          .toolbarRole(.notSecure)
      }
      host(text: hostText, isPlaceholder: display == nil)
        .toolbarRole(.host)
      if arrangement.link != nil {
        IconButton(
          systemImage: "link",
          help: String(
            localized: "Copy URL", bundle: #bundle,
            comment: "Toolbar button and toolbar context menu item. Copies the page's address."),
          shortcut: ["⇧", "⌘", "C"], size: 22,
          height: Metrics.IconButton.toolbarHeight, glyphSize: Metrics.IconButton.toolbarLinkGlyph
        ) { copyURL() }
          .accessibilityIdentifier("clair.copyURL")
          .toolbarRole(.link)
      }
      ForEach(Array(indicators.enumerated()), id: \.element.0.rawValue) { index, element in
        let (indicator, symbol, label) = element
        IconButton(
          systemImage: symbol, help: label, height: Metrics.IconButton.toolbarHeight, glyphSize: Metrics.IconButton.toolbarIndicatorGlyph,
          glyphWeight: .regular, foreground: .red
        ) {
          onPane { actions?.showSiteControls(indicator: indicator) }()
        }
        .anchorFrame(.indicator(indicator.rawValue))
        .toolbarRole(.indicator(index))
        .transition(.opacity)
      }
      ForEach(Array(extensions.enumerated()), id: \.element.extensionID) { index, action in
        if arrangement.extensions.indices.contains(index), arrangement.extensions[index] != nil {
          ToolbarExtensionButton(
            action: action, contextMenu: { actions?.contextMenu(forExtension: action.extensionID) }
          ) { onPane { actions?.runExtension(action.extensionID, pinned: true) }() }
            .anchorFrame(.extensionAction(action.extensionID))
            .toolbarRole(.pinnedExtension(index))
            .transition(.opacity)
        }
      }
      if content.showsSiteControls {
        siteControls(enabled: tab != nil)
          .toolbarRole(.trailingFixed(siteSlot))
          .transition(.opacity)
      }
      if content.showsSplitButton {
        splitButton(tab: tab)
          .toolbarRole(.trailingFixed(splitSlot))
          .transition(.opacity)
      }
      if content.showsClose, let paneTabID {
        IconButton(
          systemImage: "xmark",
          help: String(
            localized: "Close tab", bundle: #bundle,
            comment: "Tooltip of a tab's × button, in the sidebar or a split view. Closes that tab."),
          shortcut: ["⌘", "W"], height: Metrics.IconButton.toolbarHeight,
          glyphSize: Metrics.IconButton.toolbarGlyph
        ) { actions?.close(tab: paneTabID) }
          .accessibilityIdentifier("clair.closePane")
          .toolbarRole(.trailingFixed(closeSlot))
      }
    }
    // Showing another split, or none, swaps the header at once: the fade is
    // only for the controls of the split already shown.
    .transaction(value: model.shownSplit?.paneIDs) { $0.animation = nil }
    // The other pane's controls fade in and out as the pointer comes and
    // goes, as Arc's do (add-split-view, "Controls of the other pane").
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.15), value: content)
    .frame(maxWidth: .infinity)
    .frame(height: ToolbarArrangement.height)
    .background { background }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .environment(\.isWindowKey, model.isWindowKey)
    .coordinateSpace(name: toolbarCoordinateSpace)
    .onPreferenceChange(AnchorFramesKey.self) { frames in
      MainActor.assumeIsolated {
        if case .pane(let index) = slot {
          actions?.toolbarControlFramesChanged(frames, pane: index)
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(
      slot == .peek
        ? String(
          localized: "Peek toolbar", bundle: #bundle,
          comment: "VoiceOver label of the toolbar above a Peek, the preview of a link opened over the page.")
        : (content == .tab
          ? String(
            localized: "Toolbar", bundle: #bundle,
            comment: """
              The toolbar above the page: VoiceOver's name for it, and its choice in Settings › General › Location \
              bar.
              """)
          : String(
            localized: "Pane toolbar", bundle: #bundle,
            comment: "VoiceOver label of the toolbar above one page of a split view.")))
    .accessibilityIdentifier(content.identifier)
  }

  /// The split button: Split with Tab on a single page, the pane's moves in
  /// a split (add-split-view D9).
  private func splitButton(tab: (any ClairTab)?) -> some View {
    let tabID = paneTabID ?? tab?.tabID ?? ClairTabIDNone
    let entries =
      paneTabID != nil
      ? SplitLogic.paneMenu(isLeading: slot == .pane(0))
      : SplitLogic.singlePageMenu(shown: tabID, today: model.tabs)
    let favicons = Dictionary(model.allTabs.map { ($0.tabID, $0) }, uniquingKeysWith: { first, _ in first })
    return SplitButton(entries: entries, icon: { favicons[$0]?.favicon }) { entry in
      if isOtherPane { actions?.focusPane(tabID) }
      switch entry {
      case .tab(let other, _): actions?.split(tab: tabID, with: other, side: .trailing)
      case .newTab: actions?.splitWithNewTab(tabID)
      case .moveLeft, .moveRight: actions?.swapSplit(of: tabID)
      case .separateTabs: actions?.separateSplit(of: tabID)
      case .closeThisTab: actions?.close(tab: tabID)
      case .heading, .separator: break
      }
    }
  }

  /// The sidebar toggle, back, forward and reload, at their slots.
  @ViewBuilder
  private func leadingControls(content: PageHeaderContent, tab: (any ClairTab)?, arrangement: ToolbarArrangement)
    -> some View
  {
    // An unfocused pane's button follows its own page (add-split-view D9).
    let reloadStop = model.reloadStop.mode
    let isLoading = isOtherPane ? tab?.isLoading == true : reloadStop.visible == .stop
    let canReload = tab != nil && (isOtherPane || reloadStop.isEnabled)
    let canGoBack = tab?.canGoBack ?? false
    let canGoForward = tab?.canGoForward ?? false
    let first = content.showsSidebarToggle ? 1 : 0
    if content.showsSidebarToggle {
      // Clair keeps the toggle first, with the sidebar shown or hidden, as
      // Dia does (dia-reference/).
      IconButton(
        systemImage: "sidebar.left",
        help: model.sidebar.isHidden
          ? String(
            localized: "Show sidebar", bundle: #bundle,
            comment: "Tooltip of the toolbar button that shows the hidden sidebar.")
          : String(
            localized: "Hide sidebar", bundle: #bundle,
            comment: "Tooltip of the toolbar button that hides the sidebar."),
        shortcut: ["⌘", "S"], height: Metrics.IconButton.toolbarHeight, glyphSize: Metrics.IconButton.toolbarGlyph
      ) { actions?.toggleSidebar() }
        .accessibilityIdentifier("clair.hideSidebar")
        .toolbarRole(.leading(0))
    }
    IconButton(
      systemImage: "arrow.left",
      help: String(
        localized: "Go back", bundle: #bundle,
        comment: "Tooltip of the toolbar's back button. Goes to the previous page in the tab's history."),
      shortcut: ["⌘", "["], isEnabled: canGoBack,
      height: Metrics.IconButton.toolbarHeight, glyphSize: Metrics.IconButton.toolbarGlyph
    ) {
      onPane { actions?.goBack() }()
    }
    .historyMenu { historyMenu(.back) }
    .accessibilityIdentifier("clair.back")
    .toolbarRole(.leading(first))
    IconButton(
      systemImage: "arrow.right",
      help: String(
        localized: "Go forward", bundle: #bundle,
        comment: "Tooltip of the toolbar's forward button. Goes to the next page in the tab's history."),
      shortcut: ["⌘", "]"], isEnabled: canGoForward,
      height: Metrics.IconButton.toolbarHeight, glyphSize: Metrics.IconButton.toolbarGlyph
    ) {
      onPane { actions?.goForward() }()
    }
    .historyMenu { historyMenu(.forward) }
    .accessibilityIdentifier("clair.forward")
    .toolbarRole(.leading(first + 1))
    if arrangement.reload != nil {
      ReloadButton(
        isLoading: isLoading,
        help: isLoading
          ? String(
            localized: "Stop loading this page", bundle: #bundle,
            comment: "Tooltip of the toolbar's Stop button, shown while the page loads.")
          : String(
            localized: "Reload this page", bundle: #bundle, comment: "Tooltip of the toolbar's Reload button."),
        shortcut: isLoading ? ["esc"] : ["⌘", "R"],
        // The focused pane's Reload/Stop timing; an unfocused pane's follows
        // its page.
        onHover: { hovering in if !hovering || !isOtherPane { actions?.reloadButtonHovered(hovering) } }
      ) {
        if isOtherPane, let paneTabID { actions?.reloadOrStop(pane: paneTabID) } else { actions?.reloadOrStop() }
      }
      .disabled(!canReload)
      // A tap on the button isn't one on what's around it, as `IconButton`'s.
      .gesture(TapGesture())
      .accessibilityIdentifier("clair.reload")
      .toolbarRole(.reload)
      .transition(.opacity)
    }
  }

  /// The host, as the URL field shows it, with Arc's rounded background
  /// under the pointer. A click opens the command bar.
  private func host(text: String, isPlaceholder: Bool) -> some View {
    Text(text)
      .font(.system(size: ToolbarArrangement.hostFontSize, weight: .medium))
      .lineLimit(1)
      .truncationMode(.tail)
      .foregroundStyle(isPlaceholder ? Color.secondary : Color.primary.opacity(0.75))
      .padding(.horizontal, ToolbarArrangement.hostPadding)
      .frame(height: ToolbarArrangement.hostHeight)
      .background(
        ToolbarFill.hostHover(colorScheme).opacity(isHostHovered ? 1 : 0), in: .rect(cornerRadius: 6))
      .contentShape(Rectangle())
      .onHover { hovering in withAnimation(sidebarHoverFade) { isHostHovered = hovering } }
      .onTapGesture { onPane { actions?.editURL() }() }
      .overlay(RowClickCatcher(onMiddleClick: {}, menuItems: menuItems(canCopy: !isPlaceholder)))
      .accessibilityElement()
      .accessibilityLabel(text)
      .accessibilityAddTraits(.isButton)
      .accessibilityIdentifier("clair.urlField")
  }

  /// The site-controls button, always shown, with the Site Control Center
  /// hanging below it.
  private func siteControls(enabled: Bool) -> some View {
    @Bindable var model = model
    return IconButton(
      systemImage: "slider.horizontal.2.square",
      help: String(
        localized: "Site Control Center", bundle: #bundle,
        comment: """
          Tooltip of the toolbar button that opens the Site Control Center, the page's extensions and site settings.
          """),
      isEnabled: enabled,
      height: Metrics.IconButton.toolbarHeight, glyphSize: Metrics.IconButton.toolbarSiteControlsGlyph,
      glyphWeight: .regular
    ) {
      onPane { model.isSiteControlCenterOpen = true }()
    }
    // A click while the popover is open only closes it (arc-site-control-center
    // design D2).
    .allowsHitTesting(!model.isSiteControlCenterOpen)
    // Only the focused pane's button holds the popover (add-split-view D9),
    // unless it was opened from the sidebar's URL field.
    .popover(
      isPresented: isOtherPane || model.bubblesInSidebar ? .constant(false) : $model.isSiteControlCenterOpen,
      arrowEdge: .bottom
    ) {
      SiteControlCenter(model: model, actions: actions) { model.isSiteControlCenterOpen = false }
    }
    .anchorFrame(.siteControls)
    .accessibilityIdentifier("clair.siteControls")
  }

  /// Arc's grey, which moves the window, zooms it on a double-click, and
  /// offers the toolbar's menu.
  private var background: some View {
    ZStack {
      Color(nsColor: ToolbarFill.background)
      TitleBarArea { actions?.titleBarDoubleClicked() }
      RowClickCatcher(onMiddleClick: {}, menuItems: menuItems(canCopy: URLDisplay.text(for: tab) != nil))
    }
  }

  /// The toolbar's context menu: Copy URL and Hide Toolbar, as in Arc.
  private func menuItems(canCopy: Bool) -> [MenuBuilder.Entry] {
    let paneTabID = self.paneTabID
    return Self.menuItems(
      canCopy: canCopy, showsToolbar: model.showsToolbar,
      copy: { [weak actions] in
        if let paneTabID { actions?.copyURL(of: paneTabID) } else { actions?.copyURL() }
      },
      hide: { [weak actions] in actions?.setToolbarShown(false) })
  }

  /// Copy URL when there's one to copy, and Hide Toolbar only while the
  /// preference is on: a split's pane headers show with it off, and hiding
  /// them would do nothing.
  static func menuItems(
    canCopy: Bool, showsToolbar: Bool, copy: @escaping () -> Void, hide: @escaping () -> Void
  ) -> [MenuBuilder.Entry] {
    var items: [MenuBuilder.Entry] = []
    if canCopy {
      items.append(
        .action(
          String(
            localized: "Copy URL", bundle: #bundle,
            comment: "Toolbar button and toolbar context menu item. Copies the page's address."),
          copy))
    }
    if showsToolbar {
      if !items.isEmpty { items.append(.separator) }
      items.append(.action(ToolbarPreference.menuTitle(isOn: true), hide))
    }
    return items
  }
}
