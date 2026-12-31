// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.
//
// The command handling follows Chromium's BrowserNativeWidgetMac and
// ChromeCommandDispatcherDelegate (BSD-3-Clause), which reach the browser
// through Views' window bridge; a native window reaches it directly.

#import "chrome/browser/clair/window/clair_native_window.h"

#include <os/log.h>
#include <stdlib.h>


#include "base/apple/foundation_util.h"
#include "base/strings/sys_string_conversions.h"
#include "chrome/app/chrome_command_ids.h"
#import "chrome/browser/app_controller_mac.h"
#import "chrome/browser/clair/ClairHost.h"
#include "chrome/browser/clair/clair_native_layer.h"
#import "chrome/browser/clair/clair_space_tabs.h"
#import "chrome/browser/clair/window/clair_bookmarks.h"
#include "chrome/browser/clair/window/clair_browser_window.h"
#include "chrome/browser/clair/window/clair_page_capture.h"
#include "chrome/browser/clair/window/clair_peeks.h"
#include "chrome/browser/global_keyboard_shortcuts_mac.h"
#include "chrome/browser/ui/browser.h"
#include "chrome/browser/ui/browser_command_controller.h"
#include "chrome/browser/ui/browser_commands.h"
#include "chrome/browser/ui/tabs/tab_strip_model.h"
#include "chrome/grit/generated_resources.h"
#include "components/input/native_web_keyboard_event.h"
#import "ui/base/cocoa/cocoa_base_utils.h"
#import "ui/base/cocoa/user_interface_item_command_handler.h"
#include "ui/base/l10n/l10n_util.h"
#include "ui/base/window_open_disposition.h"

// Commands for the unavailable features, the bookmarks UI Clair leaves out
// and passwords and autofill. Their menu items stay hidden and disabled in a
// native window. Bookmark This Tab… stays: it is Bookmark This Page….
bool ClairIsRemovedCommand(int command) {
  switch (command) {
    case IDC_BOOKMARK_ALL_TABS:
    case IDC_SHOW_BOOKMARK_BAR:
    case IDC_SHOW_BOOKMARK_SIDE_PANEL:
    case IDC_TOGGLE_FULLSCREEN_TOOLBAR:
    case IDC_SHOW_FULL_URLS:
    case IDC_SHOW_CUSTOMIZE_CHROME_SIDE_PANEL:
    case IDC_SHOW_CUSTOMIZE_CHROME_TOOLBAR:
    case IDC_TAB_SEARCH_CLOSE:
    case IDC_CREATE_NEW_TAB_GROUP:
    case IDC_SHOW_CHROME_LABS:
    case IDC_SHOW_READING_MODE:
    case IDC_READING_LIST_MENU_SHOW_UI:
    case IDC_TOGGLE_VERTICAL_TABS:
    case IDC_TOGGLE_VERTICAL_TABS_COLLAPSE:
    case IDC_SHOW_HISTORY_SIDE_PANEL:
    // Omnibox settings, with no omnibox to apply to, and Cast.
    case IDC_SHOW_GOOGLE_LENS_SHORTCUT:
    case IDC_SHOW_AI_MODE_OMNIBOX_BUTTON:
    case IDC_SHOW_SEARCH_TOOLS:
    case IDC_ROUTE_MEDIA:
    // Passwords and autofill are off.
    case IDC_SHOW_PASSWORD_MANAGER:
    case IDC_PASSWORDS_AND_AUTOFILL_MENU:
    case IDC_SHOW_PAYMENT_METHODS:
      return true;
    default:
      return false;
  }
}

