# Spec Delta

## MODIFIED Requirements

### Requirement: Tabs always restored at launch
When Clair launches, it SHALL reopen the tabs that were open when it quit, as Arc does: Today tabs, and pinned tabs and favorites whose pages were open (`pinned-tabs`). They SHALL come back until the user closes them or Clair closes them as idle (`tab-auto-close`), with no setting to start without them: `chrome://settings` SHALL NOT show Chromium's "On startup" section, and a startup choice an extension or a stored preference makes SHALL be ignored. Incognito tabs SHALL NOT come back.

#### Scenario: Quit and relaunch
- **WHEN** a user who never changed a setting quits Clair with several tabs open and launches it again
- **THEN** those tabs are open again

#### Scenario: No "On startup" section
- **WHEN** the user opens `chrome://settings`
- **THEN** it has no "On startup" section

#### Scenario: A startup choice made elsewhere
- **WHEN** Chromium's startup preference is stored as "Open the New Tab page", or an extension sets startup pages, and the user quits with tabs open and relaunches
- **THEN** those tabs are open again, and no startup page opens

#### Scenario: After a crash
- **WHEN** Clair crashes with tabs open and is launched again
- **THEN** the tabs reopen

#### Scenario: Open pins
- **WHEN** the user quits with a pinned tab and a favorite open, and relaunches
- **THEN** both are open again, and the pinned tabs and favorites that weren't open are listed, still not open

#### Scenario: Tabs idle past the chosen time
- **WHEN** "Automatically close unpinned tabs" is 24 hours, and the user quits with a Today tab last shown 20 hours earlier and relaunches 5 hours later
- **THEN** the tab is restored and then closes shortly after the launch, and the restored tabs that aren't idle for 24 hours, and the pinned tabs and favorites, stay open
