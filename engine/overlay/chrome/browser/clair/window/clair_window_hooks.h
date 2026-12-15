// Copyright 2026 The Clair Authors
// Use of this source code is governed by the GNU General Public License,
// version 3, found in the LICENSE file at the root of Clair's repository.

#ifndef CHROME_BROWSER_CLAIR_WINDOW_CLAIR_WINDOW_HOOKS_H_
#define CHROME_BROWSER_CLAIR_WINDOW_CLAIR_WINDOW_HOOKS_H_

#include <memory>
#include <string>

#include "base/functional/callback_forward.h"
#include "extensions/browser/extension_install_prompt_client.h"
#include "ui/base/page_transition_types.h"
#include "ui/base/window_open_disposition.h"
#include "ui/gfx/geometry/rect.h"
#include "ui/gfx/native_ui_types.h"

// The calls engine/patches/clair/native-window-hook.patch adds to Chromium's own
// files (replace-browser-window design D13). Each does nothing for Chromium's
// own windows, so a bare engine, which has no ClairUI, behaves as Chromium.

class BrowserWindow;
class BrowserWindowInterface;
class ExtensionInstallPromptShowParams;
class PrefRegistrySimple;
class Profile;
struct SessionStartupPref;
class TabStripModel;

class GURL;

namespace content {
class NavigationHandle;
class WebContents;
struct OpenURLParams;
}  // namespace content

namespace download {
class DownloadItem;
}  // namespace download

namespace extensions {
class Extension;
class InstallPromptData;
}  // namespace extensions

namespace gfx {
class ImageSkia;
}  // namespace gfx

namespace tabs {
class TabInterface;
}  // namespace tabs

namespace ui {
class SimpleMenuModel;
}  // namespace ui

namespace user_prefs {
class PrefRegistrySyncable;
}  // namespace user_prefs