namespace {

// Whether `command` acts on the shown tab or its page, so it does nothing in a
// window that shows no tab. Chromium has its placeholder active there, and
// enables most of these for any page: the tab-state commands of
// BrowserCommandController, and those that act on the active tab whatever its
// state. Close Tab, Open Location Bar and the commands over the sidebar's rows
// aren't among them.
bool ActsOnShownTab(int command) {
  switch (command) {
    case IDC_BACK:
    case IDC_FORWARD:
    case IDC_RELOAD:
    case IDC_RELOAD_BYPASSING_CACHE:
    case IDC_RELOAD_CLEARING_CACHE:
    case IDC_STOP:
    case IDC_HOME:
    case IDC_DUPLICATE_TAB:
    case IDC_MOVE_TAB_NEXT:
    case IDC_MOVE_TAB_PREVIOUS:
    case IDC_MOVE_TAB_TO_NEW_WINDOW:
    case IDC_NEW_SPLIT_TAB:
    case IDC_WINDOW_MUTE_SITE:
    case IDC_WINDOW_PIN_TAB:
    case IDC_WINDOW_GROUP_TAB:
    case IDC_WINDOW_CLOSE_TABS_TO_RIGHT:
    case IDC_WINDOW_CLOSE_OTHER_TABS:
    case IDC_FOCUS_THIS_TAB:
    case IDC_BOOKMARK_THIS_TAB:
    case IDC_VIEW_SOURCE:
    case IDC_SAVE_PAGE:
    case IDC_PRINT:
    case IDC_BASIC_PRINT:
    case IDC_EMAIL_PAGE_LOCATION:
    case IDC_COPY_URL:
    case IDC_SHOW_TRANSLATE:
    case IDC_SEND_TAB_TO_SELF:
    case IDC_QRCODE_GENERATOR:
    case IDC_SHARING_HUB:
    case IDC_SHARING_HUB_SCREENSHOT:
    case IDC_OPEN_IN_CHROME:
    case IDC_INSTALL_PWA:
    case IDC_CREATE_SHORTCUT:
    case IDC_READING_LIST_MENU_ADD_TAB:
    case IDC_TOGGLE_REQUEST_TABLET_SITE:
    case IDC_FIND:
    case IDC_FIND_NEXT:
    case IDC_FIND_PREVIOUS:
    case IDC_CLOSE_FIND_OR_STOP:
    case IDC_ZOOM_PLUS:
    case IDC_ZOOM_NORMAL:
    case IDC_ZOOM_MINUS:
    case IDC_DEV_TOOLS:
    case IDC_DEV_TOOLS_CONSOLE:
    case IDC_DEV_TOOLS_DEVICES:
    case IDC_DEV_TOOLS_INSPECT:
    case IDC_DEV_TOOLS_TOGGLE:
      return true;
    default:
      return false;
  }
}

// Whether `event` is `item`'s key equivalent, whether or not the item is
// enabled.
bool MatchesKeyEquivalent(NSMenuItem* item, NSEvent* event) {
  if (!item.keyEquivalent.length || item.hidden) {
    return false;
  }
  const NSEventModifierFlags relevant =
      NSEventModifierFlagCommand | NSEventModifierFlagShift |
      NSEventModifierFlagOption | NSEventModifierFlagControl;
  NSEventModifierFlags wanted = item.keyEquivalentModifierMask & relevant;
  NSString* key = item.keyEquivalent;
  // An uppercase key equivalent implies Shift.
  if (![key.lowercaseString isEqualToString:key]) {
    wanted |= NSEventModifierFlagShift;
    key = key.lowercaseString;
  }
  return (event.modifierFlags & relevant) == wanted &&
         [event.charactersIgnoringModifiers.lowercaseString
             isEqualToString:key];
}

// Whether `event` fires `item`'s key equivalent.
bool FiresKeyEquivalent(NSMenuItem* item, NSEvent* event) {
  return item.enabled && MatchesKeyEquivalent(item, event);
}

NSMenuItem* FindMenuItem(NSMenu* menu, NSInteger tag) {
  for (NSMenuItem* item in menu.itemArray) {
    if (item.tag == tag) {
      return item;
    }
    if (item.submenu) {
      if (NSMenuItem* found = FindMenuItem(item.submenu, tag)) {
        return found;
      }
    }
  }
  return nil;
}

// Whether ClairUI's item tagged `tag` fires before the page can take its key: a
// Space's, Edit > Copy URL, or File > Blank Window.
bool ComesBeforePage(NSInteger tag) {
  return tag == kClairSpaceItemTag || tag == kClairCopyURLTag ||
         tag == kClairBlankWindowItemTag;
}

// The item of `menu`, or of a menu under it, that comes before the page and
// whose key equivalent `event` fires, if its target says it's enabled; else
// nil. An item's own enabled state is only as fresh as the last time AppKit
// validated its menu, which may have been for another window or tab, so it's
// left out of the match and the target is asked instead. Copy URL names no
// target: the responder chain gives it.
NSMenuItem* ItemFiredBeforePage(NSMenu* menu, NSEvent* event) {
  for (NSMenuItem* item in menu.itemArray) {
    if (ComesBeforePage(item.tag) && MatchesKeyEquivalent(item, event)) {
      id target = [NSApp targetForAction:item.action to:item.target from:item];
      const bool enabled =
          target &&
          (![target respondsToSelector:@selector(validateMenuItem:)] ||
           [target validateMenuItem:item]);
      return enabled ? item : nil;
    }
    if (item.submenu) {
      if (NSMenuItem* found = ItemFiredBeforePage(item.submenu, event)) {
        return found;
      }
    }
  }
  return nil;
}

// Whether `command` would search the active page while it's being captured: a
// match scrolls the page, which is covered and has to be recorded from its top.
bool IsFindDuringCapture(ClairBrowserWindow* window, int command) {
  return (command == IDC_FIND || command == IDC_FIND_NEXT ||
          command == IDC_FIND_PREVIOUS) &&
         clair::PageCapture::IsCapturing(
             window->browser()->tab_strip_model()->GetActiveWebContents());
}

// Runs `command` for the native window's browser, as BrowserNativeWidgetMac's
// ExecuteCommand does. In a native window, New Tab opens the command bar
// instead, Bookmark This Page… opens Clair's bookmark dialog, Manage Bookmarks
// opens on Other Bookmarks, and the tab commands run over the sidebar's rows of
// the shown Space, skipping Peeks. Returns whether the command ran.
bool ExecuteCommand(ClairBrowserWindow* window,
                    int command,
                    WindowOpenDisposition disposition,
                    bool is_before_first_responder) {
  if (!window) {
    return false;
  }
  Browser* browser = window->browser();
  if (is_before_first_responder) {
    // Only reserved commands bypass the page, as in Chromium, and a tab's
    // number that has a row to select.
    input::NativeWebKeyboardEvent dummy_event(
        blink::WebInputEvent::Type::kKeyDown, 0, base::TimeTicks());
    if (!chrome::BrowserCommandController::From(browser)
             ->IsReservedCommandOrKey(command, dummy_event) &&
        !window->HasRowForTabCommand(command)) {
      return false;
    }
  }
  if ((ActsOnShownTab(command) && window->shows_no_tab()) ||
      IsFindDuringCapture(window, command)) {
    return true;
  }
  if (command == IDC_NEW_TAB && window->clair_window()) {
    [window->clair_window() showCommandBarWithMode:ClairCommandBarModeNewTab];
    return true;
  }
  if (command == IDC_BOOKMARK_THIS_TAB) {
    clair::BookmarkActivePage(window);
    return true;
  }
  if (command == IDC_SHOW_BOOKMARK_MANAGER &&
      chrome::IsCommandEnabled(browser, command)) {
    clair::ShowBookmarkManager(browser);
    return true;
  }
  if (ClairIsRemovedCommand(command)) {
    return true;
  }
  // The active Peek's tab commands.
  if (window->peeks() && window->peeks()->ExecuteCommand(command)) {
    return true;
  }
  // The tab commands run over the rows of the shown Space, where a tab and its
  // Peek are one.
  if (window->ExecuteTabCommand(command)) {
    return true;
  }
  chrome::ExecuteCommandWithDisposition(browser, command, disposition);
  return true;
}

}  // namespace

