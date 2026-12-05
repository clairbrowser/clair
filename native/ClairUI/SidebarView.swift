// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI

/// What the sidebar asks the window to do.
@MainActor
protocol SidebarActions: SpaceActions, PinActions, SplitActions {
  // Tabs.
  func activate(tab: TabID)
  func close(tab: TabID)
  func closeTabs(below tab: TabID)
  func duplicate(tab: TabID)
  func setMuted(_ muted: Bool, tab: TabID)
  func copyLink(of tab: TabID)
  func move(tab: TabID, to index: Int)
  func newTab()
  // The top row and the URL field.
  func goBack()
  func goForward()
  /// Starts the back or forward history menu, or nil when the tab can't go
  /// that way (arc-navigation-feedback design D3).
  func historyMenu(_ direction: HistoryDirection) -> HistoryMenuBuilder?
  func reloadOrStop()
  /// Reload or Stop in an unfocused pane's header, for its own page, which
  /// it focuses (add-split-view D9).
  func reloadOrStop(pane tabID: TabID)
  func reloadButtonHovered(_ hovering: Bool)
  func toggleSidebar()
  /// A double-click on the top row's empty space, as on a title bar.
  func titleBarDoubleClicked()
  func editURL()
  func copyURL()
  /// Copies `tabID`'s URL: a pane's, from its header.
  func copyURL(of tabID: TabID)
  func showSiteControls(indicator: TabIndicators)
  func openInNewTab(_ url: URL)
  // Extensions and downloads.
  func runExtension(_ extensionID: String, pinned: Bool)
  func setExtension(_ extensionID: String, pinned: Bool)
  func contextMenu(forExtension extensionID: String) -> NSMenu?
  func openDownload(_ downloadID: String)
  func showDownloadInFinder(_ downloadID: String)
  func cancelDownload(_ downloadID: String)
  func resumeDownload(_ downloadID: String)
  func keepDownload(_ downloadID: String)
  func discardDownload(_ downloadID: String)
  func downloadsListOpened()
  func openDownloadsPage()
  // Where the controls are, for Chromium's bubbles.
  func controlFramesChanged(_ frames: [AnchorControl: CGRect])
  /// The toolbar's controls, in its own coordinate space (add-page-toolbar
  /// D6).
  func toolbarControlFramesChanged(_ frames: [AnchorControl: CGRect], pane: Int)
  /// Shows or hides the toolbar in every window (add-page-toolbar D8).
  func setToolbarShown(_ shown: Bool)
  // The update banner (add-update-banners).
  /// The banner's Restart and Update, with no version alert (D2).
  func restartToUpdate()
  /// Closes "Update Complete!" in every window (D3).
  func closeUpdateComplete()
  /// Opens the running version's release page and closes the card (D6).
  func updateWhatsNewChosen()
}

/// The sidebar's coordinate space, which is its hosting view's.
let sidebarCoordinateSpace = "clair.sidebar"

/// Records a control's frame for `AnchorResolver`.
struct AnchorFramesKey: PreferenceKey {
  static let defaultValue: [AnchorControl: CGRect] = [:]
  static func reduce(value: inout [AnchorControl: CGRect], nextValue: () -> [AnchorControl: CGRect]) {
    value.merge(nextValue()) { $1 }
  }
}

extension EnvironmentValues {
  /// The coordinate space controls report their frames in: the sidebar's,
  /// or the toolbar's (add-page-toolbar D6).
  @Entry var anchorCoordinateSpace = sidebarCoordinateSpace
}

extension View {
  func anchorFrame(_ control: AnchorControl) -> some View {
    modifier(AnchorFrameReporter(control: control))
  }
}

private struct AnchorFrameReporter: ViewModifier {
  let control: AnchorControl
  @Environment(\.anchorCoordinateSpace) private var space

  func body(content: Content) -> some View {
    content.background(
      GeometryReader { proxy in
        Color.clear.preference(key: AnchorFramesKey.self, value: [control: proxy.frame(in: .named(space))])
      })
  }
}

/// The sidebar (design D12): the top row, the URL field, extensions and
/// downloads, then the "New Tab" row and the tab list.
struct SidebarView: View {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?

