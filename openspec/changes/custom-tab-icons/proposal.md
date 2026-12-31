# Proposal

## Why

Tabs of one site look the same in the sidebar, and a favorite's tile shows nothing but its icon, so two favorites of one site can't be told apart. Arc lets the user change the icon of a favorite, a split and a Today tab (`docs/reference/arc-window.md`, "Context menus"); Clair has custom names for tabs, but no custom icons.

## What Changes

- **Change Icon…** in the menu of a Today tab, a pinned tab and a favorite opens macOS's emoji picker, and the emoji chosen shows in place of the page's icon. **Remove Icon** brings the page's icon back.
- A custom icon lasts as long as a custom name does: through navigation, pinning and unpinning, moves and relaunches. It also stays while a pinned tab is away from its pinned URL.
- **Duplicate copies the custom name and the custom icon.** Today it drops the name. This holds for every copy Clair makes of a tab: Duplicate on a tab, pinned tab or favorite, open or not; each page of a duplicated split, and the split's own name; and the copy of a pinned tab or favorite that a new split takes. A duplicated folder's tabs, which already keep their names, keep their icons too.

Not in this change:

- An icon for a folder, or one for a whole split. Arc has both.
- Arc's grid of 56 glyphs beside its emoji. Clair's Spaces take only emoji too.
- Bringing custom tab icons over from Arc: where Arc stores them isn't known.
- Change Icon… for several selected tabs, which Arc shows disabled.

## Capabilities

### New Capabilities

- `tab-icons`: giving a tab, pinned tab or favorite an emoji as its icon, where it shows, how long it lasts and what copies it.

### Modified Capabilities

- `tab-names`: Duplicate gives the copy the custom name.
- `sidebar`: a Today tab's menu gains Change Icon… and Remove Icon.
- `pinned-tabs`: the same in a pinned tab's menu; a custom icon shows while the tab is away from its pinned URL; Duplicate keeps the name and icon.
- `favorites`: the same in a favorite's menu.
- `split-view`: Duplicate keeps the split's name and its pages' names and icons, and so does the copy of a pinned tab or favorite in a split.
- `tab-folders`: a duplicated folder's tabs keep their custom icons; the popover shows a custom icon.
- `tab-selection`: the menu of several tabs has no Change Icon….

## Impact

- **Contract:** `native/ClairHost.h` gains a custom icon on `ClairTab` and `ClairPin`, and a call to set each. The comments on the calls that copy a tab change.
- **Engine:** `clair_pin_store`, `clair_space_tabs`, `clair_space_session`, `clair_splits`, `clair_browser_window` and `clair_native_layer` in the overlay. No Chromium patch changes. It needs an engine build.
- **Saved data:** one optional key more in a `clair.pins` record and one more session tag. Nothing saved is converted.
- **ClairUI:** the three menus, the icon picker, `PageIconView`, and each place that shows a tab's or a pin's icon.