// Validates and runs Chromium's menu commands for a native window, as
// BrowserWindowCommandHandler does for Chromium's windows.
@interface ClairWindowCommandHandler : NSObject <UserInterfaceItemCommandHandler>
@end

@implementation ClairWindowCommandHandler

- (ClairBrowserWindow*)browserWindowFor:(NSWindow*)window {
  ClairNativeWindow* native = base::apple::ObjCCast<ClairNativeWindow>(window);
  return native ? native.browserWindow : nullptr;
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item
                           window:(NSWindow*)window {
  ClairBrowserWindow* browser_window = [self browserWindowFor:window];
  const int command = static_cast<int>(item.tag);
  NSMenuItem* menu_item = base::apple::ObjCCast<NSMenuItem>(item);
  if (!browser_window) {
    return NO;
  }
  Browser* browser = browser_window->browser();
  if (ClairIsRemovedCommand(command)) {
    menu_item.hidden = YES;
    return NO;
  }
  if (!chrome::SupportsCommand(browser, command)) {
    return NO;
  }
  BOOL enable = chrome::IsCommandEnabled(browser, command);
  switch (command) {
    case IDC_CLOSE_TAB:
      // app_controller_mac.mm decides whether the item has a shortcut.
      enable &= menu_item ? menu_item.keyEquivalent.length > 0 : YES;
      break;
    case IDC_FULLSCREEN:
      menu_item.title = l10n_util::GetNSString(
          browser_window->IsFullscreen() ? IDS_EXIT_FULLSCREEN_MAC
                                         : IDS_ENTER_FULLSCREEN_MAC);
      // A cover leaves its group's full screen, which Chromium's own state for
      // its browser doesn't know about.
      if (browser_window->FullscreenNSWindow() != window) {
        enable = YES;
      }
      break;
    case IDC_SHOW_AS_TAB:
      menu_item.hidden = YES;
      break;
    case IDC_BOOKMARK_THIS_TAB:
      // The item says what Shift+Cmd+B will do, in ClairUI's language.
      menu_item.title = clair::EngineText(
          clair::IsActivePageBookmarked(browser)
              ? ClairEngineTextEditBookmark
              : ClairEngineTextBookmarkThisPage);
      break;
    case IDC_RESTORE_TAB:
      // A removed pin can come back though Chromium has no tab to reopen; so
      // can what another profile of the window's group closed.
      enable |= clair::CanRestoreLastClosed(browser_window);
      break;
    case IDC_BACK:
    case IDC_FOCUS_LOCATION:
    case IDC_FORWARD:
    case IDC_HOME:
    case IDC_MANAGE_EXTENSIONS:
    case IDC_NEW_TAB:
    case IDC_OPEN_FILE:
    case IDC_PRINT:
    case IDC_RELOAD:
    case IDC_SAVE_PAGE:
    case IDC_SELECT_NEXT_TAB:
    case IDC_SELECT_PREVIOUS_TAB:
    case IDC_SHOW_DOWNLOADS:
    case IDC_STOP:
      // Commands that would put up their own dialog are off while a modal
      // dialog is up.
      enable &= ![AppController.sharedController keyWindowIsModal];
      break;
    default:
      break;
  }
  if ((ActsOnShownTab(command) && browser_window->shows_no_tab()) ||
      IsFindDuringCapture(browser_window, command)) {
    return NO;
  }
  return enable;
}

- (void)commandDispatch:(id)sender window:(NSWindow*)window {
  ExecuteCommand([self browserWindowFor:window], static_cast<int>([sender tag]),
                 WindowOpenDisposition::kCurrentTab,
                 /*is_before_first_responder=*/false);
}

- (void)commandDispatchUsingKeyModifiers:(id)sender window:(NSWindow*)window {
  if ([sender respondsToSelector:@selector(isEnabled)] && ![sender isEnabled]) {
    return;
  }
  ExecuteCommand([self browserWindowFor:window], static_cast<int>([sender tag]),
                 ui::WindowOpenDispositionFromNSEvent(NSApp.currentEvent),
                 /*is_before_first_responder=*/false);
}

@end

// Chromium's key-equivalent order for a native window, as
// ChromeCommandDispatcherDelegate has it: reserved commands before the page,
// the rest after the page declined them. View > Hide Sidebar, a Space's number
// and Edit > Copy URL count as reserved, so a page can't keep their keys.
@interface ClairCommandDispatcherDelegate : NSObject <CommandDispatcherDelegate>
@end

@implementation ClairCommandDispatcherDelegate

- (ClairBrowserWindow*)browserWindowFor:(NSWindow*)window {
  ClairNativeWindow* native = base::apple::ObjCCast<ClairNativeWindow>(window);
  return native ? native.browserWindow : nullptr;
}

- (ui::PerformKeyEquivalentResult)prePerformKeyEquivalent:(NSEvent*)event
                                                   window:(NSWindow*)window {
  NSResponder* responder = window.firstResponder;
  if ([responder respondsToSelector:@selector(isKeyLocked:)] &&
      [(id)responder isKeyLocked:event]) {
    return ui::PerformKeyEquivalentResult::kUnhandled;
  }

  NSMenuItem* hide_sidebar = FindMenuItem(NSApp.mainMenu, kClairHideSidebarTag);
  if (hide_sidebar && FiresKeyEquivalent(hide_sidebar, event)) {
    [NSApp sendAction:hide_sidebar.action to:hide_sidebar.target from:hide_sidebar];
    return ui::PerformKeyEquivalentResult::kHandled;
  }

  // A Space's number shows the Space, Shift+Cmd+C copies the URL and Ctrl+Cmd+N
  // opens a blank window, before the page can take the key. A number without a Space, any number in a window
  // without Spaces, and Shift+Cmd+C with no URL to copy fire no enabled item
  // and go on to the page. Caught here, after the keyboard-lock check: an event
  // monitor in ClairUI would run under the lock, and Chromium's
  // IsReservedCommandOrKey reserves its commands, which these aren't.
  if (NSMenuItem* item = ItemFiredBeforePage(NSApp.mainMenu, event)) {
    [NSApp sendAction:item.action to:item.target from:item];
    return ui::PerformKeyEquivalentResult::kHandled;
  }

  CommandForKeyEventResult result = CommandForKeyEvent(event);
  if (event.isARepeat && (result.chrome_command == IDC_NEW_TAB ||
                          result.chrome_command == IDC_NEW_WINDOW ||
                          result.chrome_command == IDC_NEW_INCOGNITO_WINDOW)) {
    return ui::PerformKeyEquivalentResult::kDrop;
  }
  if (!result.found()) {
    return ui::PerformKeyEquivalentResult::kUnhandled;
  }
  const bool executed =
      ExecuteCommand([self browserWindowFor:window], result.chrome_command,
                     WindowOpenDisposition::kCurrentTab,
                     /*is_before_first_responder=*/true);
  return executed ? ui::PerformKeyEquivalentResult::kHandled
                  : ui::PerformKeyEquivalentResult::kUnhandled;
}

- (ui::PerformKeyEquivalentResult)postPerformKeyEquivalent:(NSEvent*)event
                                                    window:(NSWindow*)window
                                              isRedispatch:(BOOL)isRedispatch {
  CommandForKeyEventResult result = CommandForKeyEvent(event);
  if (!result.found() && isRedispatch) {
    result.chrome_command = DelayedWebContentsCommandForKeyEvent(event);
    result.from_main_menu = false;
  }
  if (!result.found()) {
    return ui::PerformKeyEquivalentResult::kUnhandled;
  }
  if (result.from_main_menu) {
    return ui::PerformKeyEquivalentResult::kPassToMainMenu;
  }
  ExecuteCommand([self browserWindowFor:window], result.chrome_command,
                 WindowOpenDisposition::kCurrentTab,
                 /*is_before_first_responder=*/false);
  return ui::PerformKeyEquivalentResult::kHandled;
}

@end

// Tells the browser window about the NSWindow's activation, geometry, full
// screen and close button.
@interface ClairNativeWindowDelegate : NSObject <NSWindowDelegate>
@property(nonatomic, weak) ClairNativeWindow* window;
@end

@implementation ClairNativeWindowDelegate

- (ClairBrowserWindow*)browserWindow {
  return self.window.browserWindow;
}

- (BOOL)windowShouldClose:(NSWindow*)sender {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowCloseRequested();
  }
  // Chromium closes the window itself once its tabs have closed.
  return NO;
}

