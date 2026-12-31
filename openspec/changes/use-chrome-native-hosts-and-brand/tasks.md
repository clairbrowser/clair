# Tasks

## 1. Native messaging hosts registered for Chrome

- [ ] 1.1 Add `engine/patches/helium/chrome-native-messaging-hosts.patch` after `clair/data-paths.patch` in `engine/patches/series`: the two path keys, the two extra lookups in `FindManifest`, and the skip of `com.apple.passwordmanager` (design D1, D2, D4, D6). Its header credits Helium and says when the skip can go. Verify that the whole series applies with no fuzz on a copy of the patched tree.
- [ ] 1.2 Say in `data-paths.patch`'s header that native messaging hosts are also looked for in Chrome's folders, and by which patch. Verify that the patch's hunks are unchanged.
- [ ] 1.3 In `scripts/package/verify-app.sh`, allow exactly `Library/Google/Chrome/NativeMessagingHosts` and fail on any other string that starts with `Library/Google/Chrome` (design D7). Add both cases to `verify-app.test.sh`, and verify with that test and `shellcheck -S warning`.

## 2. The brand in client hints

- [ ] 2.1 Add `engine/patches/helium/chrome-ua-brand.patch` to the series (design D5, D6), crediting Helium. Verify that the series still applies with no fuzz.
- [ ] 2.2 Record in `docs/product.md` that Clair names itself "Google Chrome" in client hints, and why. Verify that it agrees with the `app-identity` delta.

## 3. The engine and the runtime test

- [ ] 3.1 Add a test extension with a fixed ID and the `nativeMessaging` permission in `tests/runtime/extensions/`, and a test host that answers one message. Add one runtime test that registers the host in Chrome's folder for the user, checks the answer, checks that Clair's own registration wins once there is one, and reads `navigator.userAgentData` (design D8). It removes all it added, even when it fails. Verify that the suite compiles with `build-for-testing`.
- [ ] 3.2 Push the branch and build its engine: `gh workflow run engine.yml -f ref=<branch>`. Verify that the run publishes `chromium-engine-<key>`.
- [ ] 3.3 Run the new test locally on that engine, under the screen lock, with `-only-testing:`. Verify that it passes and that Chrome's folder is as it was before.
- [ ] 3.4 Run `verify-app.sh --engine` on the new engine. Verify that it passes.

## 4. Checks on the built app, and the release note

- [ ] 4.1 With the iCloud Passwords extension, verify that connecting says the host wasn't found and that `~/Library/Logs/DiagnosticReports` has no new report for its helper.
- [ ] 4.2 In the Chrome Web Store, verify that the button reads "Add to Clair", that an extension installs, and that nothing suggests switching to Chrome.
- [ ] 4.3 On a site with protected media, verify that Clair's message still shows (`protected-media`).
- [ ] 4.4 Add Changie fragments: a Fixed one for extensions that need an app registered only for Chrome, without promising that every app accepts Clair, and a Changed one for the brand. Verify that `changie batch auto --dry-run` shows both.

## Workflow follow-up

- Sync the deltas into `openspec/specs/`, then delete this change's folder in the same pull request.
- After the release, ask the user who reported it to remove their symlink, try the extension again, and send the native messaging log if it still fails.
