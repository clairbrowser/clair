// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import SwiftUI
import UniformTypeIdentifiers

/// What the pinned rows, the favorites and the rename field ask the window
/// to do (add-pinned-tabs-and-favorites design D11).
@MainActor
protocol PinActions: AnyObject {
  /// Selects a pinned tab or favorite, opening its pinned URL if it isn't.
  func openPin(_ pinID: PinID)
  /// Pins a Today tab at the bottom of the pinned section, or makes it the
  /// last favorite.
  func pin(tab: TabID)
  func pinToFavorites(tab: TabID)
  func pinToFavorites(pin: PinID)
  func unpin(_ pinID: PinID)
  func removePin(_ pinID: PinID)
  /// The − button and Close Tab: closes the page and keeps the pin.
  func closeKeepingPin(_ pinID: PinID)
  func returnToPinnedURL(_ pinID: PinID)
  func replacePinnedURL(_ pinID: PinID)
  func editPinnedURL(_ pinID: PinID)
  func copyLink(ofPin pinID: PinID)
  func duplicate(pin pinID: PinID)
  func setMuted(_ muted: Bool, pin pinID: PinID)
  func movePin(_ pinID: PinID, toSpace spaceID: SpaceID)
  /// Turns a row's title into a field.
  func beginRenaming(_ rename: RowRename)
  /// The field closed: Return keeps `change`, anything else cancels.
  func endRenaming(_ row: RowRename.Row, change: PinsLogic.NameChange)
  /// The favorite's "Rename Tab…" dialog.
  func renameFavorite(_ pinID: PinID)
  func clearToday()
  func togglePinnedSection()
  func dismissFavoritesHint()
  /// A row or tile dropped somewhere it moves to.
  func drop(_ item: SidebarDragItem, on target: SidebarDropTarget)

  // Folders (add-tab-folders design D4, D6 to D8, D11); New Folder is a
  // SpaceActions call.
  /// Tabs › New Folder…: asks for the name first.
  func newFolderWithDialog()
  /// A click on the folder's row.
  func toggleFolder(_ folderID: FolderID)
  /// Close This Folder.
  func closeTabs(inFolder folderID: FolderID)
  func turnFolderIntoSpace(_ folderID: FolderID)
  func duplicateFolder(_ folderID: FolderID)
  func moveFolder(_ folderID: FolderID, toSpace spaceID: SpaceID)
  /// Asks first when it has tabs.
  func deleteFolder(_ folderID: FolderID)
}

// MARK: Dragging between sections (design D5, D11)

/// What a row or tile carries while dragged.
enum SidebarDragItem: Equatable {
  case tab(TabID)
  case pin(PinID)
  /// A folder, which moves only within its Space's pinned section
  /// (add-tab-folders D4).
  case folder(FolderID)

  /// Its own type, so a page's text or link dropped on the sidebar is
  /// ignored. It's text, which `package.sh` declares too: a list row dragged
  /// with a type that's only data carries a file promise instead, which no
  /// drop outside the list, such as the favorites, accepts.
  static let type = UTType(exportedAs: "com.clairbrowser.clair.sidebar-item", conformingTo: .utf8PlainText)

  var payload: String {
    switch self {
    case .tab(let tabID): "tab:\(tabID)"
    case .pin(let pinID): "pin:\(pinID)"
    case .folder(let folderID): "folder:\(folderID)"
    }
  }

  nonisolated init?(payload: String) {
    if payload.hasPrefix("tab:"), let tabID = TabID(payload.dropFirst(4)) {
      self = .tab(tabID)
    } else if payload.hasPrefix("pin:") {
      self = .pin(String(payload.dropFirst(4)))
    } else if payload.hasPrefix("folder:") {
      self = .folder(String(payload.dropFirst(7)))
    } else {
      return nil
    }
  }

  func itemProvider() -> NSItemProvider {
    let provider = NSItemProvider()
    let data = Data(payload.utf8)
    provider.registerDataRepresentation(forTypeIdentifier: Self.type.identifier, visibility: .ownProcess) {
      completion in
      completion(data, nil)
      return nil
    }
    return provider
  }

