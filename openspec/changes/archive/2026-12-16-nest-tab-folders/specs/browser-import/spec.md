# Spec Delta

## ADDED Requirements

### Requirement: Folders from an import before nesting
Folders that an earlier version of Clair imported flat, named with their path, such as "Parent / Child", SHALL stay as they are. Importing the same source again SHALL bring their folders over nested, with their tabs, beside them.

#### Scenario: Importing again after the update
- **WHEN** an earlier version of Clair imported "Child" as the folder "Parent / Child", and the user imports the same Arc data again
- **THEN** "Parent / Child" stays with its tab, and "Parent" now holds "Child" with that tab too

## MODIFIED Requirements

### Requirement: Pinned tabs and folders from an import
A Space's pinned tabs, folders and pinned splits SHALL come over at the end of its pinned section, in the source's order, each pinned tab with its pinned URL, title and custom name, and folders closed. Arc's pinned URL SHALL be the URL Arc keeps for the pin. Folders SHALL keep their nesting, up to the 7 deep folders allow (`tab-folders`). A deeper folder, unless it holds only folders, SHALL come over right after the seventh, named with its path from there, such as "G / H".

#### Scenario: Nested folder
- **WHEN** Arc's "Space 1" has the folder "Parent Folder" holding a split and the folder "Child Folder" with "RENAMED TAB"
- **THEN** Clair's "Space 1" shows "Parent Folder" holding the split, then, in it, the folder "Child Folder" holding the pinned tab named "RENAMED TAB"

#### Scenario: Deeper nesting
- **WHEN** Dia's group "A" holds only the group "B", which holds "C" with one tab
- **THEN** Clair shows "A" holding "B", "B" holding "C", and "C" holding the tab

#### Scenario: As deep as the source goes
- **WHEN** Arc's "Space 1" has folders nested seven deep, "A" to "G", each with a tab
- **THEN** Clair's "Space 1" has "A" to "G" nested the same way, each with its tab

#### Scenario: A deeper folder holding only folders
- **WHEN** a source's folder "G", the seventh deep, holds only "H", "H" holds only "I", and "I" holds one tab
- **THEN** "G" comes over, and right after it the folder "G / H / I" holding the tab, without a folder "G / H"

#### Scenario: Deeper than Clair allows
- **WHEN** a source's folder "G", the seventh deep, holds the folder "H" with one tab
- **THEN** "G" comes over in the sixth folder, and right after it there the folder "G / H" holding the tab

### Requirement: Importing again
Importing from the same source again SHALL NOT duplicate what came over before. A favorite, pinned tab or Today tab whose URL already shows in the same place, the same favorites, Space section or folder, a split when a split there holds both its URLs, and a bookmark whose URL is already in the same folder SHALL be skipped and counted in the summary as already in Clair. A folder or a bookmarks folder whose name matches one in the same place SHALL merge into it.

#### Scenario: Second import
- **WHEN** the user imports Arc's profiles twice, so the second import merges into the profiles the first created
- **THEN** the second import adds nothing that the first brought, and its summary says those items were already in Clair

#### Scenario: Nested folders twice
- **WHEN** Arc's "Space 1" has "Parent" holding "Child" with one tab, and the user imports it twice
- **THEN** Clair's "Space 1" has one "Parent" holding one "Child" with one tab