- (void)windowDidBecomeKey:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowDidBecomeKey();
  }
}

- (void)windowDidResignKey:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowDidResignKey();
  }
}

- (void)windowDidMove:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowGeometryChanged();
  }
}

- (void)windowDidResize:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowGeometryChanged();
  }
}

- (void)windowDidMiniaturize:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowGeometryChanged();
  }
}

- (void)windowDidDeminiaturize:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowGeometryChanged();
  }
}

- (void)windowDidEnterFullScreen:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowFullscreenChanged(true);
  }
}

- (void)windowDidExitFullScreen:(NSNotification*)notification {
  if (ClairBrowserWindow* browser_window = self.browserWindow) {
    browser_window->WindowFullscreenChanged(false);
  }
}

@end

// AppKit's frame view for titled windows. Private, and weak so Clair still
// launches on a macOS without it, with AppKit's own button places. Chromium
// declares and subclasses it the same way (BrowserWindowFrame in
// components/remote_cocoa/app_shim/browser_native_widget_window_mac.mm).
WEAK_IMPORT_ATTRIBUTE
@interface NSThemeFrame : NSView
@end

@interface NSThemeFrame (ClairPrivateTitlebarAPI)
- (CGFloat)_titlebarHeight;
- (CGFloat)_minXTitlebarWidgetInset;
- (void)_updateTitlebarContainerViewFrameIfNecessary;
- (void)_updateButtonPositions;
@end