  /// Reads the item a provider carries, on the main actor.
  static func load(from providers: [NSItemProvider], then done: @escaping @MainActor (SidebarDragItem) -> Void) {
    guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type.identifier) }) else {
      return
    }
    _ = provider.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
      guard let data, let payload = String(data: data, encoding: .utf8), let item = SidebarDragItem(payload: payload)
      else { return }
      Task { @MainActor in done(item) }
    }
  }
}

/// Where a dragged row or tile lands.
enum SidebarDropTarget: Equatable {
  /// At this index among the Space's pinned items, pinned tabs and folders.
  case pinned(Int)
  /// At this index among a folder's pinned tabs (add-tab-folders D4, D5).
  case folder(FolderID, Int)
  case today(Int)
  case favorites(Int)
  /// On the middle of a tab's row, the Today tab's (`.tab`) or the pinned
  /// tab's (`.pin`): a split of the two, the dropped tab on `side`
  /// (migrate-sidebar-to-appkit D9).
  case split(onto: SidebarDragItem, side: SplitSide)
}

/// Takes a row or tile dropped on a view for one place, such as the Space
/// header for the end of the pinned section: a move, so the pointer shows no
/// "+".
struct PinningDropDelegate: DropDelegate {
  let isEnabled: Bool
  let target: SidebarDropTarget
  @Binding var isTargeted: Bool
  weak var actions: (any SidebarActions)?

  func validateDrop(info: DropInfo) -> Bool { isEnabled }

  func dropEntered(info: DropInfo) { isTargeted = true }

  func dropExited(info: DropInfo) { isTargeted = false }

  func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

  func performDrop(info: DropInfo) -> Bool {
    isTargeted = false
    let actions = actions
    let target = target
    SidebarDragItem.load(from: info.itemProviders(for: [SidebarDragItem.type])) { item in
      actions?.drop(item, on: target)
    }
    return true
  }
}

// MARK: Favorites (favorites spec, design D11)

/// The favorites grid between the URL field and the Space header: tiles of
/// equal size in rows of at most four, the selected one white with a ring in
/// its icon's colour.
struct FavoritesGrid: View {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?

  @State private var width: CGFloat = SidebarState.defaultWidth
  /// Where a tile being dragged over the grid would land, which the tiles
  /// make room for.
  @State private var dropIndex: Int?

  var body: some View {
    // A favorited split is one tile (add-split-view D10).
    let favorites = model.favoriteItems
    let room = dropIndex.map { min($0, favorites.count) }
    let layout = FavoritesLayout(count: favorites.count + (room == nil ? 0 : 1), width: width)
    let highlighted = model.highlightedTab
    ZStack(alignment: .topLeading) {
      ForEach(Array(favorites.enumerated()), id: \.offset) { index, item in
        let slot = room.map { index >= $0 ? index + 1 : index } ?? index
        let frame = layout.frame(of: slot)
        Group {
          if let split = item.split {
            SplitRows.favorite(split, model: model, actions: actions)
              .onDrag { SidebarDragItem.pin(split.pins.first?.pinID ?? "").itemProvider() }
          } else if let pin = item.pin {
            FavoriteTile(
              pin: pin, tab: model.tab(ofPin: pin), peek: peek(of: pin),
              isSelected: pin.tabID != ClairTabIDNone && pin.tabID == highlighted, isWindowKey: model.isWindowKey,
              isShown: pin.tabID != ClairTabIDNone && pin.tabID == highlighted, actions: actions
            )
          }
        }
        .id(PinsLogic.itemID(item))
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
      }
    }
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .frame(height: layout.height, alignment: .topLeading)
    .animation(.snappy(duration: 0.15), value: room)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .overlay {
      FavoritesDropArea(
        slot: { [width] in FavoritesLayout(count: favorites.count, width: width).dropIndex(at: $0) },
        tileSize: { [width] in FavoritesLayout(count: favorites.count + 1, width: width).frame(of: $0).size },
        icons: { [model] in model.icons(of: $0) },
        onTarget: { [$dropIndex] in $dropIndex.wrappedValue = $0 },
        onDrop: { [actions] item, slot in actions?.drop(item, on: .favorites(slot)) })
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("clair.favorites")
  }

  private func peek(of pin: any ClairPin) -> (any ClairTab)? {
    guard let tab = model.tab(ofPin: pin), tab.peekID != ClairTabIDNone else { return nil }
    return model.pinTabs[tab.peekID]
  }
}

/// One favorite: its icon centred on a tinted tile, white with a ring while
/// the window shows it, and its Peek's favicon as a badge.
struct FavoriteTile: View {
  let pin: any ClairPin
  let tab: (any ClairTab)?
  let peek: (any ClairTab)?
  let isSelected: Bool
  let isWindowKey: Bool
  let isShown: Bool
  weak var actions: (any SidebarActions)?

