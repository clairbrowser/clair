# Spec Delta

## ADDED Requirements

### Requirement: Regional lists for a locale
The regional lists for the Mac's locale SHALL be those that cover the region set in System Settings or the first of its preferred languages, every one that does, and none when no list covers either. Clair SHALL take both from the Mac's settings alone, and SHALL NOT look up where the Mac is.

#### Scenario: By region
- **WHEN** the Mac is in English with the region Germany
- **THEN** the locale's list is EasyList Germany

#### Scenario: By language
- **WHEN** the Mac is in Korean with the region United States
- **THEN** the locale's list is List-KR

#### Scenario: Several lists
- **WHEN** the Mac is in English with the region Belgium
- **THEN** the locale's lists are AdGuard Français and AdGuard Dutch

#### Scenario: None
- **WHEN** the Mac is in English with the region United Kingdom
- **THEN** the locale has no regional list

## MODIFIED Requirements

### Requirement: Switching a category
Turning "Block trackers" or "Block cookie banners" on SHALL turn every list of its section on, and turning it off SHALL turn them all off. Turning "Block ads" on SHALL turn on every Ad Blockers list and every regional list for the Mac's locale ("Regional lists for a locale"), and leave the other regional lists as they are; turning it off SHALL turn every Ad Blockers list and every regional list off. Clair SHALL NOT remember which lists were on before a switch.

#### Scenario: Turning trackers on
- **WHEN** "Block trackers" is off and the user turns it on
- **THEN** EasyPrivacy and uBlock - Privacy are on

#### Scenario: Turning ads off with a regional list on
- **WHEN** EasyList and EasyList Germany are on and the user turns "Block ads" off
- **THEN** every Ad Blockers list and EasyList Germany are off

#### Scenario: Turning ads back on
- **WHEN** the user then turns "Block ads" on again
- **THEN** every Ad Blockers list is on, and EasyList Germany is on only if it's one for the Mac's locale

#### Scenario: A list turned off by hand, then the switch
- **WHEN** the user turns uBlock - Unbreak off, turns "Block ads" off, and turns it on again
- **THEN** uBlock - Unbreak is on

#### Scenario: Turning ads on where a regional list fits
- **WHEN** the Mac's region is Germany, every list is off, and the user turns "Block ads" on in Settings
- **THEN** every Ad Blockers list and EasyList Germany are on, and no other regional list is

### Requirement: Ads and trackers blocked by default
When the user has never chosen, every Ad Blockers list and every Trackers list SHALL be on, and every Cookie Banners list and regional list off, except the regional lists onboarding turned on (`onboarding`, "The locale's regional lists"), which SHALL stay on across launches. That SHALL hold for a new data folder and for one made by a Clair without content blocking. Once the user has changed a list or a category, Clair SHALL keep what they chose, including nothing on.

#### Scenario: A new user
- **WHEN** Clair launches on a new data folder
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: An existing user after an update
- **WHEN** a user of a Clair without content blocking updates and launches
- **THEN** "Block ads" and "Block trackers" are on, and "Block cookie banners" is off

#### Scenario: Everything turned off
- **WHEN** the user turns all three categories off and relaunches Clair
- **THEN** all three are off

#### Scenario: A regional list from onboarding
- **WHEN** onboarding turned EasyList Germany on, the user changed nothing, and Clair relaunches
- **THEN** EasyList Germany is on with the default lists

#### Scenario: An existing user in Germany
- **WHEN** a user who never chose a list, on a Mac whose region is Germany, updates and launches without onboarding
- **THEN** every regional list is off
