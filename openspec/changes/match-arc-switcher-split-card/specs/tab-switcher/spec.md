# Spec Delta

## ADDED Requirements

### Requirement: A split's thumbnails
A split's card SHALL show each page as a thumbnail of its own, with rounded corners of about 4.5 points, in a frame that takes the preview's place, as in Arc: 4 points in from the frame's edges and 4 points apart. The frame SHALL be #161616 in Dark Mode and a light grey, #D1D1D1, in Light Mode, selected or not. Each thumbnail SHALL be as wide as its pane's share of the split.

#### Scenario: Equal panes
- **WHEN** the card of a split with equal panes shows
- **THEN** its two thumbnails are equally wide, with the frame showing around and between them

#### Scenario: Unequal panes
- **WHEN** the leading pane of a split takes 70 % of its width and the split's card shows
- **THEN** the leading thumbnail takes 70 % of the width the two thumbnails share

#### Scenario: One page has no preview
- **WHEN** one page of a split has no preview yet and the split's card shows
- **THEN** its thumbnail is blank, with its favicon in the middle, and both thumbnails keep their widths

### Requirement: What a split's thumbnail shows
A split's thumbnail SHALL show its page from the top, filling the thumbnail without distortion and without being enlarged past the size the page was shown at. A page wider in shape than its thumbnail SHALL lose its two sides equally. This SHALL hold for a split the window shows and for one it doesn't.

#### Scenario: A narrow pane in the background
- **WHEN** the window last showed a split whose panes are narrower in shape than their thumbnails, now shows another tab, and the split's card shows
- **THEN** each thumbnail shows its page's full width, from the page's top

#### Scenario: A pane wider than its thumbnail
- **WHEN** a split's page is wider in shape than its thumbnail
- **THEN** the thumbnail shows the middle of the page's top

#### Scenario: On a Retina display
- **WHEN** a split's card shows on a display with two pixels to a point
- **THEN** each thumbnail is as sharp as a single tab's preview

### Requirement: A split's favicons
A split's card SHALL show each page's favicon below that page's thumbnail, starting 2 points in from the thumbnail's leading edge, as a single tab's favicon starts from its preview's.

#### Scenario: Two favicons
- **WHEN** the card of a split of "News", on the left, and "Docs" shows
- **THEN** the favicon of "News" is below the left thumbnail's leading edge, and the favicon of "Docs" below the right one's

### Requirement: A preview's corners and shadow
Every card's preview, a split's frame included, SHALL have rounded corners of about 6.5 points and cast a soft black shadow, selected or not, as in Arc: 3 points down with a blur radius of 7 points, at 15 % in Light Mode and 40 % in Dark Mode.

#### Scenario: The appearance changes
- **WHEN** the system changes from Light Mode to Dark Mode and the switcher shows
- **THEN** each preview's shadow is at 40 %