  /// The URL field's buttons show while the pointer is anywhere over the
  /// sidebar of the key window (design D18).
  @State private var isHovered = false
  /// The height of what's above the favorites: the top row, the URL field,
  /// the extensions and the incognito badge.
  @State private var topHeight: CGFloat = 0
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Arc's line between a list that scrolls and what's below it: 1 pt across
  /// the sidebar, about 4% black in Light Mode and 8% white in Dark Mode, as
  /// measured. It sits above the update banner while one shows.
  @ViewBuilder private var overflowLine: some View {
    if model.tabListOverflows {
      Rectangle().fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.04)).frame(height: 1)
    }
  }

  var body: some View {
    let favorites = FavoritesView.Section.of(model)
    // Arc's metrics: the top row at y+8, the URL field at y+46, the list
    // from y+90 with rows the sidebar's width less 8 pt each side.
    VStack(alignment: .leading, spacing: 0) {
      // The top row, the URL field, the pinned extensions and the incognito
      // badge (migrate-sidebar-to-appkit D20).
      SidebarTop(model: model, actions: actions, isSidebarHovered: isHovered)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { topHeight = $0 }
      // The profile's favorites, which stay put as the Spaces of the profile
      // slide under them (add-pinned-tabs-and-favorites D11). The drop zone
      // lies over the sidebar's top, and takes its room here.
      switch favorites {
      case .grid, .hint:
        Favorites(model: model, actions: actions, section: favorites)
      case .dropZone(isOpen: true):
        Color.clear.frame(height: FavoritesBoxView.sectionHeight)
      case .none, .dropZone(isOpen: false):
        EmptyView()
      }
      // The Space's header and tabs, or the New Space form, between the URL
      // field and the footer: the part that slides between Spaces
      // (add-spaces D10). The footer stays at the bottom however short the
      // list is; the space between moves the window like the rest of the
      // sidebar.
      SpacePager(model: model, actions: actions, isSidebarHovered: isHovered)
        .padding(.top, tabListTopPadding(favorites))
        .frame(maxHeight: .infinity, alignment: .top)
      // The update banner's slot, between the list and the footer; its cards
      // open upward over the list (add-update-banners D4). Later in the stack,
      // it draws above the list.
      if model.updateBanner.banner != .none {
        UpdateBannerView(banner: model.updateBanner.banner, actions: actions)
          .background(alignment: .top) { overflowLine }
          .transition(UpdateBannerView.slotTransition(reduceMotion: reduceMotion))
      }
      SidebarFooter(model: model, actions: actions)
        .overlay(alignment: .top) {
          if model.updateBanner.banner == .none { overflowLine }
        }
    }
    // The pill shows, and the complete card closes, by sliding down 15 pt and
    // fading (add-update-banners D5).
    .animation(.easeIn(duration: 0.12), value: model.updateBanner.banner == .none)
    // The explicit minimum keeps the sidebar at the width it's given; without
    // one, a child too wide to shrink widens it and the host centres the excess.
    .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    // The sidebar's empty areas move the window, as in Arc (design D18).
    .background {
      Color.clear
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
    }
    // Above the Space header, a drag opens the favorites' drop zone and a
    // drop makes the first favorite, as in Arc (show-favorites-drop-zone D1).
    .overlay(alignment: .top) {
      if case .dropZone = favorites {
        Favorites(model: model, actions: actions, section: favorites, top: topHeight)
      }
    }
    .onHover { hovering in withAnimation(sidebarHoverFade) { isHovered = hovering } }
    .environment(\.isWindowKey, model.isWindowKey)
    .coordinateSpace(name: sidebarCoordinateSpace)
    .onPreferenceChange(AnchorFramesKey.self) { frames in
      MainActor.assumeIsolated { actions?.controlFramesChanged(frames) }
    }
  }

  /// Under the URL field or the pinned extensions: the Space name's text
  /// starts 17 pt below, as in Arc, or the list 8 pt below in a guest window.
  private func tabListTopPadding(_ favorites: FavoritesView.Section) -> CGFloat {
    switch model.profileKind {
    case .incognito: 0
    // Below the favorites, or their empty box, the name's centre sits
    // 18.5 pt down, as in Arc.
    case .regular: favorites.isShown ? 2.5 : FavoritesView.openerGap
    default: 8
    }
  }
}

/// Whether the sidebar's window is key; glyphs dim when it isn't, as in Arc.
extension EnvironmentValues {
  @Entry var isWindowKey = true
}

/// How fast the sidebar's hover backgrounds and buttons fade (design D18).
let sidebarHoverFade = Animation.easeOut(duration: 0.15)