@interface NSWindow (ClairPrivateFrameAPI)
+ (Class)frameViewClassForStyleMask:(NSUInteger)windowStyle;
@end

@interface ClairNativeWindow ()
// Whether the buttons are hidden while their place keeps changing, on a macOS
// where they can't follow it (the fallback).
@property(nonatomic, readonly) BOOL windowControlsHiddenForMotion;
// Whether the theme frame can re-tile its title bar on request.
@property(nonatomic, readonly) BOOL canRetileTitlebar;
@end

// Puts the window's buttons where its ClairWindowControls ask. AppKit lays the
// buttons out from the leading inset and a fixed distance above the title bar's
// bottom edge, so the title bar's height sets their top. In window full screen,
// AppKit's title bar sits in the reveal strip, so it keeps its own values.
@interface ClairWindowFrame : NSThemeFrame
@end

@implementation ClairWindowFrame

// From the requested top to the title bar's bottom edge, which AppKit anchors
// the buttons to: measured on macOS 27 as where the buttons' accessibility
// frames land for ClairUI's requested place.
static constexpr CGFloat kButtonsTopToTitlebarBottom = 23;

- (ClairNativeWindow*)clairWindow {
  return base::apple::ObjCCast<ClairNativeWindow>(self.window);
}

- (BOOL)usesAppKitPlaces {
  ClairNativeWindow* window = self.clairWindow;
  return !window || (window.styleMask & NSWindowStyleMaskFullScreen);
}

