## MODIFIED Requirements

### Requirement: Copy URL from the menu bar
Edit SHALL offer Copy URL after Copy, on Shift+Cmd+C, as in Arc, copying the active tab's URL. Opt+Cmd+C SHALL still inspect an element. While there is a URL to copy, the shortcut SHALL act whatever the page does with the key, and the page SHALL NOT receive it. With none, as on a new tab page, the key SHALL go to the page as any other key. A page that holds the keyboard lock in full screen SHALL still receive it.

#### Scenario: Copying with the shortcut
- **WHEN** a page is focused and the user presses Shift+Cmd+C
- **THEN** the page's URL is on the pasteboard, Arc's "Copied Current URL" popup with a share button springs in at the card's top-trailing corner for about 5 seconds, and DevTools doesn't open

#### Scenario: A page that uses the shortcut
- **WHEN** a page handles Shift+Cmd+C and prevents its default, and the user presses Shift+Cmd+C with the page focused
- **THEN** the page's URL is on the pasteboard, and the page receives no key event for it
