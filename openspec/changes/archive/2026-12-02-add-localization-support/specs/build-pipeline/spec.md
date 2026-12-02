# Spec Delta

## ADDED Requirements

### Requirement: Merge gate keeps the native layer's text translatable
The merge gate SHALL fail a pull request when text in the native layer can't be translated: a string looked up outside the native layer's own catalog, a view that shows literal text without the catalog, a string without a comment for translators, or a catalog that doesn't list exactly the strings the source uses. It SHALL NOT fail because a string lacks a translation, or for text a view marks as shown verbatim, the form for text that isn't Clair's.

#### Scenario: A lookup that would miss the catalog
- **WHEN** a pull request adds a string lookup that doesn't name the native layer's own bundle
- **THEN** the merge gate fails and names the file and line

#### Scenario: Literal text in a view
- **WHEN** a pull request adds a button whose title is a plain literal that bypasses the catalog
- **THEN** the merge gate fails and names the file and line

#### Scenario: A string the catalog doesn't list
- **WHEN** a pull request adds a string to the source without adding it to the catalog
- **THEN** the merge gate fails and names the string

#### Scenario: A string the source no longer uses
- **WHEN** a pull request removes a string from the source and leaves it in the catalog
- **THEN** the merge gate fails and names the string

#### Scenario: A string without a comment
- **WHEN** a pull request adds a string with no comment for translators
- **THEN** the merge gate fails and names the string

#### Scenario: Text marked as shown verbatim
- **WHEN** a pull request shows text through the form reserved for text that isn't Clair's, such as a page's title or a separator sign
- **THEN** the merge gate passes without examining the text

#### Scenario: An untranslated string
- **WHEN** the catalog has French and a pull request adds a string with a comment and no French translation
- **THEN** the merge gate passes

### Requirement: Native layer tests run in English
The native layer's unit tests and the runtime suite SHALL run Clair and its native layer in English, whatever the machine's language and whatever languages the catalog has, so a test can name a control by its English text. The probe SHALL launch Clair in English unless it's asked for another language.

#### Scenario: A machine in another language
- **WHEN** the catalog has German and the unit tests and the runtime suite run on a machine whose system language is German
- **THEN** the tests that expect English text, such as the menu item "Edit Pinned Page", pass

#### Scenario: The probe in another language
- **WHEN** the probe launches Clair with French asked for
- **THEN** that test copy of Clair runs in French