- (CGFloat)_titlebarHeight {
  if (self.usesAppKitPlaces) {
    return [super _titlebarHeight];
  }
  return self.clairWindow.windowControlsOrigin.y + kButtonsTopToTitlebarBottom;
}

- (CGFloat)_minXTitlebarWidgetInset {
  if (self.usesAppKitPlaces) {
    return [super _minXTitlebarWidgetInset];
  }
  return self.clairWindow.windowControlsOrigin.x;
}

- (void)layout {
  [super layout];
  ClairNativeWindow* window = self.clairWindow;
  if (!window) {
    return;
  }
  // AppKit's layout may show the buttons again; the window's state wins.
  for (NSWindowButton type :
       {NSWindowCloseButton, NSWindowMiniaturizeButton, NSWindowZoomButton}) {
    [window standardWindowButton:type].hidden =
        window.windowControlsHidden || window.windowControlsHiddenForMotion ||
        window.covering;
  }
}

@end

@implementation ClairNativeWindow {
  ClairBrowserWindow* _browserWindow;  // Weak; owns this window.
  CommandDispatcher* __strong _commandDispatcher;
  ClairCommandDispatcherDelegate* __strong _commandDispatcherDelegate;
  id<UserInterfaceItemCommandHandler> __strong _commandHandler;
  ClairNativeWindowDelegate* __strong _windowDelegate;
  CGPoint _windowControlsOrigin;
  BOOL _windowControlsHidden;
  BOOL _covering;
  BOOL _windowControlsHiddenForMotion;
  // Bumped on every place change in the fallback; a pending show for an
  // older one does nothing.
  NSUInteger _windowControlsMoveCount;
}

