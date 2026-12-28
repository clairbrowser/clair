# Design

## Decisions

- **The form slides as a Space does.** The pager already slides a page out and another in by an additive animation of their layers' positions, over views that are laid out where they end. The form uses the same: the window's own page leaves, rather than a copy of it, so its list keeps its scroll, and comes back if the form is cancelled on the way.
- **What tells a cancel from a switch.** The engine tells the window of another Space before `showSpace` returns, so the form's end and the Space's slide reach the pager together. A form that ends with no slide was cancelled.
- **A name is kept once.** The field reports its end once, by Return, "Done", Esc or the loss of the keyboard, with the Space it began on. Losing the keyboard because the edit was already ended, by another Space or by the icon picker, keeps the name and ends nothing else.
- **The wide item.** Only the pointer animates the compact strip, so a change of the current Space goes through the strip's ordinary layout.
- **The narrow form.** The profile popup is always the row's own subview, with a set of constraints for each place, so that no view moves between parents during a layout pass.

## Risks

- A sidebar at its narrowest shows eight Spaces rather than nine before it scrolls. The author chose the widths.
