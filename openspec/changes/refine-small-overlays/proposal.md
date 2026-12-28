# Proposal

## Why

The small views over the page don't behave as one. A copied link is confirmed at the bottom of the page and a copied address at the top, each with its own time and motion; a notice that asks a question goes before it's answered, and one with a button goes from under the pointer; none can be sent away. The link status hides most of a long address for good, and a long tooltip runs across the screen.

## What Changes

- **One place for what Clair says.** "Copied Link", "Copied Links" and "Cannot Add New Pane" show at the page's top right, with the other notices' motion and time, and keep their small capsule.
- **Notices wait when they should.** Every notice shows for 4.85 s. One with a button stays while the pointer is over it. The protected media notice stays until it's answered or closed with its new close button, or its page goes.
- **A swipe or a drag sends one away,** 16 pt right or up.
- **Quicker motion.** A notice springs in from 40% of its size, leaves in 0.08 s and bumps for a new message; with Reduce Motion on it only fades.
- **The link status shows a long address whole** after a second on the link, and dims the words a modifier key puts around the address.
- **Long tooltips wrap** at 280 pt, up to three lines.
- **↑ and ↓ in the find field** step through the matches.

**Out of scope:** the look of the confirmations' capsule, how long a tooltip waits, and the engine: `-showToast:` and the full-screen notices' calls stay.

## Capabilities

### Modified Capabilities

- `browser-window`: the notice popup, its motion, the confirmations in it, the link status and find's keys.
- `protected-media`: how long its notice stays.
- `page-toolbar`: the width and lines of the address's tooltip.
- `sidebar`: long tooltips.