namespace clair {

// browser_window_factory.cc: the native window for a normal browser while
// ClairUI runs, or null for Chromium to build its own (D2).
BrowserWindow* CreateNativeBrowserWindow(BrowserWindowInterface* browser);

// Whether `browser` shows in a native window.
bool IsNativeWindow(const BrowserWindowInterface* browser);

// tab_strip_model.cc: where a native window puts a tab added without a
// position it must keep, which is the top of its sidebar (D12), or below the
// tab it came from for a link opened in a new tab; or -1, to let Chromium
// decide. `tab`, `index`, `transition` and `add_types` are AddTab's.
int NewTabIndex(const TabStripModel& model,
                tabs::TabInterface& tab,
                int index,
                ui::PageTransition transition,
                int add_types);

// devtools_window(_views).cc: docks or undocks the inspected tab's DevTools in
// its native window's card (D5). False when the tab isn't in a native window.
bool UpdateDevTools(content::WebContents* inspected_contents);

// devtools_window.cc: whether the inspected tab's window can dock DevTools,
// which a native window can though it has no DevtoolsUIController.
bool CanDockDevTools(content::WebContents* inspected_contents);

// bubble_anchor_util_views.cc: where Chromium's bubbles attach in a native
// window, in screen coordinates: the site controls in the sidebar, or the
// card's top-leading corner (D7).
gfx::Rect PageInfoAnchorRect(BrowserWindowInterface* browser);

// toast_controller.cc: shows a toast's text in a native window (D8). False
// when `browser` isn't one.
bool ShowToast(BrowserWindowInterface* browser, const std::u16string& text);

// browser_web_contents_delegate.cc: the URL of the link under the pointer,
// and the pointer leaving the page, for a native window's status capsule
// (D8). Chromium's own status bubbles are Views; a native window has none.
// False when `source` isn't in a native window.
bool UpdateTargetURL(content::WebContents* source, const GURL& url);
bool ContentsMouseEvent(content::WebContents* source, bool exited);

// browser_web_contents_delegate.cc, at the start of OpenURLFromTab and
// AddNewContents: a link Shift+clicked in a native window's page opens in a
// Peek of its tab (add-peek D2), or, from a Peek, in a new tab at the top.
// A link Option+clicked there (kNewSplitView) loads in a Peek it was clicked
// in, or in the other pane of a split, or becomes the trailing pane of a new
// split with the page (add-split-view D6).
// False when that doesn't apply, and Chromium goes on:
// - Shift+click (kNewWindow): another window, no user gesture, not from the
//   page (the context menu), or the preference off.
// - Option+click (kNewSplitView): another window, and for AddNewContents no
//   user gesture. OpenURLFromTab takes it from the context menu too.
// True when it handled the link, with `*result` the contents it opened or
// navigated, or null.
bool MaybeOpenLink(BrowserWindowInterface* browser,
                   content::WebContents* source,
                   const content::OpenURLParams& params,
                   base::OnceCallback<void(content::NavigationHandle&)>&
                       navigation_handle_callback,
                   content::WebContents** result);
bool MaybeOpenLink(BrowserWindowInterface* browser,
                   content::WebContents* source,
                   std::unique_ptr<content::WebContents>& new_contents,
                   const GURL& target_url,
                   WindowOpenDisposition disposition,
                   bool user_gesture,
                   content::WebContents** result);

// unload_controller.cc, from engine/patches/clair/page-close-next-tab.patch:
// `contents`, a tab of `browser`, is about to close because its page or an
// extension closed it (window.close(), chrome.tabs.remove). When a native
// window shows it, the window first shows the tab a close by the user would,
// in the same Space, or opens a new tab page there, so Chromium picks none
// by strip order (refine-tab-close-and-launch D7). Does nothing otherwise.
void WillCloseContents(BrowserWindowInterface* browser,
                       content::WebContents* contents);

// app_controller_mac.mm, before File > New Window or the Dock icon creates a
// window, and in TabRestorer::RestoreByID for Restore Last Closed Tab, with no
// window open: reopens the window the last one's close kept tabs for, through
// session restore, as a launch shows it
// (keep-today-tabs-on-last-window-close D5, D7). True when it did, or when a
// window is already on its way; the caller then opens nothing. False when a
// regular native window is open, without ClairUI, or for a profile that isn't
// regular, and Chromium goes on.
bool ReopenLastWindow(Profile* profile);

// app_controller_mac.mm, validating Restore Last Closed Tab with no window
// open: whether the last window's close kept tabs to reopen (D7).
bool CanReopenLastWindow();

// download_ui_controller.cc: hands a new download to the sidebar of the
// native window it belongs to (D7). False when it belongs to none, and
// Chromium shows its own download UI.
bool ShowNewDownload(download::DownloadItem* item);

// extension_install_dialog_view.cc: shows an install or permission prompt as
// a sheet on its native window (arc-extension-experience D4), and takes
// `done_callback` and `prompt`. False, leaving both, when the prompt's parent
// isn't a native window or the prompt needs input the sheet can't take.
bool ShowExtensionInstallPrompt(
    ExtensionInstallPromptShowParams* show_params,
    extensions::ExtensionInstallPromptClient::DoneCallback& done_callback,
    std::unique_ptr<extensions::InstallPromptData>& prompt);

// Destroying it dismisses the sheet if it's still showing, without answering.
class ExtensionPromptHandle {
 public:
  virtual ~ExtensionPromptHandle() = default;
};

// extension_uninstall_dialog_impl.cc: shows the remove confirmation as a sheet
// on its native window (D4). Null when `parent` isn't one. `requested_by` is
// the other extension that asked for the removal, or null. `answered` runs
// once, unless the handle is destroyed first.
std::unique_ptr<ExtensionPromptHandle> ShowExtensionRemovePrompt(
    gfx::NativeWindow parent,
    const extensions::Extension* extension,
    const extensions::Extension* requested_by,
    const gfx::ImageSkia& icon,
    base::OnceCallback<void(bool accepted)> answered);

// extension_install_ui_desktop.cc: a native window shows no post-install box
// (D5); Chromium has pinned the new extension itself. False when `browser`
// isn't a native window, and Chromium shows its box.
bool ExtensionInstalled(BrowserWindowInterface* browser,
                        const extensions::Extension* extension);

// browser_prefs.cc: Clair's profile defaults, set after Chromium registers its
// profile prefs: passwords and autofill are off (D17). They're defaults, not
// forced values.
void RegisterProfilePrefOverrides(user_prefs::PrefRegistrySyncable* registry);

// session_startup_pref.cc, at the end of SessionStartupPref::GetStartupPref:
// tabs always come back at launch, as in Arc, whatever the stored value, an
// extension's startup pages or a policy say (add-pinned-tabs-and-favorites
// D12). Not in headless mode, which has no windows to come back to: with a
// restore, Chromium opens the command line's URL through session restore,
// which never hands it to --dump-dom and the other headless commands, so they
// never finish (add-spaces D11).
void ApplyStartupPref(SessionStartupPref* pref);

// browser_prefs.cc: Clair's own Local State prefs, which hold the Spaces
// (add-spaces D1) and the pins (add-pinned-tabs-and-favorites D1).
void RegisterLocalStatePrefs(PrefRegistrySimple* registry);

// render_view_context_menu_mac_cocoa.mm: whether `view` is in a native
// window, where a page's context menu shows without a Views widget (D9).
bool IsInNativeWindow(gfx::NativeView view);

// render_view_context_menu_mac_cocoa.mm: removes the context menu items of
// D9's unavailable features (reading mode, QR code, send tab to self, Lens,
// translate) and the separators that leaves doubled or at an end. Open Link in
// Split View stays (add-split-view D6).
void RemoveUnavailableContextMenuItems(ui::SimpleMenuModel* model);

// Not a hook: called once ClairUI has started. Applies D10's menu changes:
// the unavailable features' items hidden, and Save Page As on Shift+Cmd+S,
// freeing Cmd+S for ClairUI's View > Hide Sidebar (add-localization-support
// D14); and add-bookmarks-menu D1's: Bookmark This Page… first in the
// Bookmarks menu, on Shift+Cmd+B.
void InstallNativeWindowMenus();

// Not a hook: for the native layer's quit hook (native-quit-confirmation).
// Asks the key native window, or else the most recently active one, which it
// activates, to show the warn-before-quitting dialog. False when no native
// window is open.
bool ShowQuitConfirmation();

// Not a hook: called by the overlay when the first native window of
// `profile` opens. Clears values the user set for D17's prefs before Clair
// turned them off, once per profile.
void ApplyPasswordAndAutofillOverrides(Profile* profile);

}  // namespace clair

#endif  // CHROME_BROWSER_CLAIR_WINDOW_CLAIR_WINDOW_HOOKS_H_
