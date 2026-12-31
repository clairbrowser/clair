# Tasks

## 1. Native messaging hosts registered for Chrome

- [x] 1.1 Add `engine/patches/clair/native-messaging-hosts.patch` after `clair/data-paths.patch` in `engine/patches/series`: Chrome's two folders in place of Clair's, the user's created only where Chrome's data folder is, and the skip of `com.apple.passwordmanager` (design D1, D2, D4, D6). Its header gives the reasons and says when the skip can go. In the same step, take the native messaging hunk and its header line out of `data-paths.patch`. Verify that the whole series applies with no fuzz on a copy of the patched tree.
- [x] 1.2 In `scripts/package/verify-app.sh`, allow exactly `Library/Google/Chrome/NativeMessagingHosts` and fail on any other string that starts with `Library/Google/Chrome` (design D7). Add both cases to `verify-app.test.sh`, and verify with that test and `shellcheck -S warning`.

## 2. The brand in client hints

- [x] 2.1 Add `engine/patches/helium/chrome-ua-brand.patch` to the series (design D5, D6), crediting Helium. Verify that the series still applies with no fuzz.
- [x] 2.2 Record in `docs/product.md` that Clair names itself "Google Chrome" in client hints, and why. Verify that it agrees with the `app-identity` delta.

## 3. The engine and the runtime test

- [x] 3.1 Add a test extension with the `nativeMessaging` permission in `tests/runtime/extensions/`, and a test host that answers one message. Add one runtime test that registers the host in Clair's folder, which isn't used, and in Chrome's folder for the user, checks the answers, and reads `navigator.userAgentData` (design D8). It removes the registration even when it fails, and skips the host's steps without Chrome's data folder. Verify that the suite compiles with `build-for-testing`.
- [ ] 3.2 Push the branch and build its engine: `gh workflow run engine.yml -f ref=<branch>`. Verify that the run publishes `chromium-engine-<key>`.
- [ ] 3.3 Run the new test locally on that engine, under the screen lock, with `-only-testing:`. Verify that it passes, with the host's steps run, and that its registration is gone from Chrome's folder.
- [ ] 3.4 Run `verify-app.sh --engine` on the new engine. Verify that it passes.

## 4. Checks on the built app, and the release note

- [x] 4.1 With the iCloud Passwords extension, verify that connecting says the host wasn't found and that `~/Library/Logs/DiagnosticReports` has no new report for its helper.
- [x] 4.2 In the Chrome Web Store, verify that the button reads "Add to Clair", that an extension installs, and that nothing suggests switching to Chrome.
- [x] 4.3 On a site with protected media, verify that Clair's message still shows (`protected-media`).
- [ ] 4.4 On macOS 27, after resetting Clair's privacy permissions, verify that a launch without `~/Library/Application Support/Google/Chrome` creates nothing there and shows no notification, and that a launch with only `NativeMessagingHosts` missing in it creates that folder, also with no notification.
- [x] 4.5 Add Changie fragments: a Fixed one for extensions that need an app registered for Chrome, without promising that every app accepts Clair, and Changed ones for Clair's own folders no longer being used and for the brand. Verify that `changie batch auto --dry-run` shows all three.

## Workflow follow-up

- Sync the deltas into `openspec/specs/`, then delete this change's folder in the same pull request.
- After the release, ask the user who reported it to try the extension again, and to send the native messaging log if it still fails.
