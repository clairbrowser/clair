# Tasks

## 1. Regional lists

- [ ] 1.1 Add `RegionalBlockLists`, from a region and a language to list IDs, and verify with unit tests for the spec's four locales and that every regional ID in `block_lists.cc` is mapped
- [ ] 1.2 Turn the locale's lists on with "Block ads", and keep a regional list that's on at launch while the user hasn't chosen; verify in `ContentBlockingTests`
- [ ] 1.3 Turn the locale's lists on as onboarding's privacy screen shows, unless the user has chosen; verify in `OnboardingTests`
- [ ] 1.4 Update `docs/content-blocking.md` and `docs/product.md`, and verify their statements against the code

## 2. Ad blocking extensions in the import

- [ ] 2.1 Add the known ad blockers' IDs and have `ImportFlow` untick them and ask before ticking one; verify in `ImportFlowTests`
- [ ] 2.2 Show the triangle, and the question in the import dialog and in onboarding, with the dialog's flow updates kept off the question; verify in `ImportDialogTests`
- [ ] 2.3 Sync the string catalog and verify with `scripts/check-localization.sh`

## 3. Together

- [ ] 3.1 Launch Clair on a first run with a German locale and an old browser holding an ad blocker; verify the ticks, the triangle, the dialog's buttons and keys, and the checked list
- [ ] 3.2 Add the Changie fragments and verify with `changie batch auto --dry-run`

## Workflow follow-up

- Sync the delta specs into `openspec/specs/`, then delete this folder in the same pull request
