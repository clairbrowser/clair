## 1. The preference and its toggle

- [x] 1.1 Add the full URL value to `ToolbarPreference`, and read it into each window's model. Verify with `ToolbarPreferenceTests` that a change reaches every window.
- [x] 1.2 Add the toggle below the window dragging one, and sync the string catalog. Verify with `scripts/check-localization.sh`.

## 2. The toolbar

- [x] 2.1 Split a tab's URL into what's before the host, the host and what follows. Verify with `URLDisplayTests`.
- [x] 2.2 Show it in the page headers, and cut its end before any control goes. Verify with `PageHeaderTests`, narrowing and widening a header with a long URL.

## 3. Finish

- [x] 3.1 Look at the toggle and the toolbar in a test copy, light and dark.
- [x] 3.2 Add the Changie fragment, sync the specs and delete this change.
