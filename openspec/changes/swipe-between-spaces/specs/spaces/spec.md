# Spec Delta

## MODIFIED Requirements

### Requirement: Switching Spaces
A window SHALL show one Space at a time. The user SHALL be able to switch with the footer's Space switcher, with Spaces › Next Space (Opt+Cmd+Right) and Previous Space (Opt+Cmd+Left), with Spaces › the Space's name (Ctrl+1 to Ctrl+9 for the first nine), and with a swipe over the sidebar ("Swiping between Spaces"). Next and Previous SHALL wrap around at the ends of the list, as in Arc. Switching SHALL keep the window's frame, sidebar width and sidebar visibility.

#### Scenario: Switching from the footer
- **WHEN** a window shows "Home" and the user clicks "Work" in the footer's switcher
- **THEN** the sidebar shows "Work" and its tabs, and the card shows the tab last active in "Work" in this window

#### Scenario: Switching with the keyboard
- **WHEN** a window shows the first of three Spaces and the user presses Ctrl+3
- **THEN** the window shows the third Space

#### Scenario: At the end of the list
- **WHEN** a window shows the last of three Spaces and the user presses Opt+Cmd+Right
- **THEN** the window shows the first Space

#### Scenario: Switching while the command bar shows
- **WHEN** a window shows "Work" with no tab and the command bar open, as a new window does, and the user clicks "Home", where the window last showed "News", in the footer's switcher once
- **THEN** the command bar closes and the window shows "Home" on "News"

#### Scenario: Switching to another empty Space while the command bar shows
- **WHEN** a window shows "Work" with no tab and the command bar open, as a new window does, and the user clicks "Travel", which has no tabs, in the footer's switcher once
- **THEN** the window shows "Travel" with no tab, with its own command bar open

## ADDED Requirements

### Requirement: Swiping between Spaces
Swiping sideways with two fingers over the sidebar, docked or revealed, SHALL move the Space's header and list with the fingers, half a point for each point they scroll, as in Arc, with the neighbouring Space's beside them: the next Space's from the right, the previous one's from the left. The top row, URL field, favorites, footer and card SHALL stay as they are until the switch. The gesture's first movement SHALL decide whether it scrolls the list or swipes, and it SHALL NOT do both.

#### Scenario: Following the fingers
- **WHEN** a window shows "Home", followed by "Work", and the user swipes 120 points left over the tab list without lifting
- **THEN** "Home"'s header and rows are 60 points further left, "Work"'s show in the room they left, and the page, the favorites and the switcher still show "Home"

#### Scenario: Changing direction
- **WHEN** a window shows the second of three Spaces, and the user swipes left and then, without lifting, right past where the swipe began
- **THEN** the third Space's rows leave to the right, and the first one's come in from the left

#### Scenario: Scrolling the list
- **WHEN** the user starts scrolling a long tab list down and then moves sideways without lifting
- **THEN** the list scrolls and the Space stays in place

#### Scenario: A collapsed pinned section
- **WHEN** the pinned section of "Work" is collapsed, that of "Home" isn't, and the user swipes from "Home" to "Work"
- **THEN** each shows its pinned section as it is in that Space throughout

### Requirement: Letting go of a swipe
When the fingers lift with the content past half the sidebar's width, or moving fast that way, the window SHALL switch to the neighbouring Space, its content going on from where it is, at the fingers' speed, on the switch's spring. Otherwise, or when they move fast the other way, the content SHALL spring back and nothing SHALL change. One swipe SHALL move one Space at most.

#### Scenario: Past halfway
- **WHEN** a window shows "Home", followed by "Work", and the user swipes left until the content is past half the sidebar's width, rests and lifts
- **THEN** "Work" slides the rest of the way in, and the card shows the tab "Work" last showed in this window

#### Scenario: A flick
- **WHEN** the user flicks left over a short distance
- **THEN** the window switches to the next Space

#### Scenario: Not far enough
- **WHEN** the user swipes left, rests with the content short of half the sidebar's width, and lifts
- **THEN** the content springs back, and the window still shows the same Space and tab

#### Scenario: Flicking back
- **WHEN** the user swipes left until the content is past half the sidebar's width, then flicks right before lifting
- **THEN** the content springs back, and the window still shows the same Space

#### Scenario: A long swipe
- **WHEN** a window shows the first of three Spaces and the user swipes left over five times the sidebar's width
- **THEN** the window shows the second Space

#### Scenario: A Space of another profile
- **WHEN** "Work" uses another profile than "Home", and the user swipes from "Home" to "Work"
- **THEN** the switch looks as between two Spaces of one profile, with the favorites changing as the fingers lift

### Requirement: Swiping past the first or last Space
A swipe SHALL NOT wrap around. Before the first Space and after the last, the content SHALL follow the fingers less and less, with nothing beside it, and SHALL spring back as they lift, however far or fast they went.

#### Scenario: After the last Space
- **WHEN** a window shows the last of three Spaces and the user swipes left over twice the sidebar's width and lifts
- **THEN** the content moves less than a quarter of the sidebar's width, springs back, and the window still shows the last Space

### Requirement: Where a swipe does nothing
A swipe SHALL do nothing in an incognito or guest window, with one Space, or while the New Space form shows. Over the footer's switcher, while its strip has more Spaces than fit, it SHALL scroll the strip. A mouse wheel's sideways scroll and the momentum after a swipe SHALL NOT switch Spaces.

#### Scenario: One Space
- **WHEN** there is one Space and the user swipes over the sidebar
- **THEN** nothing moves

#### Scenario: A strip that scrolls
- **WHEN** there are more Spaces than the switcher's strip fits and the user swipes left over it
- **THEN** the strip scrolls, also at its end, and the window shows the same Space

#### Scenario: Over the page
- **WHEN** the user swipes right with two fingers over a page that has history
- **THEN** the page goes back, and the window shows the same Space

### Requirement: Swiping with Reduce Motion
With Reduce Motion on, nothing SHALL follow the fingers. The Space SHALL change at once as they lift, by the rules of "Letting go of a swipe".

#### Scenario: A swipe past halfway
- **WHEN** Reduce Motion is on, and the user swipes left over more than the sidebar's width and lifts
- **THEN** the sidebar stays still until the fingers lift, then shows the next Space without a slide