  @State private var isHovered = false
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    let icon = PinsLogic.icon(of: pin, tab: tab)
    ZStack {
      RoundedRectangle(cornerRadius: Metrics.FavoriteTile.cornerRadius, style: .continuous)
        .fill(PinFill.tile(colorScheme, hovered: isHovered, selected: isSelected))
      if isSelected {
        RoundedRectangle(cornerRadius: Metrics.FavoriteTile.cornerRadius, style: .continuous)
          .strokeBorder(Color(nsColor: IconColor.ring(of: icon)), lineWidth: 2)
      }
      PinIcon(icon: icon, isLoading: tab?.isLoading == true, size: Metrics.FavoriteTile.iconSize)
    }
    .overlay(alignment: .topTrailing) {
      if let peek {
        PeekBadge(peek: peek)
          .scaleEffect(0.75)
          .offset(x: 6, y: -6)
      }
    }
    .contentShape(Rectangle())
    .onTapGesture { actions?.openPin(pin.pinID) }
    .overlay(RowClickCatcher(onMiddleClick: {}, menuItems: menuItems))
    .onHover { hovering in withAnimation(sidebarHoverFade) { isHovered = hovering } }
    .onDrag { SidebarDragItem.pin(pin.pinID).itemProvider() }
    // No tooltip: Arc shows none on a tile, renamed or not.
    .accessibilityElement()
    .accessibilityLabel(PinsLogic.title(of: pin, tab: tab))
    .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    .accessibilityIdentifier("clair.favoriteTile")
  }

  private var menuItems: [MenuBuilder.Entry] {
    let isMuted = tab?.isMuted == true
    return PinMenus.items(
      PinsLogic.favoriteMenu(isShown: isShown, isOpen: tab != nil, isMuted: isMuted), pin: pin, actions: actions)
  }
}

/// The box where favorites go while a profile has none: a dashed accent
/// border on a light accent tint, a star, "Drag to add Favorites" and a
/// dismiss ×. As the drop zone a drag opens once the box is gone
/// (show-favorites-drop-zone D3), it has no ×, a fainter border and a faint
/// white fill, and under the drag a solid border and faded contents, as in
/// Arc.
struct FavoritesHintBox: View {
  let model: BrowserWindowModel
  weak var actions: (any SidebarActions)?
  var isDropZone = false

  @State private var isTargeted = false

  /// The box as drawn, 8 pt below the URL field and 30 pt above the Space
  /// name's centre, as in Arc.
  static let height: CGFloat = 94
  static let topInset: CGFloat = 8
  static let bottomInset: CGFloat = 11.5
  /// How far above the drop zone a drag still counts as over it, as in
  /// Arc, so the zone is targeted the moment it opens
  /// (migrate-sidebar-to-appkit D13).
  static let dropZoneOvershoot: CGFloat = 10
  static let title = String(
    localized: "Drag to add Favorites", bundle: #bundle,
    comment: "Title of the box at the top of the sidebar while there are no Favorites.")
  static let message = String(
    localized: "Favorites keep your most used sites and apps close", bundle: #bundle,
    comment: "Message of the box at the top of the sidebar while there are no Favorites, below its title.")

