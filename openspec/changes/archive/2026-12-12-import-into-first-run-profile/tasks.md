# Tasks

This change touches the engine overlay, so the engine key changes and it needs an engine build (`gh workflow run engine.yml -f ref=<branch>`).

## 1. The engine

- [x] 1.1 Add `clair.first_run_profile_unclaimed` and `clair::ClaimFirstRunProfile()` to `clair_onboarding.{h,mm}`, set on the first run and cleared by Get Started and by a `ClairUI` without onboarding (design D1). Verify by reading the diff against D1.
- [x] 1.2 In `clair_importer.mm`, claim the placeholder whenever a planned profile uses the default profile, rename the default profile in place of creating one, and give the first Space brought into it the first run's Space (D1, D2). Verify by reading the diff against D1 and D2.
- [ ] 1.3 Build the engine. Verify that `engine.yml` passes and publishes `chromium-engine-<key>`.

## 2. Tests and docs

- [x] 2.1 Extend `OnboardingTests.testAnImportsTodayTabsOpenInTheFirstWindow`: after Get Started, Clair's profiles are Arc's "Work" and "Your Arc", and its Spaces "Space 1" to "Space 3", with no "Home". Verify that the runtime test target builds.
- [ ] 2.2 Verify by the runtime suite passing in `quality.yml`.
- [x] 2.3 Describe the placeholder in `docs/native-window.md`'s "Onboarding". Verify that the docs name files that exist.
- [x] 2.4 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
