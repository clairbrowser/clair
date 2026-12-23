# Spec Delta

## MODIFIED Requirements

### Requirement: Profiles separate browsing data
Each profile SHALL be a Chromium profile with its own cookies, logins, history, extensions, site permissions, downloads and settings. Spaces that use the same profile SHALL share all of these, and Spaces that use different profiles SHALL share none. The sidebar's downloads list SHALL still show every profile's downloads (`sidebar`, "Downloads of the whole app").

#### Scenario: Different profiles
- **WHEN** the user signs in to a site in a Space using the default profile and opens the same site in a Space using the "Work" profile
- **THEN** the site isn't signed in there

#### Scenario: Same profile
- **WHEN** the user signs in to a site in one Space and opens the same site in another Space using the same profile
- **THEN** the site is signed in there

#### Scenario: Extensions follow the profile
- **WHEN** an extension is installed and pinned in the default profile, and the user switches to a Space using "Work"
- **THEN** the sidebar and the Extensions menu show the extensions of "Work", without that one

#### Scenario: Chromium's downloads page
- **WHEN** a file was downloaded in a Space using "Work" and the user chooses "Show All Downloads" in a Space using the default profile
- **THEN** `chrome://downloads` lists the default profile's downloads, without that file