  var body: some View {
    // Arc's, measured: a 16 pt star 11.5 pt from the top, the title centred
    // 42 pt down and the message's lines 15 pt apart, in a 94 pt box.
    VStack(spacing: 0) {
      Image(systemName: "star.fill")
        .font(.system(size: 8, weight: .bold))
        .foregroundStyle(.white)
        .frame(width: 16, height: 16)
        .background(Color.accentColor, in: .circle)
        .padding(.top, 11.5)
      Text(Self.title)
        .font(.system(size: 13, weight: .semibold))
        .padding(.top, 6.5)
      Text(Self.message)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
        .padding(.top, 3)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 16)
    // Arc fades the drop zone's contents to about half under the drag.
    .opacity(isDropZone && isTargeted ? 0.5 : 1)
    .frame(maxWidth: .infinity)
    .frame(height: Self.height)
    .background(fill, in: .rect(cornerRadius: 12, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(border, style: StrokeStyle(lineWidth: 1, dash: isDropZone && isTargeted ? [] : [4, 3]))
    }
    .overlay(alignment: .topTrailing) {
      if !isDropZone {
        IconButton(
          systemImage: "xmark",
          help: String(
            localized: "Dismiss", bundle: #bundle,
            comment: "Tooltip of the × button on the sidebar's Drag to add Favorites box. Hides the box."),
          size: 22, glyphSize: 9, glyphWeight: .bold
        ) {
          actions?.dismissFavoritesHint()
        }
        .padding(4)
        .accessibilityIdentifier("clair.favoritesHintDismiss")
      }
    }
    .overlay {
      GeometryReader { geometry in
        // Over the drop zone, Arc's drag shows a square tile (D4).
        let tileWidth = isDropZone ? FavoritesLayout.tileHeight : geometry.size.width
        let area = Self.dropArea(in: geometry.size, isDropZone: isDropZone)
        FavoritesDropArea(
          slot: { _ in 0 },
          tileSize: { _ in CGSize(width: tileWidth, height: FavoritesLayout.tileHeight) },
          icons: { [model] in model.icons(of: $0) },
          onTarget: { [$isTargeted] in $isTargeted.wrappedValue = $0 != nil },
          onDrop: { [actions] item, _ in actions?.drop(item, on: .favorites(0)) })
        .frame(width: area.width, height: area.height)
        .offset(x: area.minX, y: area.minY)
      }
    }
    .padding(.horizontal, FavoritesLayout.inset)
    .padding(.top, Self.topInset)
    .padding(.bottom, Self.bottomInset)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(isDropZone ? "clair.favoritesDropZone" : "clair.favoritesHint")
  }

  /// Where the box takes drops, in a box of `size`: the box itself, and as
  /// the drop zone, the overshoot above it too.
  static func dropArea(in size: CGSize, isDropZone: Bool) -> CGRect {
    let overshoot = isDropZone ? dropZoneOvershoot : 0
    return CGRect(x: 0, y: -overshoot, width: size.width, height: size.height + overshoot)
  }

  /// The box's accent tint, or the drop zone's white, measured in Arc:
  /// about 12 % white, and 30 % under the drag.
  private var fill: Color {
    guard isDropZone else { return Color.accentColor.opacity(isTargeted ? 0.16 : 0.08) }
    return Color.white.opacity(isTargeted ? 0.3 : 0.12)
  }

  /// The drop zone's border is about 30 % accent in Arc, fainter than the
  /// box's.
  private var border: Color { Color.accentColor.opacity(isDropZone ? 0.3 : 0.6) }
}

// MARK: The menus of pinned tabs and favorites

extension PinMenus {
  /// A pinned tab's menu, with Move to Space's submenu; a pinned split's
  /// chip's with `inSplit`.
  static func pinnedItems(
    pin: any ClairPin, tab: (any ClairTab)?, moveTargets: [any ClairSpace], actions: (any SidebarActions)?,
    inSplit: Bool = false
  ) -> [MenuBuilder.Entry] {
    let menu = PinsLogic.pinnedMenu(
      isOpen: tab != nil, isMuted: tab?.isMuted == true, canMoveToSpace: !moveTargets.isEmpty, inSplit: inSplit)
    // Move to Space's submenu, found by its command, since its title is in
    // the user's language.
    let pinID = pin.pinID
    return zip(menu, PinMenus.items(menu, pin: pin, actions: actions)).map { entry, item in
      guard entry?.command == .moveToSpace, case .action(let title, _) = item else { return item }
      return .submenu(
        title,
        moveTargets.map { space in
          let spaceID = space.spaceID
          return .action(SpacesLogic.label(of: space)) { [weak actions] in actions?.movePin(pinID, toSpace: spaceID) }
        })
    }
  }
}

/// `PeekBadgeView` for the favorite's tile, until phase 5 of
/// migrate-sidebar-to-appkit: the favicon of a tab's Peek on a small rounded
/// tile (add-peek design D4).
struct PeekBadge: View {
  let peek: any ClairTab

  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    Group {
      if let favicon = peek.favicon {
        Image(nsImage: favicon).resizable().interpolation(.high)
      } else {
        Image(systemName: "globe").resizable().foregroundStyle(.secondary)
      }
    }
    .frame(width: Metrics.PeekBadge.faviconSize, height: Metrics.PeekBadge.faviconSize)
    .frame(width: Metrics.PeekBadge.size, height: Metrics.PeekBadge.size)
    .background(
      Color.primary.opacity(colorScheme == .dark ? 0.12 : 0.07),
      in: .rect(cornerRadius: 7, style: .continuous))
    .accessibilityElement()
    .accessibilityLabel(
      peek.title.isEmpty
        ? String(
          localized: "Peek", bundle: #bundle,
          comment: "What VoiceOver reads for the badge on a tab row while a link from it is open in a Peek preview.")
        : String(
          localized: "Peek: \(peek.title)", bundle: #bundle,
          comment: """
            What VoiceOver reads for the badge on a tab row while a link from it is open in a Peek preview. The \
            placeholder is the previewed page's title.
            """))
    .accessibilityIdentifier("clair.peekBadge")
  }
}

