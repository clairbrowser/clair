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

/// A pin's icon in the SwiftUI views that still show one, the tab switcher
/// and the page's split drop: its favicon, a spinner while it loads without
/// one, or a globe.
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
