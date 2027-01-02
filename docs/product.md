# Product decisions

What Clair is meant to be, what it leaves out, and where it differs from Arc on purpose. The specs in [`openspec/specs/`](../openspec/specs/) say what Clair does; this page holds the decisions behind them that no spec states, so a later change doesn't undo one by accident. Changing a decision here is the author's call.

## What Clair is

- **Arc's interface on ungoogled-chromium.** Clair copies Arc's look and behavior, and where Arc's shortcuts conflict with Chrome's, Arc's win: Cmd+S hides the sidebar, Cmd+D pins, Cmd+L opens the command bar, Opt+Cmd+Left and Right change Space, Opt+Cmd+Up and Down change tab, Shift+Cmd+C copies the URL.
- **Chromium's own UI stays until a native version replaces it:** permission prompts, extension popups, DevTools, file pickers and `chrome://` pages. WebUI is only for Chromium's internal pages.
- **No archive.** Closing a tab closes it, and history is the only record. Arc's Archive menu is Clair's History menu.
- **No password manager and no autofill.** Both are turned off in the engine.
- **No question about a download.** Chromium holds a file that came over plain HTTP until it's kept, and cancels one that a secure page starts that way without a word. Clair turns that check off, and such files just download: it looks only at how a file came, never at what's in it, so it cost the user a question, or the file, for no answer worth having. macOS still checks a downloaded app as it's opened. A download that fails says why in the list.
- **Ads and trackers are blocked by default,** for a new user and for one who updates, from the lists uBlock Origin uses, downloaded from their publishers. Cookie banners aren't, since blocking them breaks more pages. It's one setting for every profile, with a switch for each site, and nothing in the window counts or shows what was blocked ([Content blocking](content-blocking.md)).
- **No protected media.** Clair doesn't download Widevine, so Netflix, Spotify and the like don't play. It says so as a tab arrives at one, or on another page once it has tried and failed, and offers to open the page in Safari, which every Mac has.
- **Websites take Clair for Chrome.** Client hints name "Google Chrome" beside "Chromium", as Helium's do, since sites and extensions that look for Chrome's brand would turn Clair away. The cost is that a site can't tell Clair apart, in its statistics or when it offers what only Chrome has.
- **Clair finds native apps where they register for Chrome,** in Chrome's `NativeMessagingHosts` folders and in none of its own, as Brave does. An app can still refuse a browser it doesn't know, and that's for its maker to change.
- **An export to move or keep, not a backup.** Clair › Export Clair Data… saves a file that any Clair imports. The import adds to what's there, as from any browser, and never puts Clair back as it was.
- **Sync is the user's own iCloud, and it's off until they turn it on.** It keeps one sidebar on every Mac, Today tabs included, so a tab closed on one closes on the others, as in Arc. When two sidebars meet, the user picks one; they are never combined. Nothing else syncs but the time for automatic closing ([ADR 011](adrs/011-sync-through-cloudkit.md)).
- **A backup of the sidebar each day,** on each Mac, for when something goes wrong: Help › Troubleshooting › Restore Sidebar…. Clearing the history leaves the backups, so a closed tab's address stays in them until newer ones take their place. A reset deletes them.
- **Version 1.0.0 is the MVP:** the vertical sidebar with folders, pinned tabs, favorites for each profile, Spaces that share profiles many to one, the command bar on Chromium's `AutocompleteController`, resetting a pinned tab to its URL, a split view of two panes, Peek, and the update banners.

## Where Clair differs from Arc on purpose

Each of these was decided by the author. A pass that matches Clair to Arc must leave them alone.