/// The sidebar's footer, as in Arc: a 50 pt band at the bottom of the sidebar,
/// with the downloads button always where Arc has its library button and the
/// plus menu at the other end, each 8 pt in from the side and 9 pt from the
/// bottom.
struct SidebarFooter: View {
  @Bindable var model: BrowserWindowModel
  weak var actions: (any SidebarActions)?

  var body: some View {
    // While the New Space form shows, the footer shows only the Spaces and a
    // dot for the new one, as in Arc.
    let creating = model.newSpaceForm != nil
    // The form's dot follows every Space's, even the only one's.
    let items =
      model.showsSpaces
      ? SpacesLogic.switcherItems(
        model.spaces.spaces, shown: model.shownSpaceID, includingOne: creating) : []
    HStack(spacing: 0) {
      DownloadsButton(progress: model.downloadProgress, hasUnseen: model.hasUnseenDownloads) {
        model.isDownloadsListOpen.toggle()
        if model.isDownloadsListOpen { actions?.downloadsListOpened() }
      }
      .anchorFrame(.downloads)
      .popover(isPresented: $model.isDownloadsListOpen, arrowEdge: .trailing) {
        DownloadsList(model: model, actions: actions)
      }
      .opacity(creating ? 0 : 1)
      .allowsHitTesting(!creating)
      // Arc's strip runs from 2 pt after the downloads button to 2 pt before
      // the plus.
      Spacer(minLength: 2)
      if !items.isEmpty || (creating && model.showsSpaces) {
        SpaceSwitcher(
          items: creating ? items.map { $0.notCurrent } : items, showsNewSpaceDot: creating, actions: actions)
        Spacer(minLength: 2)
      }
      // The plus menu (sidebar spec, "Plus menu"): Arc's also offers Easels,
      // Boosts and Split View, which Clair hasn't.
      IconMenu(
        help: String(
          localized: "New", bundle: #bundle,
          comment: "Tooltip of the + button at the bottom of the sidebar, which opens a menu of things to create.")
      ) {
        ForEach(Array(SpacesLogic.plusMenu(showsSpaces: model.showsSpaces).enumerated()), id: \.offset) { _, item in
          switch item {
          case .newSpace:
            Button(
              String(
                localized: "New Space…", bundle: #bundle,
                comment: "Item in the sidebar's + menu. Starts making a new Space.")
            ) { actions?.beginNewSpace() }
          case .newFolder:
            Button(
              String(
                localized: "New Folder", bundle: #bundle,
                comment: "Item in the sidebar's + menu. Makes a new folder among the pinned tabs.")
            ) { actions?.newFolder() }
          case .divider: Divider()
          case .newTab:
            Button(NewTabRowView.title) { actions?.newTab() }.keyboardShortcut("t", modifiers: .command)
          }
        }
      } label: {
        SymbolGlyph(systemImage: "plus", size: Metrics.Footer.glyphSize, weight: Metrics.Footer.glyphWeight)
      }
      .accessibilityIdentifier("clair.footerNew")
      .opacity(creating ? 0 : 1)
      .allowsHitTesting(!creating)
    }
    .padding(.horizontal, 8)
    .frame(height: Metrics.Footer.height)
  }
}

struct ExtensionIcon: View {
  let action: any ClairExtensionAction
  var size: CGFloat = 16

  var body: some View {
    if let icon = action.icon {
      Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
    } else {
      Image(systemName: "puzzlepiece").frame(width: size, height: size)
    }
  }
}

/// The downloads button, 32 pt as in Arc's footer, with the running
/// downloads' progress on the glyph's circle and a dot for unseen downloads.
struct DownloadsButton: View {
  let progress: Double?
  let hasUnseen: Bool
  let action: () -> Void

  @Environment(\.isWindowKey) private var isWindowKey

  var body: some View {
    IconButton(
      help: String(
        localized: "Downloads", bundle: #bundle,
        comment: "Tooltip of the downloads button at the bottom of the sidebar, which lists recent downloads."),
      action: action
    ) {
      glyph
        .frame(width: Metrics.IconButton.regular, height: Metrics.IconButton.regular)
      .overlay(alignment: .topTrailing) {
        if hasUnseen {
          Circle().fill(Color.accentColor).frame(width: 7, height: 7).padding(2)
        }
      }
    }
    .accessibilityValue(
      progress.map { Int($0 * 100).formatted(.percent) }
        ?? (hasUnseen
          ? String(
            localized: "Downloads button: New", defaultValue: "New", bundle: #bundle,
            comment: """
              What VoiceOver reads for the sidebar's downloads button while it has unseen downloads: an \
              adjective, the downloads being new.
              """)
          : ""))
    .accessibilityIdentifier("clair.downloads")
  }