/// A pin's icon in the SwiftUI views that still show one, the favorites and
/// the tab switcher: its favicon, a spinner while it loads without one, or a
/// globe.
struct PinIcon: View {
  let icon: NSImage?
  var isLoading = false
  let size: CGFloat

  var body: some View {
    Group {
      if isLoading && icon == nil {
        ProgressView().controlSize(.small)
      } else if let icon {
        Image(nsImage: icon).resizable().interpolation(.high).frame(width: size, height: size)
      } else {
        Image(systemName: "globe").font(.system(size: size * 0.8)).foregroundStyle(.secondary)
      }
    }
    .accessibilityElement()
    .accessibilityIdentifier("clair.tabFavicon")
  }
}

/// The context menus of pinned tabs and favorites, as `MenuBuilder` entries.
@MainActor
enum PinMenus {
  static func items(_ menu: [PinsLogic.MenuItem?], pin: any ClairPin, actions: (any SidebarActions)?)
    -> [MenuBuilder.Entry]
  {
    let pinID = pin.pinID
    return menu.map { item -> MenuBuilder.Entry in
      guard let item else { return .separator }
      guard item.isEnabled else { return .disabled(item.title) }
      switch item.command {
      case .splitWithTab:
        // Disabled while the pin's page is in a split (add-split-view D9).
        if pin.tabs.contains(where: { $0.splitPartnerID != ClairTabIDNone }) {
          return .disabledSubmenu(item.title)
        }
        return .submenu(item.title, actions?.splitWithTabItems(tab: nil, pin: pinID) ?? [])
      case .separateTabs:
        // A pinned split's, or a Today split's holding the pin's page.
        return .action(item.title) { [weak actions] in
          if let splitID = pin.pinnedSplitID {
            actions?.separatePinnedSplit(splitID)
          } else if pin.tabID != ClairTabIDNone {
            actions?.separateSplit(of: pin.tabID)
          }
        }
      case .editPinnedPage:
        return .submenu(
          item.title,
          PinsLogic.editPinnedPageMenu(pin).map { sub in
            guard sub.isEnabled else { return .disabled(sub.title) }
            return .action(sub.title) { [weak actions] in
              switch sub.command {
              case .backToPinnedURL: actions?.returnToPinnedURL(pinID)
              case .replacePinnedURL: actions?.replacePinnedURL(pinID)
              default: actions?.editPinnedURL(pinID)
              }
            }
          })
      default:
        return .action(item.title) { [weak actions] in run(item.command, pin: pin, actions: actions) }
      }
    }
  }

