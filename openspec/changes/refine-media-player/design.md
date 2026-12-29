## Context

`MediaPlayers` holds what's known of each tab with media, `MediaTabs` shares it between the regular windows, and `MediaPlayerState` gives each window its cards. `MediaPlayerStackView` shows them. The engine reports a tab's playback as playing, paused or none, and none covers both media that ended and a page that navigated away.

## Goals / Non-Goals

**Goals:** the cards in the proposal, the same in every regular window.

**Non-Goals:** the controls and their places, the notes, the pressed look, and the line at the tab list's end, which the list draws.

## Decisions

- **Whether a tab has a card is kept with the tab, not worked out from its playback.** A tab gets its card when it plays while some window doesn't show it, or as a window leaves it playing, and loses it as a window leaves it paused. Keeping this for each window would let two windows disagree, and a profile's browser made for a swap would miss the cards the last one had.
- **The order is the order the tabs' media first started in,** kept until the media is gone or the card is dismissed. A card made anew after a dismissal is the newest.
- **Media that's gone waits 2.5 seconds, whatever took it.** The engine doesn't say whether it ended or the page went away, and a music site may change its address between two tracks, so the address can't tell either. `MediaTabs` keeps one task for each tab, which the next track cancels.
- **The stack follows the cards in a `ModelEffect`,** since a card now comes and goes with an animation, which can't start in a layout pass. The other cards and the list move to make room in the same animation as the fan's.
- **A card that goes leaves the stack's list at once** and stays only as a view until it has faded, so it never counts for the height, the order or the pointer. The front card fades over the one that takes its place.

## Risks / Trade-offs

- A tab paused in one window and left there loses its card in the others too. This is the rule for a dismissed card, and keeps the windows alike.
- A page that navigates away keeps its card for up to 2.5 seconds.
