# Design

## Context

See `proposal.md` for the motivation.

- `LaunchContext::FindManifest` (`launch_context_posix.cc`) looks for `<host>.json` in `DIR_USER_NATIVE_MESSAGING`, then in `DIR_NATIVE_MESSAGING`. In Clair these are `~/Library/Application Support/Clair/NativeMessagingHosts`, which follows `--user-data-dir`, and `/Library/Application Support/Clair/NativeMessagingHosts`, which `data-paths.patch` sets.
- #75 moved every system-wide path to Clair's folder so that no other browser's configuration leaks in. For native messaging, that also cut off every app that registers only for Chrome.
- `GetUserAgentBrandList` (`user_agent_utils.cc`) adds a browser brand only in builds without Chromium's branding. Clair's engine has Chromium's branding, so it sends "Chromium" and the made-up brand that every Chromium browser adds.
- `verify-app.sh` fails when the framework contains `Library/Google/Chrome`.

## Goals / Non-Goals

**Goals:**

- Follow Helium in both places, with patches small enough to survive engine updates.
- Keep the rest of #75: no other path goes back to another browser's folder.

**Non-Goals:**

- Copying or linking registrations into Clair's folder.
- Folders of browsers other than Chrome.
- Making a native app accept Clair when it checks the browser's name or signature.

## Decisions

### D1. Look in Chrome's folders at lookup time

`FindManifest` gets two more places, in Helium's order: Clair's user folder, Chrome's user folder, Clair's system folder, Chrome's system folder. The user-level ones are skipped when policy forbids user-level hosts, as today.

- **Replacing Clair's folders with Chrome's, as Brave does:** rejected. It would break registrations people already made for Clair, such as this user's symlink.
- **Copying registrations at launch, as Ardia also does for some apps:** rejected. The copies go stale when an app moves or is removed, and need code to keep them in step.

### D2. Two new path keys, for macOS only

`chrome_paths` gets `DIR_CHROME_USER_NATIVE_MESSAGING`, which is `DIR_APP_DATA` plus `Google/Chrome/NativeMessagingHosts`, and `DIR_CHROME_NATIVE_MESSAGING`, which is `/Library/Google/Chrome/NativeMessagingHosts`. Neither creates its folder. Helium's Linux, Windows and Android parts are left out. Chrome's user folder doesn't follow `--user-data-dir`, since apps register in the default one.

### D3. Chromium's own checks stay as they are

A registration still names the extension IDs that may use it, and Chromium still checks the ID, the host's name and its path. Clair adds no prompt: an extension needs the `nativeMessaging` permission, which its install dialog lists.

### D4. Leave Apple Passwords' helper out of Chrome's folders

macOS registers `com.apple.passwordmanager` in `/Library/Google/Chrome/NativeMessagingHosts`. The helper has a parent launch constraint: `codesign -dvvvv` on macOS 27.3 lists the browsers that may start it, without Clair, and the entitlement `com.apple.developer.web-browser.public-key-credential`, which Clair doesn't have. Ardia found that macOS kills the helper at each connection from any other parent, and leaves a crash report. The two Chrome lookups skip that one name, so the iCloud Passwords extension gets "not found", as it does now.

- **Checking the entitlement at run time, as Ardia does:** rejected while Clair can't have it. Whoever adds the entitlement removes the skip, and the patch's header says so.

### D5. The brand is a constant, as in Helium

`GetUserAgentBrandList` passes "Google Chrome" in place of the optional brand. This covers the short and full version lists, the headers and `navigator.userAgentData`, which all come from this function.

- **"Clair" as the brand:** rejected. It's honest, but a site that checks for Chrome still turns it away, and it singles out Clair's users.
- **Only on chosen sites:** rejected. It needs a list to maintain, and nobody here can say which addresses matter to a company's own extension.

### D6. Both patches go with Helium's others

They are `engine/patches/helium/chrome-native-messaging-hosts.patch` and `engine/patches/helium/chrome-ua-brand.patch`, each crediting Helium in its header. The first comes right after `clair/data-paths.patch` in the series, since both change `chrome_paths.cc`.

### D7. `verify-app.sh` allows one exact path

The check takes every string in the framework that starts with `Library/Google/Chrome`, and fails unless it is exactly `Library/Google/Chrome/NativeMessagingHosts`. Dropping the entry from the list would let the cloud enrollment paths come back unnoticed.

### D8. One runtime test for both

The behavior is the engine's and involves another process, so it's a runtime test. A test extension calls a test host, and the same launch reads the brands. The host's registration goes in the real `~/Library/Application Support/Google/Chrome/NativeMessagingHosts`, under a name only this test uses. The test removes it afterwards, with any folder it had to create, so the import tests don't find a Chrome that isn't there.

## Risks / Trade-offs

- **An app may refuse Clair even once it's found,** as JumpCloud's helper refuses Ardia. → The release note doesn't promise that every app works.
- **The reported extension may still fail,** since nobody here can test it. → Ask the user to try the release without their symlink, and to send the native messaging log if it fails.
- **Sites may offer Clair what only Chrome has,** such as protected media. → Check the protected media message by hand on the new engine.
- **The Chrome Web Store may show Clair other text.** → Check by hand that the button still says "Add to Clair" and no banner suggests Chrome.
- **Clair becomes invisible in sites' statistics.** → Accepted: it follows Helium, by the author's decision, and is recorded in `docs/product.md`.

## Migration Plan

Nothing stored changes. Registrations in Clair's folders keep working and keep priority. To roll back, remove the two patches from the series and build the engine again.