- (instancetype)initWithBrowserWindow:(ClairBrowserWindow*)browserWindow
                          contentRect:(NSRect)contentRect {
  const NSWindowStyleMask style =
      NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
      NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable |
      NSWindowStyleMaskFullSizeContentView;
  if ((self = [super initWithContentRect:contentRect
                               styleMask:style
                                 backing:NSBackingStoreBuffered
                                   defer:YES])) {
    _browserWindow = browserWindow;
    // Arc's place until ClairUI says otherwise.
    _windowControlsOrigin = CGPointMake(12, 16);
    self.releasedWhenClosed = NO;
    self.collectionBehavior = NSWindowCollectionBehaviorFullScreenPrimary;
    _commandDispatcher = [[CommandDispatcher alloc] initWithOwner:self];
    _commandDispatcherDelegate = [[ClairCommandDispatcherDelegate alloc] init];
    _commandDispatcher.delegate = _commandDispatcherDelegate;
    _commandHandler = [[ClairWindowCommandHandler alloc] init];
    _windowDelegate = [[ClairNativeWindowDelegate alloc] init];
    _windowDelegate.window = self;
    self.delegate = _windowDelegate;
  }
  return self;
}

+ (Class)frameViewClassForStyleMask:(NSUInteger)windowStyle {
  if ((windowStyle & NSWindowStyleMaskTitled) && [ClairWindowFrame class]) {
    return [ClairWindowFrame class];
  }
  return [super frameViewClassForStyleMask:windowStyle];
}

- (ClairBrowserWindow*)browserWindow {
  return _browserWindow;
}

// ClairWindowControls.

- (CGPoint)windowControlsOrigin {
  return _windowControlsOrigin;
}

- (BOOL)windowControlsHidden {
  return _windowControlsHidden;
}

- (void)setCovering:(BOOL)covering {
  if (covering == _covering) {
    return;
  }
  _covering = covering;
  [self layOutTitlebarNow];
}

// A cover lies over the whole full-screen window, where AppKit would keep a
// window below the menu bar.
- (NSRect)constrainFrameRect:(NSRect)frameRect toScreen:(NSScreen*)screen {
  return _covering ? frameRect : [super constrainFrameRect:frameRect toScreen:screen];
}

- (BOOL)windowControlsHiddenForMotion {
  return _windowControlsHiddenForMotion;
}

- (void)setWindowControlsOrigin:(CGPoint)origin {
  if (CGPointEqualToPoint(origin, _windowControlsOrigin)) {
    return;
  }
  _windowControlsOrigin = origin;
  if (self.canRetileTitlebar) {
    [self layOutTitlebarNow];
  } else {
    [self hideWindowControlsWhileMoving];
  }
}

// Whether the theme frame can re-tile its title bar on request, which moving
// the buttons with the sidebar needs.
- (BOOL)canRetileTitlebar {
  // CLAIR_WINDOW_CONTROLS_FALLBACK=1 takes the fallback on any macOS, to check
  // it on one that doesn't need it.
  static const bool forced_fallback =
      getenv("CLAIR_WINDOW_CONTROLS_FALLBACK") != nullptr;
  if (forced_fallback) {
    return NO;
  }
  NSView* frame = self.contentView.superview;
  return [frame respondsToSelector:@selector
                (_updateTitlebarContainerViewFrameIfNecessary)] &&
         [frame respondsToSelector:@selector(_updateButtonPositions)];
}

// The fallback: hides the buttons while their place keeps changing, and shows
// them once it has been still for 150 ms, after asking AppKit to re-tile the
// title bar by re-setting the style mask.
- (void)hideWindowControlsWhileMoving {
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    os_log(os_log_create("com.clairbrowser.clair", "Window"),
           "The window controls can't follow the sidebar on this macOS; "
           "hiding them while it moves.");
  });
  const NSUInteger move = ++_windowControlsMoveCount;
  if (!_windowControlsHiddenForMotion) {
    _windowControlsHiddenForMotion = YES;
    [self layOutTitlebarNow];
  }
  __weak ClairNativeWindow* weak_self = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 150 * NSEC_PER_MSEC),
                 dispatch_get_main_queue(), ^{
                   ClairNativeWindow* window = weak_self;
                   if (!window || window->_windowControlsMoveCount != move) {
                     return;
                   }
                   window->_windowControlsHiddenForMotion = NO;
                   window.styleMask = window.styleMask;
                   [window layOutTitlebarNow];
                 });
}

