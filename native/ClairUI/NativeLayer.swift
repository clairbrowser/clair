// Copyright 2026 The Clair Authors
// You can use, redistribute, and/or modify this source code under
// the terms of the GPL-3.0 license that can be found in the LICENSE file.

import AppKit
import ClairHost
import Foundation
import os

/// The running native layer. Chromium starts it once per launch, and it keeps
/// the host for as long as the app runs.
final class NativeLayer {
  static let logger = Logger(subsystem: "com.clairbrowser.clair", category: "ClairUI")

  /// The layer Chromium started, if it has.
  private(set) static var current: NativeLayer?

  let host: any ClairHost

  /// Every Space and its tabs, as the host reports them (add-spaces D10).
  let spaces: SpacesModel

  /// Sparkle, once the layer is running inside Clair.app.
  private(set) var updates: UpdateController?

  /// The About window behind "About Clair", once the layer is running inside
  /// Clair.app.
  private(set) var about: AboutWindowController?

  /// The Settings window behind Settings…, once the layer is running inside
  /// Clair.app.
  private(set) var settings: SettingsWindowController?

  /// The menu bar's Extensions menu.
  private(set) var extensionsMenu: ExtensionsMenu?

  /// The menu bar's Spaces menu (add-spaces D8).
  private(set) var spacesMenu: SpacesMenu?
  /// Clair's items in the Tab and View menus (add-pinned-tabs-and-favorites
  /// D11).
  private(set) var pinsMenu: PinsMenu?
  /// Split view's menu bar items (add-split-view D9).
  private(set) var splitMenu: SplitMenu?
  /// The Tabs menu (add-tab-switcher-and-tabs-menu D5).
  private(set) var tabsMenu: TabsMenu?
  /// The Help menu's links (add-help-menu-links D3).
  private(set) var helpMenu: HelpMenu?
  /// View › Hide Sidebar's target (add-localization-support D14).
  let sidebarMenu = SidebarMenuTarget()
  /// View › Hide Toolbar's target (add-page-toolbar D8).
  let toolbarMenu = ToolbarMenuTarget()
  /// View › Hide Toolbar, which onboarding holds back: its last screen makes
  /// the same choice.
  private(set) var toolbarItem: NSMenuItem?
  /// Clair › Import from Another Browser… (add-browser-import D9).
  private(set) var importMenu: ImportMenu?

  /// Onboarding's window, which the engine asks for on a first run
  /// (add-onboarding D2, D7).
  let onboarding: OnboardingWindowController

  init(host: any ClairHost) {
    self.host = host
    spaces = SpacesModel(host: host)
    onboarding = OnboardingWindowController(host: host)
    onboarding.onFinish = { [onboardingMenus] in onboardingMenus.end() }
  }

  /// Runs what only makes sense inside the app: not in a unit test's process,
  /// whose main bundle isn't Clair.
  private func startInApp() {
    guard Bundle.main.bundleIdentifier == "com.clairbrowser.clair" else {
      return
    }
    let about = AboutWindowController(host: host, info: AboutInfo(bundle: .main, host: host))
    about.install(in: NSApp.mainMenu)
    self.about = about
    let settings = SettingsWindowController(host: host, spaces: spaces)
    settings.install(in: NSApp.mainMenu)
    self.settings = settings
    MainMenuTitles.apply(to: NSApp.mainMenu)
    MainMenuTitles.addCopyURL(to: NSApp.mainMenu)
    let importMenu = ImportMenu(host: host)
    importMenu.install(in: NSApp.mainMenu)
    self.importMenu = importMenu
    let extensionsMenu = ExtensionsMenu()
    extensionsMenu.install(in: NSApp.mainMenu)
    self.extensionsMenu = extensionsMenu
    let spacesMenu = SpacesMenu(spaces: spaces)
    spacesMenu.install(in: NSApp.mainMenu)
    self.spacesMenu = spacesMenu
    // add-pinned-tabs-and-favorites D11.
    let pinsMenu = PinsMenu()
    pinsMenu.install(in: NSApp.mainMenu)
    self.pinsMenu = pinsMenu
    let splitMenu = SplitMenu()
    splitMenu.install(in: NSApp.mainMenu)
    self.splitMenu = splitMenu
    // Hide Sidebar, then Hide Toolbar, at the top of the View menu, above
    // the pins' and split view's items.
    if MainMenuTitles.addSidebarItem(to: NSApp.mainMenu, target: sidebarMenu) == nil {
      NativeLayer.logger.error("The main menu has no View menu; View › Hide Sidebar and Hide Toolbar aren't added")
    }
    toolbarItem = MainMenuTitles.addToolbarItem(to: NSApp.mainMenu, target: toolbarMenu)
    // add-tab-switcher-and-tabs-menu D5: in place of Chromium's Tab menu,
    // which the engine deleted, just after Spaces (add-help-menu-links D1).
    let tabsMenu = TabsMenu()
    tabsMenu.install(in: NSApp.mainMenu, after: spacesMenu.menu)
    self.tabsMenu = tabsMenu
    let helpMenu = HelpMenu(host: host)
    if !helpMenu.install(in: NSApp.helpMenu) {
      NativeLayer.logger.error("The main menu has no Help menu; its links aren't added")
    }
    self.helpMenu = helpMenu

    let updates = UpdateController(host: host, configuration: .current)
    updates.holdsSilentRelaunch = { [onboarding] in onboarding.isShowing }
    updates.start()
    self.updates = updates
  }

  /// What the menu bar holds back while onboarding shows (add-onboarding D8).
  let onboardingMenus = OnboardingMenuGuard()

  /// Shows onboarding's window, or brings it forward (add-onboarding D2).
  func showOnboarding() {
    if !onboarding.isShowing {
      var items = Array((helpMenu?.items ?? [:]).values)
      if let importMenu {
        items.append(importMenu.item)
      }
      if let toolbarItem {
        items.append(toolbarItem)
      }
      onboardingMenus.begin(in: NSApp.mainMenu, items: items)
    }
    onboarding.show()
  }

  /// Whether onboarding shows, so menus and silent relaunches hold back
  /// (add-onboarding D8).
  var isOnboardingShowing: Bool { onboarding.isShowing }

  /// Starts the native layer with Chromium's host. A second call keeps the
  /// first layer and its host.
  @discardableResult
  static func start(host: any ClairHost) -> NativeLayer {
    if let current {
      logger.error("ClairUI was started twice; keeping the first host")
      return current
    }
    let layer = NativeLayer(host: host)
    current = layer
    layer.startInApp()
    // adopt-idiomatic-appkit-window D9 and D12.
    ObservationCheck.runAtLaunch()
    LayoutCheck.start()
    logger.info(
      "ClairUI started with Chromium \(host.chromiumVersion, privacy: .public) (ungoogled-chromium \(host.ungoogledChromiumVersion, privacy: .public))"
    )
    return layer
  }
}
