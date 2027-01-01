# tab-auto-close Specification

## Purpose

Closing Today tabs the user hasn't looked at for the time chosen in Settings, so the sidebar's unpinned tabs don't pile up, while pinned tabs and favorites stay.

## Requirements

### Requirement: Idle Today tabs close
While the "Automatically close unpinned tabs" setting (`settings-window`) isn't Off, Clair SHALL close every Today tab of a regular profile, in every Space and window, that has been idle for at least the chosen time: 12 hours, 24 hours, 3 days or 7 days. A tab's idle time SHALL count from the last time it or its Peek showed in a window, or from when it opened if it never showed, and SHALL include the time Clair was quit. While the setting is Off, no tab SHALL close this way.

#### Scenario: An idle tab
- **WHEN** the setting is 12 hours and a Today tab of "Work" last showed 13 hours ago
- **THEN** the tab closes, and the sidebar no longer lists it

#### Scenario: A recently viewed tab
- **WHEN** the setting is 12 hours and a Today tab last showed 11 hours ago
- **THEN** the tab stays

#### Scenario: A tab opened in the background
- **WHEN** the setting is 12 hours and a link was opened in a background Today tab 13 hours ago and never shown
- **THEN** the tab closes

#### Scenario: A Peek viewed recently
- **WHEN** the setting is 12 hours, a Today tab last showed 13 hours ago and its Peek showed 1 hour ago
- **THEN** the tab and its Peek stay

#### Scenario: Time while quit
- **WHEN** the setting is 24 hours, the user quits with a Today tab last shown 20 hours earlier, and relaunches 5 hours later
- **THEN** the tab closes shortly after the launch

#### Scenario: Another Space and profile
- **WHEN** the setting is 12 hours, the window shows "Home", and "Work", of another profile, has a Today tab idle for 13 hours
- **THEN** that tab closes too

#### Scenario: Off
- **WHEN** the setting is Off and a Today tab has been idle for 30 days
- **THEN** the tab stays

### Requirement: Pinned tabs, favorites and folders stay
Automatic closing SHALL leave pinned tabs, pinned splits, favorites and the tabs in folders as they are, whether or not their pages are open and however long they have been idle.

#### Scenario: A pinned tab
- **WHEN** the setting is 12 hours and the pinned tab "Mail" has its page open and last showed 2 days ago
- **THEN** "Mail" stays pinned with its page open

#### Scenario: A favorite
- **WHEN** the setting is 12 hours and a favorite's page last showed 2 days ago
- **THEN** the favorite's page stays open

### Requirement: Tabs in use are kept
Automatic closing SHALL keep a Today tab, however long it has been idle, while any window shows it, a still of it, or it in a pane of a split, while it or its Peek plays sound, and while it or its Peek uses the camera, microphone or screen capture. Once that stops, its idle time SHALL count from then.

#### Scenario: The tab a window shows
- **WHEN** the setting is 12 hours and a window has shown the same Today tab for 13 hours
- **THEN** the tab stays

#### Scenario: Playing sound
- **WHEN** the setting is 12 hours and a Today tab last shown 13 hours ago is playing music
- **THEN** the tab stays

#### Scenario: Sound stops
- **WHEN** that tab then stops playing and stays hidden and silent for 12 more hours
- **THEN** the tab closes

### Requirement: A split closes as one
A Today split SHALL close by itself only once both its pages are idle for the chosen time, and then both pages SHALL close.

#### Scenario: One page viewed recently
- **WHEN** the setting is 12 hours and a Today split's left page last showed 13 hours ago and its right page 1 hour ago
- **THEN** the split stays, with both pages

#### Scenario: Both idle
- **WHEN** the setting is 12 hours and neither page of a Today split has been shown or in use for more than 12 hours
- **THEN** both pages close

### Requirement: Closing doesn't ask
Automatic closing SHALL NOT show a leave-page confirmation or any other dialog, and SHALL NOT change which tab or Space any window shows. Each tab it closes SHALL be in history, and SHALL come back with Restore Last Closed Tab, as a tab the user closed does.

#### Scenario: A page that would ask
- **WHEN** the setting is 12 hours and an idle Today tab's page asks before leaving
- **THEN** the tab closes without a dialog

#### Scenario: Restoring
- **WHEN** a Today tab closed automatically and the user chooses Restore Last Closed Tab
- **THEN** the tab comes back in its Space

### Requirement: When tabs close
Clair SHALL check for idle Today tabs once the previous session has been restored at launch, at least every five minutes while it runs, and within five minutes of the setting changing, without relaunching.

#### Scenario: Shortening the time
- **WHEN** the setting is 7 days, a Today tab has been idle for 2 days, and the user chooses 24 hours
- **THEN** the tab closes within five minutes

#### Scenario: Turning it off
- **WHEN** the user chooses Off
- **THEN** no tab closes automatically from then on

### Requirement: Private windows
Automatic closing SHALL leave the tabs of incognito, guest and blank windows alone.

#### Scenario: Incognito
- **WHEN** the setting is 12 hours and an incognito window has a tab hidden for 13 hours
- **THEN** the tab stays

### Requirement: Use on another Mac counts
While sync is on (`icloud-sync`), a synced Today tab's idle time SHALL count from when it was last shown or in use on any Mac that syncs. What Clair knows of another Mac's use MAY be up to an hour old.

#### Scenario: Used on the other Mac
- **WHEN** the setting is 12 hours, a Today tab last showed here 2 days ago, and the user looked at it on the other Mac 3 hours ago
- **THEN** the tab stays on both

#### Scenario: Idle on both
- **WHEN** the setting is 12 hours and neither Mac has shown a Today tab for 14 hours
- **THEN** the tab closes on both

### Requirement: Nothing closes before iCloud is heard
While sync is on, Clair SHALL close a synced Today tab by itself only when it has received every change from iCloud within the last hour. Tabs that don't sync SHALL close as without sync.

#### Scenario: Waking after a week
- **WHEN** the setting is 3 days, this Mac slept for a week while the user used a Today tab on the other Mac each day, and this Mac wakes
- **THEN** the tab stays

#### Scenario: Offline
- **WHEN** the setting is 12 hours, this Mac has been offline for a day and a synced Today tab has been idle for 20 hours
- **THEN** the tab stays until the Mac has been online and heard from iCloud