  @ViewBuilder private var glyph: some View {
    if let progress {
      if #available(macOS 26, *) {
        // The symbol draws its own ring up to the progress (Variable Draw):
        // the arrow in the button's grey, the ring in the accent colour.
        Image(systemName: "arrow.down.circle", variableValue: progress)
          .symbolRenderingMode(.palette)
          .symbolVariableValueMode(.draw)
          .font(Font(NSFont.systemFont(ofSize: Metrics.Footer.glyphSize, weight: Metrics.Footer.glyphWeight)))
          .foregroundStyle(arrowColor, Color.accentColor)
      } else {
        // Variable Draw needs macOS 26, and the symbol has no variable
        // layers before it, so macOS 15 draws the progress over the ring:
        // 18 pt across with a stroke of about 1.75 pt.
        footerGlyph
          .overlay {
            Circle()
              .trim(from: 0, to: progress)
              .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, lineCap: .round))
              .rotationEffect(.degrees(-90))
              .frame(width: Metrics.Footer.glyphSize - 1.75, height: Metrics.Footer.glyphSize - 1.75)
          }
      }
    } else {
      footerGlyph
    }
  }

  private var footerGlyph: SymbolGlyph {
    SymbolGlyph(systemImage: "arrow.down.circle", size: Metrics.Footer.glyphSize, weight: Metrics.Footer.glyphWeight)
  }

  /// The palette replaces the button's grey, so the arrow dims itself.
  private var arrowColor: Color {
    Color(nsColor: isWindowKey ? .secondaryLabelColor : .tertiaryLabelColor)
  }
}

/// Recent downloads, with their actions.
struct DownloadsList: View {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if model.downloads.isEmpty {
        Text(
          "No recent downloads", bundle: #bundle,
          comment: "Shown in the popover of the sidebar's downloads button while there are no downloads."
        )
        .foregroundStyle(.secondary)
      } else {
        ForEach(model.downloads.prefix(8), id: \.downloadID) { download in
          DownloadRow(download: download, actions: actions)
        }
      }
      Divider()
      Button(
        String(
          localized: "Show All Downloads", bundle: #bundle,
          comment: "Button at the bottom of the sidebar's downloads popover. Opens the downloads page.")
      ) { actions?.openDownloadsPage() }
      .buttonStyle(.plain)
      .foregroundStyle(Color.accentColor)
    }
    .padding(12)
    .frame(width: 300)
  }
}

struct DownloadRow: View {
  let download: any ClairDownload
  weak var actions: (any SidebarActions)?

