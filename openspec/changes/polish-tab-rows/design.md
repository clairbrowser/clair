# Design

## Context

The tab list is an AppKit table whose cells read their tab as they lay out (`docs/native-window.md`). The line under it was drawn by whichever of the footer, the update banner and the media player's cards was right below it, from a flag in the window's model.

## Decisions

- **The list draws its own lines.** Each Space's page holds two, at its scroll view's edges, and shows them as it scrolls, resizes and changes its rows. The flag in the model and the three other lines go. Alternative: two flags in the model and a second set of lines, which would lay the sidebar out again as the list scrolls.
- **The active row yields its look, not its state.** The table tells its cells that "New Tab" is lit, and a cell draws itself as active only when it isn't. Its button, VoiceOver's selected state and the collapsed section still go by the active tab.
- **One spring for a row's scale,** on its layer's `sublayerTransform`, from the size it's drawn at: the press both ways, and the jump of a pinned split's −. A cell given another row drops it.
- **The second click undoes the first.** A folder opens or closes on every click, without waiting to see whether another comes. A quick second click on the name starts the rename and toggles the folder like any click, which puts it back. A click with Command or Shift isn't the first of a pair.
- **The ring stands for sharing on a row, the dot for the camera and the microphone,** so the two can show together. A chip and a tile have no room for a ring of their own, and keep the dot for both.
- **The folder icon's panels are gradients masked by their paths,** under an outline of the same path, so the shade and the shape tween together. In Dark Mode they're mixed from the sidebar's own colour and are opaque: the front has to hide the back.

## Risks

- A folder clicked twice fast to open and close it is renamed. Only within 0.25 s, only on the name, and Esc leaves the name.
- A tab shared with a page shows no tooltip on its row for it. VoiceOver reads it, and the page's card has its border.
