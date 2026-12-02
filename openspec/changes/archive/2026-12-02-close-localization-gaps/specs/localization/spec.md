# Spec Delta

## MODIFIED Requirements

### Requirement: Clair's text is translatable
Every piece of text Clair wrote that its native interface shows SHALL come from one string catalog with English as its source language, apart from the English text the next requirement names: menu items, buttons, labels, messages, placeholders, tooltips and accessibility labels. The items Clair adds to Chromium's menu bar, the titles it gives Chromium's own items, and Clair's wording that the engine shows SHALL come from it too.

#### Scenario: A translated menu item
- **WHEN** the catalog has a French translation of "Close Tab" and Clair runs in French
- **THEN** a Today tab's menu shows the French text

#### Scenario: An accessibility label
- **WHEN** the catalog has a French translation of a button's accessibility label and Clair runs in French
- **THEN** VoiceOver reads the French label

#### Scenario: An item Clair adds to Chromium's menu
- **WHEN** the catalog has a French translation of "Copy URL" and Clair runs in French
- **THEN** the Edit menu shows it in French, among Chromium's French items

#### Scenario: Hide Sidebar
- **WHEN** the catalog has French translations of "Hide Sidebar" and "Show Sidebar" and Clair runs in French
- **THEN** the View menu's item reads the French text for whichever applies

#### Scenario: A notice the engine words
- **WHEN** the catalog has a French translation of the hidden-pointer notice, Clair runs in French and a page hides the pointer
- **THEN** the notice reads the French text, with its key shown as a key

#### Scenario: The malware alert
- **WHEN** the catalog has French translations of the malware alert's sentences, Clair runs in French and an extension named "Example" is turned off as malware
- **THEN** the alert reads the French sentence, with "Example" as the extension names itself

#### Scenario: English
- **WHEN** Clair runs in English
- **THEN** every text reads as the capability specs give it

### Requirement: Text that isn't Clair's stays as it is
The native interface SHALL show without translating: page titles and URLs; names a user, a website or an extension gave; the name "Clair"; version numbers; and text Chromium supplies already in its own language, such as an extension prompt's wording. The alert shown when the native layer can't be loaded SHALL be in English.

#### Scenario: A Space's name in a sentence
- **WHEN** the catalog has French and the user deletes a Space named "Work"
- **THEN** the confirmation is the French sentence, with "Work" as the user wrote it

#### Scenario: Text from Chromium
- **WHEN** Chromium asks the native interface to confirm an extension's install on an Italian system, a language the catalog lacks
- **THEN** the permission lines read in Italian, as Chromium supplied them, and Clair's own text around them reads in English

#### Scenario: The native layer can't be loaded
- **WHEN** Clair can't load its native layer on a French system
- **THEN** the alert that says so is in English

#### Scenario: Text the engine titles
- **WHEN** the catalog has French translations of "Bookmark This Page…" and "Edit Bookmark…" and Clair runs in French
- **THEN** the Bookmarks menu's first item reads the French text for whichever applies: the engine sets the title, but the wording is Clair's

### Requirement: Names Clair gives
A name Clair gives to something it makes for the user SHALL be in the language shown when it's made: the first Space of a new installation, a new Space, a new folder, and a Space or folder an import brings without a name. From then on it SHALL be the user's name: Clair SHALL NOT change it when the language changes.

#### Scenario: English names
- **WHEN** Clair first runs in English, and the user then adds a Space in Manage Spaces and a folder with New Folder
- **THEN** the first Space is named "Home", and the two are named "New Space" and "Untitled"

#### Scenario: An imported folder without a name
- **WHEN** Clair runs in English and an import brings a folder that had no name
- **THEN** the folder is named "Folder"

#### Scenario: A name given in another language
- **WHEN** the catalog has French, Clair runs in French and the user makes a folder with New Folder
- **THEN** the folder has the French translation of "Untitled" as its name

#### Scenario: The language changes later
- **WHEN** that user later runs Clair in English
- **THEN** the folder still has its French name

#### Scenario: The first Space
- **WHEN** the catalog has French and Clair first runs on a French system
- **THEN** its first Space has the French translation of "Home" as its name, and keeps it when Clair later runs in English

#### Scenario: The first Space in a language the catalog lacks
- **WHEN** Clair first runs on an Italian system and the catalog has no Italian
- **THEN** its first Space is named "Home"

### Requirement: English only until a language is added
Clair SHALL ship English as the native interface's only language until a language's translations are added to the catalog. Adding a left-to-right language SHALL take only its translations and its entry among the project's languages, with no change to source code. A right-to-left language SHALL NOT be added.

#### Scenario: Before any translation
- **WHEN** the catalog has no translations and the system language is French
- **THEN** the native interface is in English

#### Scenario: Adding a language
- **WHEN** German translations are added to the catalog and German is added to the project's languages, with no other change
- **THEN** on a German system the native interface is in German, the text the engine shows included, apart from the alert shown when the native layer can't be loaded