  var status: String {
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

  var body: some View {
    HStack(spacing: 8) {
      Image(systemName: download.needsDecision ? "exclamationmark.triangle.fill" : "doc")
        .foregroundStyle(download.needsDecision ? Color.orange : Color.secondary)
      VStack(alignment: .leading, spacing: 2) {
        Text(download.fileName).lineLimit(1).truncationMode(.middle)
        Text(download.warningText ?? status).font(.caption).foregroundStyle(.secondary)
        if download.state == .inProgress, download.totalBytes > 0 {
          ProgressView(value: Double(download.receivedBytes), total: Double(download.totalBytes))
        }
      }
      Spacer(minLength: 0)
      if download.needsDecision {
        Button(
          String(
            localized: "Keep", bundle: #bundle,
            comment: "Button on a download Clair warns about, in the sidebar's downloads popover. Keeps the file.")
        ) { actions?.keepDownload(download.downloadID) }
        Button(
          String(
            localized: "Delete", bundle: #bundle,
            comment: "Button or menu item that deletes the thing it's on, after confirming where the dialog says so.")
        ) { actions?.discardDownload(download.downloadID) }
      } else {
        switch download.state {
        case .inProgress, .paused:
          Button { actions?.cancelDownload(download.downloadID) } label: { Image(systemName: "xmark.circle") }
            .buttonStyle(.plain)
            .tooltip(
              String(
                localized: "Cancel", bundle: #bundle,
                comment: "Tooltip of the button that cancels a download in the sidebar's downloads list."))
        case .interrupted where download.canResume:
          Button { actions?.resumeDownload(download.downloadID) } label: { Image(systemName: "arrow.clockwise") }
            .buttonStyle(.plain)
            .tooltip(
              String(
                localized: "Retry", bundle: #bundle,
                comment: "Tooltip of the button on a failed download, in the sidebar's downloads popover. Resumes it."))
        case .complete:
          Button { actions?.showDownloadInFinder(download.downloadID) } label: { Image(systemName: "magnifyingglass") }
            .buttonStyle(.plain)
            .tooltip(
              String(
                localized: "Show in Finder", bundle: #bundle,
                comment: "Tooltip of the button on a finished download, in the sidebar's downloads popover."))
        default:
          EmptyView()
        }
      }
    }
    .contentShape(Rectangle())
    .onTapGesture {
      if download.state == .complete {
        actions?.openDownload(download.downloadID)
      }
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("clair.downloadRow")
  }
}

/// The pinned section, the divider, the "New Tab" row and the Today tabs, in
/// one list that scrolls (add-pinned-tabs-and-favorites D11), shown by an
/// AppKit table (migrate-sidebar-to-appkit D1, D18): this works out its rows
/// from the model. Rows drag between the pinned section and Today, and to
/// and from the favorites.
@MainActor
struct TabList {
  let model: BrowserWindowModel
  /// The Space whose list it is.
  var spaceID: SpaceID?
  /// The Today rows' tabs: the window's in its Space, or the Space sliding
  /// out's.
  let tabs: [any ClairTab]
  /// The pinned section's items, pinned tabs and folders.
  var items: [any ClairPinnedItem] = []
  /// Whether the pointer is over the sidebar, which shows Clear.
  var isSidebarHovered = false
  weak var actions: (any SidebarActions)?

  /// One of the list's items.
  enum Item: Identifiable {
    /// A pinned tab or a folder (add-tab-folders D4).
    case pinned(PinsLogic.PinnedRow)
    /// The divider, when it shows, and "New Tab", as one row, so the list
    /// offers no place between them.
    case boundary(showsDivider: Bool)
    case tab(any ClairTab)

    var id: String {
      switch self {
      case .pinned(let row): row.id
      case .boundary: "boundary"
      case .tab(let tab): "tab-\(tab.tabID)"
      }
    }

    /// The row's height.
    var height: CGFloat {
      if case .boundary(let showsDivider) = self { return Metrics.Row.pitch + (showsDivider ? Metrics.Divider.height : 0) }
      return Metrics.Row.pitch
    }

    /// How far its content is indented: a folder's tabs are (add-tab-folders
    /// D4).
    var indent: CGFloat {
      if case .pinned(let row) = self, row.parent != nil { return Metrics.Folder.indent }
      return 0
    }

    /// The row as `TabListChange` compares it.
    var listRow: TabListRow {
      switch self {
      case .pinned(.folder(let folder)): TabListRow(id: id, kind: .folder(folder.folderID, isOpen: folder.isOpen))
      case .pinned(let row): TabListRow(id: id, kind: row.parent.map { .inFolder($0.folderID) } ?? .pinned)
      case .boundary: TabListRow(id: id, kind: .boundary)
      case .tab: TabListRow(id: id, kind: .today)
      }
    }

    /// The row as a press sees it (migrate-sidebar-to-appkit D8).
    var pressKind: TabListPress.RowKind {
      switch self {
      case .pinned(.pin(let pin, _)): .pinnedTab(navigated: PinsLogic.isNavigatedAway(pin))
      case .pinned(.split): .pinnedSplit
      case .pinned(.folder(let folder)): .folder(showsClose: PinsLogic.hasOpenTabs(folder))
      case .boundary(let showsDivider): .boundary(dividerHeight: showsDivider ? Metrics.Divider.height : 0)
      case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone: .todaySplit
      case .tab(let tab): .todayTab(showsSpeaker: tab.isAudible || tab.isMuted)
      }
    }

    /// What a drag of the row carries, if it can be dragged.
    var dragItem: SidebarDragItem? {
      switch self {
      case .pinned(.pin(let pin, _)): .pin(pin.pinID)
      // add-split-view D10: a pinned split moves as one.
      case .pinned(.split(let split, _)): split.pins.first.map { .pin($0.pinID) }
      case .pinned(.folder(let folder)): .folder(folder.folderID)
      case .boundary: nil
      case .tab(let tab): .tab(tab.tabID)
      }
    }

    /// Whether `rename` is one of the row's: for a Today row, of its panes'
    /// tabs, or of the pins whose pages they are.
    func isRenamed(by rename: RowRename?, panes: [TabID], panePins: [PinID]) -> Bool {
      guard let row = rename?.row else { return false }
      switch (self, row) {
      case (.pinned(.pin(let pin, _)), .pin(let pinID)): return pin.pinID == pinID
      case (.pinned(.split(let split, _)), .pin(let pinID)): return split.pins.contains { $0.pinID == pinID }
      case (.pinned(.folder(let folder)), .folder(let folderID)): return folder.folderID == folderID
      case (.tab, .tab(let tabID)): return panes.contains(tabID)
      case (.tab, .pin(let pinID)): return panePins.contains(pinID)
      default: return false
      }
    }
  }

  /// What the table shows.
  var table: TabListTable {
    // A Peek has no row; its parent's row stands for both (add-peek D4).
    // Worked out once per update, not per row.
    let rows = TabListLogic.rows(tabs)
    let peeks = model.rowPeeks(in: tabs)
    let highlighted = model.highlightedTab
    let moveTargets = model.showsSpaces ? SpacesLogic.moveTargets(from: model.shownSpaceID, in: model.spaces.spaces) : []
    let collapsed = model.isPinnedSectionCollapsed
    let pinned = PinsLogic.pinnedRows(items, collapsed: collapsed, highlighted: highlighted)
    // Under the Space header, pinned tabs or not, as in Arc.
    let showsDivider = PinsLogic.showsDivider(todayRowCount: rows.count, showsPins: model.showsPins)
    let listItems: [Item] =
      pinned.map { .pinned($0) } + [.boundary(showsDivider: showsDivider)] + rows.map { .tab($0) }
    let isLive = actions != nil
    let renaming = model.renaming
    let allTabs = model.allTabs
    return TabListTable(
      space: spaceID, pinsCollapsed: collapsed,
      rows: listItems.map { item in
        TabListTable.Row(
          listRow: item.listRow, height: item.height, indent: item.indent, dropRow: dropRow(item),
          pressKind: item.pressKind, isRenaming: isRenamed(item, by: renaming, in: allTabs), dragItem: item.dragItem,
          splitPage: splitPage(of: item),
          content: content(of: item, peeks: peeks, highlighted: highlighted, moveTargets: moveTargets))
      },
      isLive: isLive,
      dragged: { item in dragged(item, in: listItems) },
      target: { place, item, draggedRow in
        target(of: place, item: item, draggedRow: draggedRow, in: listItems, pinned: pinned)
      },
      onDrop: { [weak actions] item, target in actions?.drop(item, on: target) },
      onPress: { index, _ in
        if listItems.indices.contains(index) { select(listItems[index]) }
      },
      menuItems: model.showsSpaces && isLive ? sidebarMenuItems : nil,
      onOverflow: isLive ? { [model] in model.tabListOverflows = $0 } : nil)
  }

  /// Whether the row shows a rename field. A pinned tab whose page is in a
  /// Today split shows it in both its rows.
  private func isRenamed(_ item: Item, by renaming: RowRename?, in allTabs: [any ClairTab]) -> Bool {
    guard case .tab(let tab) = item else { return item.isRenamed(by: renaming, panes: [], panePins: []) }
    let panes = TabListLogic.panes(of: tab, in: allTabs).map { [$0.leading.tabID, $0.trailing.tabID] } ?? [tab.tabID]
    // A Today split's pane holding a pinned tab's page renames the pin.
    return item.isRenamed(by: renaming, panes: panes, panePins: panes.compactMap { model.pin(ofTab: $0)?.pinID })
  }

  /// The sidebar's own menu: the Space header's.
  private var sidebarMenuItems: [MenuBuilder.Entry] {
    guard let space = model.shownSpace else { return [] }
    return SpaceHeaderView.menuItems(for: space, model: model, actions: actions)
  }

  /// Where a drop in the list goes.
  static func target(of drop: PinsLogic.ListDrop) -> SidebarDropTarget {
    switch drop {
    case .today(let index): .today(index)
    case .pinned(let index): .pinned(index)
    case .folder(let folderID, let index): .folder(folderID, index)
    }
  }

  // MARK: Drops (migrate-sidebar-to-appkit D6, D9)

  private func dropRow(_ item: Item) -> TabListDropPlace.Row {
    switch item {
    case .pinned(.pin(let pin, _)):
      TabListDropPlace.Row(
        kind: .pinnedTab, inSplit: model.tab(ofPin: pin).map { $0.splitPartnerID != ClairTabIDNone } ?? false)
    case .pinned(.split): TabListDropPlace.Row(kind: .split)
    case .pinned(.folder(let folder)): TabListDropPlace.Row(kind: .folder(isOpen: folder.isOpen))
    case .boundary: TabListDropPlace.Row(kind: .boundary)
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone: TabListDropPlace.Row(kind: .split)
    case .tab: TabListDropPlace.Row(kind: .todayTab)
    }
  }

  /// What `item` is, and the row it's dragged from, if it's listed.
  private func dragged(_ item: SidebarDragItem, in listItems: [Item]) -> (TabListDropPlace.Dragged, Int?)? {
    let row = listItems.firstIndex { listItem in
      switch (listItem, item) {
      case (.pinned(.split(let split, _)), .pin(let pinID)): split.pins.contains { $0.pinID == pinID }
      default: listItem.dragItem == item
      }
    }
    switch item {
    case .tab(let tabID):
      let tab = row.flatMap { index -> (any ClairTab)? in
        if case .tab(let tab) = listItems[index] { return tab }
        return nil
      } ?? model.allTabs.first { $0.tabID == tabID }
      return (.todayTab(inSplit: tab.map { $0.splitPartnerID != ClairTabIDNone } ?? false), row)
    case .pin(let pinID):
      guard let pin = model.spaces.pin(pinID) else { return nil }
      let inSplit =
        pin.pinnedSplitID != nil || model.tab(ofPin: pin).map { $0.splitPartnerID != ClairTabIDNone } ?? false
      return (pin.isFavorite ? .favorite(inSplit: inSplit) : .pinnedTab(inSplit: inSplit), row)
    case .folder:
      return (.folder, row)
    }
  }

  /// Where a drop at `place` goes.
  private func target(
    of place: TabListDropPlace, item: SidebarDragItem, draggedRow: Int?, in listItems: [Item],
    pinned: [PinsLogic.PinnedRow]
  ) -> SidebarDropTarget? {
    switch place {
    case .gap(let gap):
      // As `onMove` and `onInsert` placed rows: the row being moved no
      // longer counts once it's lifted.
      let boundary = 1
      let movingPinned = draggedRow.flatMap { $0 < pinned.count ? $0 : nil }
      let movingToday = draggedRow.flatMap { $0 >= pinned.count + boundary ? $0 - pinned.count - boundary : nil }
      return Self.target(
        of: PinsLogic.listDrop(
          destination: gap, rows: pinned, items: items, collapsed: model.isPinnedSectionCollapsed,
          boundaryCount: boundary, today: tabs, movingPinnedRow: movingPinned, movingTodayRow: movingToday))
    case .intoFolder(let row):
      guard case .pinned(.folder(let folder)) = listItems[row] else { return nil }
      return .folder(folder.folderID, 0)
    case .split(let row, let side):
      switch listItems[row] {
      case .pinned(.pin(let pin, _)): return .split(onto: .pin(pin.pinID), side: side)
      case .tab(let tab): return .split(onto: .tab(tab.tabID), side: side)
      default: return nil
      }
    }
  }

  // MARK: The press (migrate-sidebar-to-appkit D12)

  /// Selects the row's tab, as its click did.
  private func select(_ item: Item) {
    switch item {
    case .pinned(.pin(let pin, _)): actions?.openPin(pin.pinID)
    case .pinned(.split(let split, _)): SplitRows.open(split, actions: actions)
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone: actions?.showSplit(of: tab.tabID)
    case .tab(let tab): actions?.activate(tab: tab.tabID)
    case .pinned(.folder), .boundary: break
    }
  }

  // MARK: Rows

  /// The chip of the row's own page in the split a drop on it would make.
  private func splitPage(of item: Item) -> SplitChipPage? {
    switch item {
    case .pinned(.pin(let pin, _)):
      let tab = model.tab(ofPin: pin)
      return SplitChipPage(
        title: PinsLogic.title(of: pin, tab: tab), icon: PinsLogic.icon(of: pin, tab: tab), tab: tab, pin: pin)
    case .tab(let tab):
      return SplitChipPage(
        title: tab.name.flatMap { $0.isEmpty ? nil : $0 } ?? tab.title, icon: tab.favicon, tab: tab, pin: nil)
    default:
      return nil
    }
  }

  /// What the row's cell shows.
  private func content(
    of item: Item, peeks: [TabID: any ClairTab], highlighted: TabID, moveTargets: [any ClairSpace]
  ) -> TabListContent {
    switch item {
    case .pinned(.pin(let pin, _)):
      let tab = model.tab(ofPin: pin)
      return .pin(
        PinCell.Content(
          pin: pin, tab: tab, peek: tab.flatMap { $0.peekID != ClairTabIDNone ? model.pinTabs[$0.peekID] : nil },
          isActive: pin.tabID != ClairTabIDNone && pin.tabID == highlighted, isWindowKey: model.isWindowKey,
          moveTargets: moveTargets, rename: model.renaming?.row == .pin(pin.pinID) ? model.renaming : nil,
          actions: actions))
    case .pinned(.split(let split, _)):
      return .split(
        SplitRows.pinned(split, model: model, highlighted: highlighted, moveTargets: moveTargets, actions: actions))
    case .pinned(.folder(let folder)):
      return .folder(
        FolderCell.Content(
          folder: folder, moveTargets: moveTargets,
          rename: model.renaming?.row == .folder(folder.folderID) ? model.renaming : nil, actions: actions))
    case .boundary(let showsDivider):
      return .boundary(
        BoundaryCell.Content(
          showsDivider: showsDivider,
          showsClear: PinsLogic.showsClear(
            todayRowCount: TabListLogic.rowCount(tabs), showsPins: model.showsPins,
            isSidebarHovered: isSidebarHovered),
          isHighlighted: model.commandBar?.mode == .newTab,
          menuItems: model.showsSpaces && actions != nil ? sidebarMenuItems : nil, actions: actions))
    case .tab(let tab) where tab.splitPartnerID != ClairTabIDNone:
      // add-split-view D2: a split's row, its chips in pane order.
      return .split(
        SplitRows.today(tab, model: model, highlighted: highlighted, moveTargets: moveTargets, actions: actions))
    case .tab(let tab):
      return .tab(
        TabCell.Content(
          tab: tab, isActive: tab.tabID == highlighted, isWindowKey: model.isWindowKey,
          isIncognito: model.profileKind == .incognito, canPin: model.showsPins, peek: peeks[tab.tabID],
          moveTargets: moveTargets, rename: model.renaming?.row == .tab(tab.tabID) ? model.renaming : nil,
          actions: actions))
    }
  }
}

/// Catches middle clicks and context-menu clicks (a right click or a
/// Control-click), and lets every other click through. Opening the menu here
/// keeps the press from the list, which would otherwise ring the row.
struct RowClickCatcher: NSViewRepresentable {
  let onMiddleClick: () -> Void
  let menuItems: [MenuBuilder.Entry]
  /// A ready-made menu, used instead of `menuItems`.
  var menuProvider: (() -> NSMenu?)?

  func makeNSView(context: Context) -> CatcherView {
    let view = CatcherView()
    updateNSView(view, context: context)
    return view
  }

  func updateNSView(_ view: CatcherView, context: Context) {
    view.onMiddleClick = onMiddleClick
    view.menuItems = menuItems
    view.menuProvider = menuProvider
  }

  final class CatcherView: NSView {
    var onMiddleClick: (() -> Void)?
    var menuItems: [MenuBuilder.Entry] = []
    var menuProvider: (() -> NSMenu?)?

    override func hitTest(_ point: NSPoint) -> NSView? {
      guard let event = NSApp.currentEvent else { return nil }
      switch event.type {
      case .otherMouseDown, .otherMouseUp, .rightMouseDown, .rightMouseUp:
        return super.hitTest(point)
      case .leftMouseDown where event.modifierFlags.contains(.control):
        return super.hitTest(point)
      default:
        return nil
      }
    }

    override func otherMouseUp(with event: NSEvent) {
      if event.buttonNumber == 2 {
        onMiddleClick?()
      }
    }

    override func mouseDown(with event: NSEvent) {
      // Only a Control-click gets here.
      if let menu = makeMenu() {
        NSMenu.popUpContextMenu(menu, with: event, for: self)
      }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
      makeMenu()
    }

    private func makeMenu() -> NSMenu? {
      if let menuProvider {
        return menuProvider()
      }
      return MenuBuilder.menu(menuItems)
    }
  }
}
