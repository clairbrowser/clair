# Spec Delta

## ADDED Requirements

### Requirement: Where native messaging hosts are found
When an extension connects to a native messaging host, Clair SHALL use the first registration of that host it finds in the user's Clair folder, the user's Google Chrome folder, the Mac's Clair folder and the Mac's Google Chrome folder, in that order. A registration in Google Chrome's folders SHALL be held to the same rules as one in Clair's: the extensions it allows, its format, and any policy that forbids hosts registered for one user.

#### Scenario: An app registered only for Chrome on the whole Mac
- **WHEN** an app has registered its host only in `/Library/Google/Chrome/NativeMessagingHosts`, and an extension that the registration allows connects to it
- **THEN** the host starts, and it and the extension exchange messages

#### Scenario: An app registered only for Chrome for the user
- **WHEN** an app has registered its host only in `~/Library/Application Support/Google/Chrome/NativeMessagingHosts`, and an extension that the registration allows connects to it
- **THEN** the host starts, and it and the extension exchange messages

#### Scenario: Registered for both browsers
- **WHEN** a host is registered in `~/Library/Application Support/Clair/NativeMessagingHosts` and in Google Chrome's folder for the user, with different programs
- **THEN** the program registered in Clair's folder starts

#### Scenario: An extension the registration doesn't allow
- **WHEN** an extension connects to a host whose registration in Google Chrome's folder doesn't list that extension
- **THEN** the host doesn't start, and the extension is told that access to it is forbidden

#### Scenario: Registered nowhere
- **WHEN** an extension connects to a host that none of the four folders has
- **THEN** the extension is told that the host wasn't found

### Requirement: Chrome's native messaging folders are only read
Clair SHALL look in Google Chrome's native messaging folders only when an extension connects to a host, and only for that host's registration. It MUST NOT create, change or delete anything there.

#### Scenario: Chrome was never installed
- **WHEN** a Mac has no Google Chrome folders and an extension in Clair connects to a host
- **THEN** no Google Chrome folder is created

#### Scenario: Resetting Clair
- **WHEN** the user resets Clair
- **THEN** the registrations in Google Chrome's folders are still there

### Requirement: Apple Passwords' helper left out
Clair SHALL NOT use the registration of Apple Passwords' helper, `com.apple.passwordmanager`, in Google Chrome's folders, since macOS lets only the browsers Apple accepts start it.

#### Scenario: The iCloud Passwords extension
- **WHEN** the iCloud Passwords extension connects to its helper, which macOS registered only in Google Chrome's folder
- **THEN** the extension is told that the host wasn't found, and macOS records no crash of the helper
