# Spec Delta

## ADDED Requirements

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
