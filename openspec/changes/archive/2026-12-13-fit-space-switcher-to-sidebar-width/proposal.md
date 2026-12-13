# Proposal

## Why

The footer's Space switcher looked the same at every sidebar width: 8 pt dots and 15 pt icons in items that only narrowed, down to 10 pt, when the room ran out. With many Spaces in a narrow sidebar, the icons and dots overlapped one another. Arc's switcher follows the sidebar's width: once its items narrow to 24 pt, it turns compact, every other Space shown as a small dot and the current one kept whole.

## What Changes

- **A compact switcher.** Once the items are 24 pt wide or narrower, every Space's item but the current one's shows a 4 pt dot, its icon too; the current one's keeps 24 pt and shows its icon, or its 8 pt dot, while the others narrow further, down to 10 pt.
- **Arc's room.** The switcher's room starts 1 pt after the downloads button and reaches the plus button, as Arc's, rather than leaving 2 pt each side, so it turns compact at the same widths as Arc's.

**Out of scope:** more Spaces than fit at the least width, which still push the plus button towards and past the sidebar's edge rather than sliding under it as Arc's do; and the hover fill of a compact item.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `sidebar`: adds "Space switcher follows the sidebar's width".
