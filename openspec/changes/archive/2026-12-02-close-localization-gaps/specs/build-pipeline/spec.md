# Spec Delta

## MODIFIED Requirements

### Requirement: Merge gate keeps the native layer's text translatable
The merge gate SHALL fail a pull request when text in the native layer can't be translated: a string looked up outside the native layer's own catalog, a view that shows literal text without the catalog, in SwiftUI or AppKit, a string without a comment for translators, or a catalog that doesn't list exactly the strings the source uses. Text marked as shown verbatim SHALL pass only as a value or a literal without words. A missing translation SHALL NOT fail it.

#### Scenario: A lookup that would miss the catalog
- **WHEN** a pull request adds a string lookup that doesn't name the native layer's own bundle
- **THEN** the merge gate fails and names the file and line

#### Scenario: Literal text in a view
- **WHEN** a pull request adds a button whose title is a plain literal that bypasses the catalog
- **THEN** the merge gate fails and names the file and line

#### Scenario: Literal text in an AppKit view
- **WHEN** a pull request gives an AppKit label, button, alert, tooltip or placeholder a plain literal with words in it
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
- **WHEN** a pull request shows a value through the form reserved for text that isn't Clair's, such as a page's title, or a literal sign such as "/"
- **THEN** the merge gate passes

#### Scenario: Wording marked as shown verbatim
- **WHEN** a pull request shows a literal with a word in it, such as "Save", through the form reserved for text that isn't Clair's
- **THEN** the merge gate fails and names the file and line

#### Scenario: An untranslated string
- **WHEN** the catalog has French and a pull request adds a string with a comment and no French translation
- **THEN** the merge gate passes