- **History, not an archive.** Arc's Archive menu is Clair's History menu, and nothing is archived.
- **Clair's shortcuts come before the page.** A page never receives a Space's or a tab's number shortcut while there is something for it to act on, nor Shift+Cmd+C while there is a URL to copy.
- **One wording for Clear.** The Clear button's tooltip reads "Clear unpinned tabs" in an incognito window as in a regular one, where Arc's incognito tooltip reads "Clear Today tabs". Guest windows have no Clear.
- **One weight for the tab switcher's titles.** Every card's title is medium, where Arc's selected one is semibold, so no text shifts as Ctrl+Tab moves the selection.
- **A double-click selects the name.** Renaming a tab by double-clicking its row selects the whole name, as Rename… does, where Arc puts the caret where you clicked.
- **Emoji for a tab's icon.** Change Icon… on a tab, a pinned tab or a favorite opens macOS's emoji picker, as a Space's does, where Arc's own picker also has 56 glyphs. A folder and a split as a whole take no icon, where Arc's do: a folder's shows whether it's open, and a split shows its pages'.
- **Favorites and profile names sync,** where Arc's sync left them out. So the New Profile dialog has no line saying that profiles aren't synced.
- **Duplicate keeps what the user chose.** A copy of a tab, a pinned tab, a favorite or a split has its custom name and icon, so it can be told apart from the site's other tabs as the first one is.
- **A blank window's tabs are its own.** They come back after a quit only with "When opening Clair, restore windows from previous session" on, though every Space's tabs always do: they're in no Space, so with the setting off there is no window for them to be in. An update brings them back whatever the setting, since the user didn't choose to quit.
- **Restore Last Closed Tab brings back a blank window,** and with no regular window open it brings back whichever window or tab closed last, a blank one's included, where the Dock icon and New Window bring back only the regular window.
- **No Clear button in a blank window.** Its header has "Move to…" in that place. Tabs › Clear Unpinned Tabs clears it.
- **A swipe between Spaces stops at the ends.** Past the first or last Space the sidebar resists and springs back. It never opens the New Space form, as Arc's does past the last one, which is easy to do by accident, nor wraps around as the shortcuts do.
- **Move to › starts with Favorites.** It lists Favorites, beside a star, before the other Spaces, and leaves out the Space the tab is in, where Arc lists every Space with a tick on it.
- **A pinned tab's or favorite's menu has no close item.** It ends with Remove Pin or Remove Favorite, as Arc's do. Its page closes with Cmd+W, or a pinned row's −, once it's selected.
- **Remove always deletes.** Remove Pin, Remove Pins and Remove take the item out of the sidebar and close its page; Unpin Tab, which moves it to Today, is only in the Tabs menu.
- **Two of Arc's site searches are left out.** Clair adds Arc's list of sites to every profile's search engines, without `twitter.com`, which is defunct (X stays, as `x.com`), and without Asana. As in Arc, a site Chromium collects by itself stays inactive until the user activates it.
- **Chromium's page info, not Arc's.** The Site Control Center's pill opens Chromium's page info, not the certificate, and says "Secure" or "Not Secure" only where Chromium rates the page, else "Site Info", and the pinned extensions always have their own row.
- **Ad blocking's own page.** The three switches are on Settings › Privacy, as Dia's, with "Customize…" for the lists, where Arc has them on General with "Turn Off All". A category is on while any of its lists is, and a regional list counts as "Block ads". Clair adds uBlock Origin's Quick fixes to Arc's lists, and asks about blocking in onboarding, where the regional lists for the Mac's first language are on already.
- **An import leaves ad blockers behind.** Extensions that block ads, by Dia's list of them, start unticked beside a warning triangle, and ticking one asks first, since two ad blockers slow pages or break them.
- **Capture Full Page opens in Preview,** as a document that isn't saved yet, so closing it asks, where Arc has an editor of its own. Clair scrolls through the page first, behind a still picture of it, so that what loads on scroll is in the capture, and takes at most 8 seconds for it. The Site Control Center has one wide button for it, where Arc has a row of four.
- **More room in the Site Control Center.** Its content is 14 pt from the popover's edges, as the protected media balloon's is, where Arc's is 10 pt.
- **A popover's buttons sink when pressed.** The raised buttons of the Site Control Center and the protected media balloon darken and shrink a little under a press, where Arc's don't change.
- **A Peek's own details.** Its round buttons are 34×33 pt, white or, in Dark Mode, dark grey; they rise under the pointer and shrink while pressed. Confirm waits half a second after an Esc the page keeps, so it doesn't show on every Esc a page uses, and a second Esc meanwhile closes the Peek. Its close shrinks a picture of its page, and expanding it swells the card.
- **The system's switch in the Site Control Center.** A setting for the page's site is a row with a standard macOS switch, where Arc draws a control of its own.
- **Developer mode goes by site.** Turning it on or off applies to the page's site, as the switches beside it in the Site Control Center do, where Arc keeps it by host. It's on by default for every address Chromium counts as this computer's, `[::1]` and the rest of `127.0.0.0/8` included.
- **The developer bar keeps the navigation where the sidebar can't.** In a split, a developer mode pane's bar has back, forward and reload, where Arc moves them to the sidebar while that pane is focused, so the sidebar's top row doesn't change as the focus moves. With the sidebar hidden, the bar leads with them and the sidebar toggle.
- **The developer bar's URL has its own suggestions.** It's edited in Arc's panel over the bar, but the panel lists only what Chromium suggests: no switching to an open tab and no site search, which the command bar has. A click opens it as Cmd+L does, with the whole URL selected.
- **The developer bar's "i" is always an "i".** It opens Chromium's page info, where Arc shows a lock on a site that isn't local, and the bar has no not-secure icon: after a certificate warning, only page info and the Site Control Center say that the page isn't secure.
- **The toolbar takes its page's colour,** a split's pane headers and a Peek's toolbar too, but not the developer bar, with light or dark symbols by how light that colour is, whatever the Mac's appearance. Arc's stays grey on most pages.
- **Lighter rows, buttons and fields.** The active tab's row and a hovered row or button are fainter than Arc's in Light Mode. In Dark Mode the sidebar, its rows, the URL field and the tiles, the command bar and the tab switcher take macOS's own colours, lighter than Arc's near-black. The active row looks the same in a window that isn't key. Tooltips show after 0.55 seconds, where Arc's take about 0.47.
- **Folders.** The icon is 16 pt and shaded, and grey in Dark Mode, where Arc's takes its Space's colour in both. The name is medium, not semibold, and two quick clicks on it rename the folder, where Arc renames one only from its menu.
- **Tab rows and drags.** A tab's row comes and goes in 0.22 seconds, where Arc's takes 0.1. A tab's row opens as the button is released, where Arc's opens on the press, so a tab can be dragged from the list, onto a split's pane too, while the page stays as it is. A folder takes a drop on the middle of its row while it lists tabs too, a Today tab dropped on a pinned tab's row makes a pinned split of the two, where Arc makes a Today split with a copy.
- **The drop zone says what it does.** A tab dragged over a half of the page shows "Add Left Split" or "Add Right Split" in the drop zone, where Arc's is blank.
- **A short confirmation is a capsule.** "Copied Link", "Copied Links" and "Cannot Add New Pane" show where the notices do, with their motion and time, but in a small capsule of the window's colour, not a tinted card.
- **A shared tab's row, or its chip in a split's, has a ring,** yellow as its page's border, where Arc shows the red dot it has for the camera and the microphone. The dot keeps that one meaning on a row.
- **The media player's own rules.** Its cards fade in and out, and keep the order their tabs started in, with up to two edges behind the front one. A card's title goes back to the tab, a tab left paused has no card, and one whose media ended keeps its card for 2.5 seconds, in case a next track follows.

## Left out

Not built, by decision.

- **Arc's other products and services:** Little Arc, Easels, Capture of a chosen area and its editor (Capture Full Page is built), Library, Boosts, themes, Cast, Live Folders, and anything that needs an Arc account.
- **Splits of more than two panes,** stacked splits and Arc's grid.
- **Customizable shortcuts.**
- **From the export:** passwords, cookies, sign-ins and autofill; extensions' own data; Chromium's own settings, such as site permissions and search engines; what belongs to one Mac, such as download folders and the sidebar's width; and a password on the file.
- **From sync:** history, bookmarks, logins, extensions, link rules and every setting but the time for automatic closing.
- **From the import:** passwords, cookies, sign-ins, autofill and payment methods; Safari's tabs and extensions; Firefox and other browsers that are neither Chromium nor Safari.