  private static func run(_ command: PinsLogic.MenuCommand, pin: any ClairPin, actions: (any SidebarActions)?) {
    let pinID = pin.pinID
    switch command {
    case .copyLink: actions?.copyLink(ofPin: pinID)
    case .rename:
      if pin.isFavorite {
        actions?.renameFavorite(pinID)
      } else {
        actions?.beginRenaming(RowRename(row: .pin(pinID), selectsAll: true, caret: nil))
      }
    case .duplicate: actions?.duplicate(pin: pinID)
    case .mute: actions?.setMuted(true, pin: pinID)
    case .unmute: actions?.setMuted(false, pin: pinID)
    case .pinToFavorites: actions?.pinToFavorites(pin: pinID)
    case .unpin: actions?.unpin(pinID)
    case .closeTab: actions?.closeKeepingPin(pinID)
    case .removeFavorite: actions?.removePin(pinID)
    case .pin, .editPinnedPage, .backToPinnedURL, .replacePinnedURL, .editPinnedURL, .moveToSpace, .closeTabsBelow,
      .turnIntoSpace, .deleteFolder, .splitWithTab, .separateTabs:
      break
    }
  }
}

// MARK: The selected favorite's ring (design D11)

/// The main colour of an icon: its most saturated common colour, worked out
/// once per image.
enum IconColor {
  private static let cache = NSCache<NSImage, NSColor>()

  /// The selected tile's ring: the icon's main colour, lightened about 30%
  /// toward white, as Arc's (Hacker News's orange 255 102 0 rings 254 144 93).
  static func ring(of image: NSImage?) -> NSColor {
    let main = Self.main(of: image) ?? .controlAccentColor
    return main.blended(withFraction: 0.3, of: .white) ?? main
  }

  static func main(of image: NSImage?) -> NSColor? {
    guard let image else { return nil }
    if let cached = cache.object(forKey: image) {
      return cached
    }
    guard let color = compute(image) else { return nil }
    cache.setObject(color, forKey: image)
    return color
  }

  /// Averages the pixels of each of 12 hue buckets, weighted by saturation,
  /// and takes the bucket with the most weight.
  static func compute(_ image: NSImage) -> NSColor? {
    let side = 16
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
      let context = NSGraphicsContext(bitmapImageRep: bitmap)
    else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
    NSGraphicsContext.restoreGraphicsState()
    var buckets = [(weight: CGFloat, r: CGFloat, g: CGFloat, b: CGFloat)](repeating: (0, 0, 0, 0), count: 12)
    var grey = (weight: CGFloat(0), r: CGFloat(0), g: CGFloat(0), b: CGFloat(0))
    for y in 0..<side {
      for x in 0..<side {
        guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB), color.alphaComponent > 0.5 else {
          continue
        }
        let saturation = color.saturationComponent
        let brightness = color.brightnessComponent
        if saturation < 0.2 || brightness < 0.15 {
          grey.weight += 1
          grey.r += color.redComponent
          grey.g += color.greenComponent
          grey.b += color.blueComponent
          continue
        }
        let bucket = min(Int(color.hueComponent * 12), 11)
        let weight = saturation * brightness
        buckets[bucket].weight += weight
        buckets[bucket].r += color.redComponent * weight
        buckets[bucket].g += color.greenComponent * weight
        buckets[bucket].b += color.blueComponent * weight
      }
    }
    if let best = buckets.max(by: { $0.weight < $1.weight }), best.weight > 1 {
      return NSColor(
        deviceRed: best.r / best.weight, green: best.g / best.weight, blue: best.b / best.weight, alpha: 1)
    }
    guard grey.weight > 0 else { return nil }
    return NSColor(deviceRed: grey.r / grey.weight, green: grey.g / grey.weight, blue: grey.b / grey.weight, alpha: 1)
  }
}
