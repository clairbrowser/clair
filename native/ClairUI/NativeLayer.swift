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

  /// The layer Chromium started, if it has. Only `start(host:)` sets it, and
  /// the tests that started one clear it: a window takes the running layer's
  /// records, and another test's window would show theirs.
  static var current: NativeLayer?

  let host: any ClairHost

  /// Every Space and its tabs, as the host reports them.
  let spaces: SpacesModel

  /// The protected media message: the services, the sites it's off for and
  /// where it has shown.
  let protectedMedia: ProtectedMediaModel

  /// The websites in developer mode.
  let developerMode: DeveloperModeModel
  /// The capture of a whole page that's running, in whichever window.
  let pageCaptures = PageCaptures()

  /// Which filter lists are on, and the sites nothing is blocked on.
  let contentBlocking: ContentBlockingModel

  /// The pages' colours, which their toolbars take.
  let pageColors = PageColors()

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

  /// The menu bar's Spaces menu.
  private(set) var spacesMenu: SpacesMenu?
  /// Clair's items in the Tab and View menus.
  private(set) var pinsMenu: PinsMenu?
  /// Split view's menu bar items.
  private(set) var splitMenu: SplitMenu?
  /// The Tabs menu.
  private(set) var tabsMenu: TabsMenu?
  /// The Help menu's links.
  private(set) var helpMenu: HelpMenu?
  /// Help › Troubleshooting.
  private(set) var troubleshootingMenu: TroubleshootingMenu?
  /// The sidebar's backups.
  let backups: SidebarBackups
  /// Sync with iCloud, once the layer is running inside Clair.app.
  private(set) var sync: SyncController?
  /// File › Blank Window's target.
  let blankWindowMenu: BlankWindowMenuTarget
  /// File › Blank Window, which onboarding holds back.
  private(set) var blankWindowItem: NSMenuItem?
  /// View › Hide Sidebar's target.
  let sidebarMenu = SidebarMenuTarget()
  /// View › Hide Toolbar's target.
  let toolbarMenu = ToolbarMenuTarget()
  /// View › Developer › Turn On Developer Mode for This Site's target.
  let developerModeMenu = DeveloperModeMenuTarget()
  /// File › Capture Full Page's target.
  let pageCaptureMenu = PageCaptureMenuTarget()
  /// View › Hide Toolbar, which onboarding holds back: its last screen makes
  /// the same choice.
  private(set) var toolbarItem: NSMenuItem?
  /// Clair › Import from Another Browser….
  private(set) var importMenu: ImportMenu?
  /// Clair › Export Clair Data….
  private(set) var exportMenu: ExportMenu?

  /// Clair's settings, for an export and an import of them.
  let settingsStore: ClairSettingsStore

  /// Onboarding's window, which the engine asks for on a first run.
  let onboarding: OnboardingWindowController

  init(host: any ClairHost) {
    self.host = host
    blankWindowMenu = BlankWindowMenuTarget(host: host)
    spaces = SpacesModel(host: host)
    backups = SidebarBackups(host: host)
    protectedMedia = ProtectedMediaModel(
      sites: ProtectedMediaSites(environment: ProcessInfo.processInfo.environment),
      preference: ProtectedMediaPreference(), siteOf: { host.site(for: $0) })
    developerMode = DeveloperModeModel(
      preference: DeveloperModePreference(), siteOf: { host.site(for: $0) }, isLocal: { host.isLocal($0) })
    contentBlocking = ContentBlockingModel(host: host, spaces: spaces)
    let settingsStore = ClairSettingsStore(host: host, developerMode: developerMode)
    self.settingsStore = settingsStore
    onboarding = OnboardingWindowController(
      host: host, contentBlocking: contentBlocking, applySettings: { settingsStore.apply($0) })
    onboarding.onFinish = { [onboardingMenus] in onboardingMenus.end() }
  }

  /// Runs what only makes sense inside the app: not in a unit test's process,
  /// whose main bundle isn't Clair.
  private func startInApp() {
    guard Bundle.main.bundleIdentifier == "com.clairbrowser.clair" else {
      return
    }
    pageColors.followAppearance(of: NSApp)
    let about = AboutWindowController(host: host, info: AboutInfo(bundle: .main, host: host))
    about.install(in: NSApp.mainMenu)
    self.about = about
    let testFolder = FolderTransport.folder(
      environment: ProcessInfo.processInfo.environment,
      isNonOfficial: Bundle.main.object(forInfoDictionaryKey: UpdateConfiguration.nonOfficialPackageKey) as? Bool == true)
    let sync = SyncController(
      host: host, transport: testFolder.map { FolderTransport(folder: $0) } ?? CloudKitTransport(), backups: backups,
      isSupported: testFolder != nil || CloudKitTransport.isSupported)
    sync.hasWindow = { BrowserWindowController.hasRegularWindow }
    sync.openWindow = {
      if BrowserWindowController.hasRegularWindow { return true }
      return await withCheckedContinuation { continuation in
        MenuDialog.openWindow { continuation.resume(returning: $0 != nil) }
      }
    }
    self.sync = sync
    Task { await sync.start() }
    let settings = SettingsWindowController(
      host: host, spaces: spaces, contentBlocking: contentBlocking, sync: sync)
    settings.install(in: NSApp.mainMenu)
    self.settings = settings
    MainMenuTitles.apply(to: NSApp.mainMenu)
    MainMenuTitles.addCopyURL(to: NSApp.mainMenu)
    blankWindowItem = MainMenuTitles.addBlankWindow(to: NSApp.mainMenu, target: blankWindowMenu)
    if blankWindowItem == nil {
      NativeLayer.logger.error("The main menu has no New Window; File › Blank Window isn't added")
    }
    let importMenu = ImportMenu(host: host, applySettings: { [settingsStore, settings] imported in
      settingsStore.apply(imported)
      settings.refresh()
    })
    importMenu.install(in: NSApp.mainMenu)
    self.importMenu = importMenu
    let exportMenu = ExportMenu(host: host) { [settingsStore] in settingsStore.current }
    exportMenu.install(after: importMenu.item)
    self.exportMenu = exportMenu
    let extensionsMenu = ExtensionsMenu()
    extensionsMenu.install(in: NSApp.mainMenu)
    self.extensionsMenu = extensionsMenu
    let spacesMenu = SpacesMenu(spaces: spaces)
    spacesMenu.install(in: NSApp.mainMenu)
    self.spacesMenu = spacesMenu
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
    if developerModeMenu.install(in: NSApp.mainMenu) == nil {
      NativeLayer.logger.error("The View menu has no Developer menu; its developer mode item isn't added")
    }
    if pageCaptureMenu.install(in: NSApp.mainMenu) == nil {
      NativeLayer.logger.error("The File menu has no Print item; File › Capture Full Page isn't added")
    }
    // In place of Chromium's Tab menu, which the engine deleted, just after
    // Spaces.
    let tabsMenu = TabsMenu()
    tabsMenu.install(in: NSApp.mainMenu, after: spacesMenu.menu)
    self.tabsMenu = tabsMenu
    let helpMenu = HelpMenu(host: host)
    if !helpMenu.install(in: NSApp.helpMenu) {
      NativeLayer.logger.error("The main menu has no Help menu; its links aren't added")
    }
    self.helpMenu = helpMenu
    let troubleshootingMenu = TroubleshootingMenu(backups: backups)
    troubleshootingMenu.install(in: NSApp.helpMenu)
    self.troubleshootingMenu = troubleshootingMenu
    backups.start()

    let updates = UpdateController(host: host, configuration: .current)
    updates.holdsSilentRelaunch = { [onboarding] in onboarding.isShowing }
    updates.start()
    self.updates = updates
  }

  /// What the menu bar holds back while onboarding shows.
  let onboardingMenus = OnboardingMenuGuard()

  /// Shows onboarding's window, or brings it forward.
  func showOnboarding() {
    if !onboarding.isShowing {
      var items = Array((helpMenu?.items ?? [:]).values)
      if let troubleshootingMenu {
        items.append(troubleshootingMenu.restoreItem)
      }
      if let importMenu {
        items.append(importMenu.item)
      }
      if let exportMenu {
        items.append(exportMenu.item)
      }
      if let toolbarItem {
        items.append(toolbarItem)
      }
      if let blankWindowItem {
        items.append(blankWindowItem)
      }
      onboardingMenus.begin(in: NSApp.mainMenu, items: items)
    }
    onboarding.show()
  }

  /// Whether onboarding shows, so menus and silent relaunches hold back.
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
    layer.contentBlocking.start()
    ObservationCheck.runAtLaunch()
    LayoutCheck.start()
    logger.info(
      "ClairUI started with Chromium \(host.chromiumVersion, privacy: .public) (ungoogled-chromium \(host.ungoogledChromiumVersion, privacy: .public))"
    )
    return layer
  }
}
