# Spec Delta

## MODIFIED Requirements

### Requirement: Changes to Chromium limited to hooks and identity
Clair's patches to existing Chromium source files SHALL be limited to macOS build fixes, identity and branding, versioning, hooks, the Google services "Google services Clair turns back on" allows (restoring their code, routing their requests through it and limiting what they send), the search defaults `search-engine` specifies, and native messaging folders (`extensions`). Other behaviour Clair adds SHALL live in the native layer or in new source files added to the Chromium tree.

#### Scenario: Reviewing Clair's patch series
- **WHEN** the patches in `engine/patches/clair/` and `engine/patches/helium/` are listed
- **THEN** each one is a build fix, an identity or branding change, a versioning change, a hook, the store and update restoration, the default search engine and its suggestions, or the native messaging folders, and none implements the updater, the update menu or the native window

#### Scenario: Reviewing the store restoration
- **WHEN** a patch that restores a Google service is read
- **THEN** the service is on "Google services Clair turns back on"'s list, and each hunk puts back code that ungoogled-chromium's patches removed for it, routes its requests through that code, or removes data from what it sends, and adds no other behavior

#### Scenario: Reviewing the native messaging folders
- **WHEN** the patch that sets the native messaging folders is read
- **THEN** it only makes them Google Chrome's, creates the user's only where Chrome's data folder is, and leaves Apple Passwords' helper out, and Chromium's checks of the registration and of the extension are unchanged
