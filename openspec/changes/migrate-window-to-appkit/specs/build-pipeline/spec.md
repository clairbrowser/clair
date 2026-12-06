# Spec Delta

## ADDED Requirements

### Requirement: Merge gate keeps SwiftUI out of the browser window
The merge gate SHALL fail a pull request in which a source file of the native layer uses SwiftUI, unless a list kept in the repository names that file as one that draws a dialog, the import flow, Settings or About, or a control only those use. The failure SHALL name the file. The list SHALL NOT name a file that doesn't exist or doesn't use SwiftUI.

#### Scenario: SwiftUI in a window file
- **WHEN** a pull request makes a file that isn't on the list import SwiftUI
- **THEN** the merge gate fails and names the file

#### Scenario: A dialog's file
- **WHEN** a pull request changes a file on the list that imports SwiftUI
- **THEN** this check passes

#### Scenario: A stale entry
- **WHEN** the list names a file that no longer imports SwiftUI
- **THEN** the merge gate fails and names the entry
