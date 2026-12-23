# Product decisions

What Clair is meant to be, what it leaves out, and where it differs from Arc on purpose. The specs in [`openspec/specs/`](../openspec/specs/) say what Clair does; this page holds the decisions behind them that no spec states, so a later change doesn't undo one by accident. Changing a decision here is the author's call.

## What Clair is

- **Arc's interface on ungoogled-chromium.** Clair copies Arc's look and behavior, and where Arc's shortcuts conflict with Chrome's, Arc's win: Cmd+S hides the sidebar, Cmd+D pins, Cmd+L opens the command bar, Opt+Cmd+Left and Right change Space, Opt+Cmd+Up and Down change tab, Shift+Cmd+C copies the URL.
- **Chromium's own UI stays until a native version replaces it:** permission prompts, extension popups, DevTools, file pickers and `chrome://` pages. WebUI is only for Chromium's internal pages.
- **No archive.** Closing a tab closes it, and history is the only record. Arc's Archive menu is Clair's History menu.
- **No password manager and no autofill.** Both are turned off in the engine.
- **No sync yet.** iCloud sync of Spaces, favorites, pinned tabs and folders is planned after 1.0.0, and the saved data is already shaped for it ([ADR 008](adrs/008-saved-sidebar-data-is-shaped-for-sync.md)).
- **No Widevine before 1.0.0,** and no other Google convenience service ([ADR 007](adrs/007-which-google-services-clair-turns-back-on.md)).
- **Version 1.0.0 is the MVP:** the vertical sidebar with folders, pinned tabs, favorites for each profile, Spaces that share profiles many to one, the command bar on Chromium's `AutocompleteController`, resetting a pinned tab to its URL, a split view of two panes, Peek, and the update banners.

## Where Clair differs from Arc on purpose

Each of these was decided by the author. A pass that matches Clair to Arc must leave them alone.

**Windows and tabs**

- A window always shows a tab. A new window, and a launch that restores none, opens on a new tab page with the command bar over it, where Arc's window is empty: Chromium closes a window with its last tab, and its commands, find and DevTools assume an active page.
- A page never receives Ctrl or Cmd with a number while there is a Space or a row for it to act on. Arc and Chrome let a page take Cmd with a number.
- Cmd+1 to 9 never count the favorites. Arc makes that a setting.
- Ctrl+Tab has no setting: it always opens the tab switcher.
- A tab's recording dot pulses every 1.5 s in the tab switcher as in the sidebar, so a tab's two dots pulse in step. Arc's switcher dot pulses every 1.4 s.

**The sidebar**

- The pinned extensions always have their own row. Arc moves them into the URL field when there is one, or when the sidebar is wider than about 340 pt.
- The sidebar's divider stops anywhere. Arc's snaps near some widths.
- The stop button stays inert for 1.35 s, or until the pointer leaves, when a load ends under the pointer, so a late click on stop doesn't reload. Arc shows reload at once.
- The back and forward buttons' history is a system menu of up to Chromium's 12 entries, opened by a right click. Arc draws a popover of 10.
- The update pill and card cover no tab: the tab list ends above them. Arc draws its card over the end of the list.
- The update cards have no "Automatic Updates" checkbox, no "Gift Arc" row, no gradient on Restart and Update, and no colour-cycling or sparkles. They animate only as they open, close or collapse.
- A click on a closed folder always opens it. In Arc, a closed folder that lists the window's tab only drops the other tabs from its list.
- A closed folder keeps a tab listed while it plays sound or uses the camera or the microphone. Arc hides it.
- Tabs keep their titles while a folder closes. Arc hides them as the slide starts.
- A folder's open state is one for the Mac, shared by its windows, and so is a Space's collapsed pinned section. Arc keeps both for each window. Clair's windows share their tab lists, so two windows that showed different rows would number them differently for Cmd+1 to 9.
- A closed folder's popover lists its tabs in the sidebar's order, one line each, with the sidebar's × and −. Arc lists them most recently used first with the time since, and without buttons. Clair's empty search has no emoji, and its row menu says "Copy Link", not Arc's "Copy URL".
- Several rows dropped among the Today tabs keep the list's order, where Arc reverses them. Dragged over the favorites they become one tile without a count, where Arc shows a pill. Cmd+click on the active tab's row does nothing, where Arc hands the active tab to the one other selected row.

**The page**

- The Site Control Center's pill reads "Site Info" and opens Chromium's page info. Arc's reads "Secure" and opens the certificate.
- The command bar shows the × on every suggestion Chromium can delete, earlier searches included. Arc shows it on history pages only.
- A Peek's toolbar holds the pinned extensions and the site controls, which Arc's doesn't: with the location bar in the toolbar, nothing else could reach them for the Peek's page.
- Esc in the command bar that Add Split View opens leaves the new tab page in its pane. Arc closes the empty pane.
- The page toolbar is one fixed grey. It takes no colour from the page, as Dia's does, and doesn't copy the tint Arc gave one probed page.

**The media player**

- A background video gets the same card as audio; Arc moves it into picture-in-picture and shows no card. The card has a mute toggle where Arc has "Adjust Tab Volume". It has no controls for calls, no card for a Peek's media, and no setting that turns it off.

## Left out

Not built, by decision. "Later" means after 1.0.0; the rest has no plan.

- **From Arc as a whole:** Little Arc, Easels, Capture, Library, Boosts, themes, Cast, Live Folders, Air Traffic Control's rules by source app, and anything that needs an Arc account.
- **From the menu bar:** Copy URL as Markdown or as Quote, Appearance, Reset all tabs in this Space, Contact the Team, Help Center, Restore Data, Export Notes, Troubleshooting. Later: File › Blank Window, File › Share…, Window › Stay On Top.
- **Spaces and profiles:** a two-finger swipe between Spaces; a Space's icon from SF Symbols (the store keeps the icon as a string so glyphs can join under a prefix); undoing Delete Space; search suggestions and "New documents" settings for each profile; reordering link rules.
- **Pinned tabs, folders and splits:** Change Icon… and Customize Page…; a folder's Copy All Links and Share Folder…; a split row's Share Split View…, Add Tab…, Convert to Vertical Split View, Reset Name and Icon and Archive; splits of more than two panes, stacked splits, Arc's grid and Expand Current Split.
- **Several rows at once:** selecting from the keyboard alone; Open in Split View, Share N Items… and Archive Tabs for a selection; dragging a selection to another window.
- **A shared tab:** a control in Clair's window that stops the share or shares another tab, as in Arc. The page that shares has both, and closing either tab stops it. Chromium's own infobar for it was tried and works.
- **The page toolbar:** Show Full URL, and Arc's Developer Mode toolbar for `localhost`.
- **Shortcuts:** customizable shortcuts. The Spaces' modifier is stored as a string, `"control"` or `"command"`, so that a later shortcuts format can take it over.
- **Onboarding:** a default browser prompt, choosing a theme or a Space's colour, a menu item that shows it again, onboarding for each profile, and resuming at the screen the user left.
- **The import:** passwords, cookies, sign-ins, autofill and payment methods; Safari's tabs, tab groups and extensions; Firefox and other browsers that aren't Chromium; a bookmarks bar as favorites; Chrome's tab groups; Arc's archive, Easels, notes, Boosts and themes; Dia's chats and skills; undoing an import.
