# localization Specification

## Purpose

Defines the language of Clair's native interface: where its text comes from, which language it shows beside Chromium's own translated interface, and what a user sees when a translation is missing.

## Requirements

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

### Requirement: The native interface follows Clair's language
For each launch, the native interface SHALL show the language Chromium's interface runs in when the catalog has that language, and English when it doesn't. It SHALL NOT show any other language, whatever further languages the system lists, except onboarding's welcome, which shows each shipped language's word in turn (`onboarding`, "The welcome in each language"). A regional variant the catalog lacks SHALL use the catalog's translation of that language without a region, when it has one.

#### Scenario: A language the catalog has
- **WHEN** the system language is French and the catalog has French
- **THEN** Chromium's menus and the native interface are both in French

#### Scenario: A language the catalog lacks
- **WHEN** the system language is Italian and the catalog has no Italian
- **THEN** Chromium's menus are in Italian and the native interface is in English

#### Scenario: A second language isn't used
- **WHEN** the system lists Italian first and French second, and the catalog has French but no Italian
- **THEN** the native interface is in English, not French

#### Scenario: A regional variant
- **WHEN** the system language is Canadian French or Latin American Spanish, and the catalog has French and Spanish without those regions
- **THEN** the native interface is in French or Spanish

#### Scenario: Another script
- **WHEN** the system language is Traditional Chinese and the catalog has only Simplified Chinese
- **THEN** the native interface is in English

#### Scenario: A variant the catalog doesn't cover
- **WHEN** the system language is the Portuguese of Portugal and the catalog has only Brazilian Portuguese
- **THEN** the native interface is in English

#### Scenario: Onboarding's welcome
- **WHEN** Clair runs in English, the catalog translates "Welcome" into French, and onboarding shows its welcome screen
- **THEN** the word shows in French in its turn, and every other text of the native interface stays in English

### Requirement: A missing translation shows English
A string the catalog doesn't translate into the language shown SHALL appear in English, while the rest of the native interface stays in that language. A key, a placeholder mark or empty text SHALL NOT appear in its place.

#### Scenario: A partly translated language
- **WHEN** Clair runs in French, and the catalog translates "Close Tab" into French but not "Copy Link"
- **THEN** a Today tab's menu shows the French text for Close Tab and "Copy Link" in English

#### Scenario: An untranslated sentence with a name
- **WHEN** Clair runs in French, the catalog has no French for the folder deletion title, and the user deletes a folder named "Reading"
- **THEN** the title reads "Delete your “Reading” folder?"

### Requirement: Counts and names sit in whole sentences
Text that includes a count SHALL be a whole sentence chosen for that count, so each language can word each of its plural forms, and the number SHALL be written in the system region's format. Text that includes a name SHALL be one sentence with a place for the name, so a translation can put the name where its grammar needs it.

#### Scenario: One tab
- **WHEN** Clair runs in English and the user deletes a Space with 1 tab and no folders
- **THEN** the message reads "Deleting it closes its tab."

#### Scenario: Several tabs
- **WHEN** Clair runs in English and the user deletes a Space with 3 tabs and no folders
- **THEN** the message reads "Deleting it closes its 3 tabs."

#### Scenario: Tabs and folders
- **WHEN** Clair runs in English and the user deletes a Space with 3 tabs and 2 folders
- **THEN** the message reads "Deleting it closes its 3 tabs and removes its 2 folders."

#### Scenario: A language with more plural forms
- **WHEN** the catalog translates the message into a language with one form for 2 to 4 and another for 5 or more, and the user deletes a Space with 5 tabs
- **THEN** the message uses the form for 5 or more

#### Scenario: A large number
- **WHEN** the system region is the United States and an import brought 1234 bookmarks
- **THEN** the summary's row reads "1,234 bookmarks"

#### Scenario: A name inside a sentence
- **WHEN** a translation of "Turn “Reading” into Space" puts the name at the end of its sentence
- **THEN** the folder's menu shows that sentence with "Reading" at the end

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

### Requirement: Left-to-right layout
The native interface SHALL lay out left to right in every language, including when Chromium's interface runs in a right-to-left language. Text in a right-to-left script inside it, such as a page's title, SHALL still read in its own direction.

#### Scenario: A right-to-left system language
- **WHEN** the system language is Arabic
- **THEN** the window, the sidebar's rows, the toolbar, the dialogs and Settings are laid out as they are in English

#### Scenario: A right-to-left page title
- **WHEN** a tab's page has an Arabic title
- **THEN** the title reads right to left within its row, and the row's icon and close button keep their sides

### Requirement: Clair's menus keep their places in every language
The menus and items the native interface adds to Chromium's menu bar, and the Chromium items it retitles, SHALL be in the same places with the same shortcuts whatever language Chromium's menus are in.

#### Scenario: The Spaces menu
- **WHEN** the system language is French
- **THEN** the Spaces menu sits directly after Chromium's View menu, as it does in English

#### Scenario: Items added to Chromium's menus
- **WHEN** the system language is French
- **THEN** Edit has Copy URL after Copy with Shift+Cmd+C, and View starts with Hide Sidebar on Cmd+S, then Hide Toolbar with Shift+Cmd+D

### Requirement: English only until a language is added
Clair SHALL ship English as the native interface's only language until a language is added. Adding a left-to-right language SHALL take only listing it as shipped for the translation sync, its entry among the project's languages and its translations in the catalog, with no change to source code. A language SHALL ship only once added, however much of it translators have done. A right-to-left language SHALL NOT be added.

#### Scenario: Before any translation
- **WHEN** the catalog has no translations and the system language is French
- **THEN** the native interface is in English

#### Scenario: Adding a language
- **WHEN** German is listed as shipped for the translation sync, added to the project's languages and its translations brought into the catalog, with no other change
- **THEN** on a German system the native interface is in German, the text the engine shows included, apart from the alert shown when the native layer can't be loaded

#### Scenario: A language translators have started
- **WHEN** translators have translated half of Clair into Italian in Crowdin, and Italian isn't added
- **THEN** on an Italian system the native interface is in English
