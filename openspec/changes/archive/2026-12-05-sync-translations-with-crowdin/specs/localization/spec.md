# Spec Delta

## MODIFIED Requirements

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
