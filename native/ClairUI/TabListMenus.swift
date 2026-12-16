// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost

// The context menus of the list's rows; a pinned tab's is in `PinsViews.swift`.

/// The context menus of Today tabs.
@MainActor
enum TabMenus {
  /// A Today tab's menu (sidebar spec, "Today tab menu"), with Rename… and the
  /// pin items only where the window shows pins; or a Today split's chip's
  /// with `inSplit` (add-split-view, "The split row's menu"), whose Rename…
  /// is `renameSplit`, naming the split ("Naming a split").
  static func items(
    tab: any ClairTab, canPin: Bool, moveTargets: [any ClairSpace], actions: (any WindowActions)?,
    inSplit: Bool = false, renameSplit: (() -> Void)? = nil
  ) -> [MenuBuilder.Entry] {
    let tabID = tab.tabID, isMuted = tab.isMuted
    let menu = PinsLogic.todayMenu(
      isMuted: isMuted, canMoveToSpace: !moveTargets.isEmpty, canPin: canPin, inSplit: inSplit)
    return menu.compactMap { item -> MenuBuilder.Entry? in
      guard let item else { return .separator }
      switch item.command {
      case .copyLink: return .action(item.title) { actions?.copyLink(of: tabID) }
      case .rename:
        if let renameSplit { return .action(item.title, renameSplit) }
        return .action(item.title) {
          actions?.beginRenaming(RowRename(row: .tab(tabID), selectsAll: true, caret: nil))
        }
      case .duplicate: return .action(item.title) { actions?.duplicate(tab: tabID) }
      case .mute, .unmute: return .action(item.title) { actions?.setMuted(!isMuted, tab: tabID) }
      case .pin: return .action(item.title) { actions?.pin(tab: tabID) }
      case .pinToFavorites: return .action(item.title) { actions?.pinToFavorites(tab: tabID) }
      case .moveToSpace:
        // add-spaces D7: every other Space, and no item with one Space.
        return .submenu(
          item.title,
          moveTargets.map { space in
            let spaceID = space.spaceID
            return .action(SpacesLogic.label(of: space)) { actions?.moveTab(tabID, toSpace: spaceID) }
          })
      case .closeTab: return .action(item.title) { actions?.close(tab: tabID) }
      case .closeTabsBelow: return .action(item.title) { actions?.closeTabs(below: tabID) }
      case .splitWithTab: return .submenu(item.title, actions?.splitWithTabItems(tab: tabID, pin: nil) ?? [])
      case .separateTabs: return .action(item.title) { actions?.separateSplit(of: tabID) }
      default: return nil
      }
    }
  }
}

/// The context menus of folders.
@MainActor
enum FolderMenus {
  /// The folder's menu (tab-folders spec, "Folder menu"); `canNest` is
  /// whether a folder fits in it.
  static func items(
    folder: any ClairFolder, canNest: Bool, moveTargets: [any ClairSpace], actions: (any WindowActions)?
  ) -> [MenuBuilder.Entry] {
    let folderID = folder.folderID
    let menu = PinsLogic.folderMenu(name: folder.name, canNest: canNest, canMoveToSpace: !moveTargets.isEmpty)
    return menu.map { item in
      guard let item else { return .separator }
      guard item.isEnabled else { return .disabled(item.title) }
      switch item.command {
      case .moveToSpace:
        return .submenu(
          item.title,
          moveTargets.map { space in
            let spaceID = space.spaceID
            return .action(SpacesLogic.label(of: space)) { [weak actions] in
              actions?.moveFolder(folderID, toSpace: spaceID)
            }
          })
      default:
        return .action(item.title) { [weak actions] in
          switch item.command {
          case .newNestedFolder: actions?.newNestedFolder(in: folderID)
          case .turnIntoSpace: actions?.turnFolderIntoSpace(folderID)
          case .rename: actions?.beginRenaming(RowRename(row: .folder(folderID), selectsAll: true, caret: nil))
          case .duplicate: actions?.duplicateFolder(folderID)
          case .deleteFolder: actions?.deleteFolder(folderID)
          default: break
          }
        }
      }
    }
  }
}
