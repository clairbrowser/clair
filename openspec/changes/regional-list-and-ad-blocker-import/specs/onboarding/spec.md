# Spec Delta

## ADDED Requirements

### Requirement: The locale's regional lists
When the privacy screen shows and the user has never chosen which lists are on, Clair SHALL turn on the regional lists for the Mac's locale (`content-blocking`, "Regional lists for a locale"), and the lists dialog SHALL show them checked.

#### Scenario: A regional list for the locale
- **WHEN** a new user on a Mac whose region is Germany reaches the privacy screen and clicks "Customize…"
- **THEN** EasyList Germany is checked, and the user can uncheck it

#### Scenario: A regional list unchecked, then onboarding again
- **WHEN** that user unchecks EasyList Germany, quits before Get Started, and reaches the privacy screen on the next launch
- **THEN** EasyList Germany is still unchecked

#### Scenario: No regional list for the locale
- **WHEN** a new user on a Mac in English with the United States region reaches the privacy screen
- **THEN** every regional list is off

## MODIFIED Requirements

### Requirement: The privacy screen's buttons
The privacy screen SHALL have "Customize…" at the bottom leading corner and Continue at the bottom trailing corner, which Return chooses and which shows the location bar screen. It SHALL have no Back and no Skip. Esc SHALL do nothing on this screen.

#### Scenario: Continue
- **WHEN** the privacy screen shows and the user presses Return
- **THEN** the location bar screen shows

#### Scenario: Changing nothing
- **WHEN** a new user clicks Continue without touching a switch
- **THEN** ads and trackers are blocked, with the regional lists for the Mac's locale, and cookie banners aren't
