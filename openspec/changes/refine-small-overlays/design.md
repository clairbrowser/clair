# Design

## Context

`NoticeState` shows one notice at a time in `NoticePopupView`. The toast is a second, separate mechanism: `BrowserWindowModel.toast`, a timer in the window controller and a `CapsuleLabelView` in `WindowOverlaysView`.

## Decisions

1. **A confirmation is a notice.** `showToast(_:)` shows a `Notice` whose `look` is `.capsule`, and the toast's own state, timer and place go. Two views in the same corner would cover each other, so one at a time is the only sound outcome, and the motion, the time and the gestures come with it. The capsule stays `CapsuleLabelView`, which the split's drop label shares.
2. **A holder moves, not the content.** `NoticeHolderView` holds the card or the capsule and has the motion, the hover, the drag and the swipe, so a card replacing a capsule keeps the animation under way.
3. **The time is `NoticeState`'s.** It starts over whenever the notice or the pointer changes, and doesn't run for a notice that stays or that the pointer holds. A second Esc leaves full screen while its notice shows, so it follows.
4. **The protected media notice goes with its page,** by the rule its balloon has: it no longer goes by itself, and its button opens that page.
5. **The rest of a swipe is taken.** The popup is gone before the fingers lift, and the page below would get the rest and its momentum.
6. **The link status's growth is `StatusCapsuleState`'s,** counted from when the pointer came to the link, whatever the modifier keys do meanwhile.
7. **One wrapping rule for tooltips.** An address differs only in breaking anywhere and in having ten lines, as it's there to be read whole.

## Risks

- A notice can replace the protected media notice before it's answered. The site-controls button still shows the message's page, and a new visit shows it again, as today.
