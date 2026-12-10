# Spec Delta

## MODIFIED Requirements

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