- (void)setWindowControlsHidden:(BOOL)hidden {
  if (hidden == _windowControlsHidden) {
    return;
  }
  _windowControlsHidden = hidden;
  [self layOutTitlebarNow];
}

// Moves the buttons at once, so they move in the same display frame as the
// sidebar that asked. AppKit reads the height and inset again only when it
// re-tiles the title bar, which a layout pass alone doesn't do.
- (void)layOutTitlebarNow {
  NSView* frame = self.contentView.superview;
  if (self.canRetileTitlebar) {
    [(NSThemeFrame*)frame _updateTitlebarContainerViewFrameIfNecessary];
    [(NSThemeFrame*)frame _updateButtonPositions];
  }
  frame.needsLayout = YES;
  [frame layoutSubtreeIfNeeded];
}

- (void)detachBrowserWindow {
  _browserWindow = nullptr;
}

// A window covering its group's full-screen window never goes full screen
// itself; the request goes to that window.
- (void)toggleFullScreen:(id)sender {
  NSWindow* fullscreen =
      _browserWindow ? _browserWindow->FullscreenNSWindow() : self;
  if (fullscreen && fullscreen != self) {
    [fullscreen toggleFullScreen:sender];
    return;
  }
  [super toggleFullScreen:sender];
}

// An Esc nothing else in the window used. In the window's own full screen it
// counts towards the two that leave it, rather than leaving at once, as
// NSWindow does.
- (void)cancelOperation:(id)sender {
  if (_browserWindow && _browserWindow->CountEscapeTap(NSApp.currentEvent)) {
    return;
  }
  [super cancelOperation:sender];
}

// Let CommandDispatcher recognize events it is redispatching.
- (void)sendEvent:(NSEvent*)event {
  if ([_commandDispatcher preSendEvent:event]) {
    return;
  }
  if (_browserWindow && _browserWindow->HandleExclusiveAccessKey(event)) {
    return;
  }
  [super sendEvent:event];
}

- (BOOL)performKeyEquivalent:(NSEvent*)event {
  return [_commandDispatcher performKeyEquivalent:event];
}

- (BOOL)respondsToSelector:(SEL)selector {
  // Without a browser there are no commands to dispatch.
  if ((selector == @selector(commandDispatch:) ||
       selector == @selector(commandDispatchUsingKeyModifiers:)) &&
      !_browserWindow) {
    return NO;
  }
  return [super respondsToSelector:selector];
}

- (BOOL)validateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
  // AppKit disables full screen for an auxiliary window; a cover leaves its
  // group's full screen through it.
  if (_covering && item.action == @selector(toggleFullScreen:)) {
    if (NSMenuItem* menu_item = base::apple::ObjCCast<NSMenuItem>(item)) {
      menu_item.title = l10n_util::GetNSString(IDS_EXIT_FULLSCREEN_MAC);
    }
    return YES;
  }
  return [_commandDispatcher validateUserInterfaceItem:item
                                            forHandler:_commandHandler];
}

// CommandDispatchingWindow:

- (NSWindow<CommandDispatchingWindow>*)commandDispatchParent {
  return nil;
}

- (void)setCommandHandler:(id<UserInterfaceItemCommandHandler>)commandHandler {
  _commandHandler = commandHandler;
}

- (CommandDispatcher*)commandDispatcher {
  return _commandDispatcher;
}

- (BOOL)defaultPerformKeyEquivalent:(NSEvent*)event {
  return [super performKeyEquivalent:event];
}

- (BOOL)defaultValidateUserInterfaceItem:(id<NSValidatedUserInterfaceItem>)item {
  return [super validateUserInterfaceItem:item];
}

- (void)commandDispatch:(id)sender {
  [_commandDispatcher dispatch:sender forHandler:_commandHandler];
}

- (void)commandDispatchUsingKeyModifiers:(id)sender {
  [_commandDispatcher dispatchUsingKeyModifiers:sender
                                     forHandler:_commandHandler];
}

@end
