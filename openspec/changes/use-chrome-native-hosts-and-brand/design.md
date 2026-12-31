# Design

## Context

See `proposal.md` for the motivation.

- `LaunchContext::FindManifest` (`launch_context_posix.cc`) looks for `<host>.json` in `DIR_USER_NATIVE_MESSAGING`, then in `DIR_NATIVE_MESSAGING`. In Clair these are `~/Library/Application Support/Clair/NativeMessagingHosts`, which follows `--user-data-dir`, and `/Library/Application Support/Clair/NativeMessagingHosts`, which `data-paths.patch` sets.
- #75 moved every system-wide path to Clair's folder so that no other browser's configuration leaks in. For native messaging, that also cut off every app that registers only for Chrome.
- `GetUserAgentBrandList` (`user_agent_utils.cc`) adds a browser brand only in builds without Chromium's branding. Clair's engine has Chromium's branding, so it sends "Chromium" and the made-up brand that every Chromium browser adds.
- `chrome_browser_main.cc` creates the `DIR_USER_NATIVE_MESSAGING` folder at every launch when it's missing.
- macOS 27 keeps other apps out of `~/Library/Application Support/Google/Chrome`. Its rules, in `/usr/libexec/sandboxd` on macOS 27.3.1, list `NativeMessagingHosts` in it as an exception, so registrations there can be read.
- `verify-app.sh` fails when the framework contains `Library/Google/Chrome`.

## Goals / Non-Goals

**Goals:**

- Follow Brave for the folders and Helium for the brand, with patches small enough to survive engine updates.
- Keep the rest of #75: no other path goes back to another browser's folder.

**Non-Goals:**

- Keeping Clair's own native messaging folders, or moving what's in them.
- Folders of browsers other than Chrome.
- Making a native app accept Clair when it checks the browser's name or signature.

## Decisions

### D1. Chrome's folders in place of Clair's

The two folders Chromium already looks in become Chrome's: `DIR_USER_NATIVE_MESSAGING` is `DIR_APP_DATA` plus `Google/Chrome/NativeMessagingHosts`, and `DIR_NATIVE_MESSAGING` is `/Library/Google/Chrome/NativeMessagingHosts`. `FindManifest` keeps its order, the user's folder first, and there is one place per level to look when something fails. The user's folder no longer follows `--user-data-dir`, since apps register in Chrome's default one.

- **Clair's folders first, then Chrome's, as Helium does:** rejected by the author for simplicity. It needs two more path keys and lookups, and an order to explain. Its gain is only for registrations made by hand for Clair, whose apps are normally registered for Chrome too.
- **Copying registrations at launch, as Ardia also does for some apps:** rejected. The copies go stale when an app moves or is removed, and need code to keep them in step.

### D2. Clair creates the user's folder only where Chrome's data folder is

Chromium creates the `DIR_USER_NATIVE_MESSAGING` folder at launch, so that no other program creates it with the wrong owner. With D1 that folder is Chrome's. The patch keeps the step for a Mac that has `~/Library/Application Support/Google/Chrome`, and skips it elsewhere.

- **Creating it everywhere, as Brave tries to:** rejected by the author once it was measured. On macOS 27.3.1 without Chrome's data folder, `sandboxd` refuses to create it, and macOS shows "Data Access Blocked: “Clair.app” tried to access your data from other apps" on the first launch. With the data folder there, creating the folder worked with no notification. An extension that connects causes none either way.
- **Never creating it:** rejected. Chromium's reason for the step holds where Chrome is.
- **The Mac's folder isn't created:** only an administrator can write in `/Library`.

### D3. Chromium's own checks stay as they are

A registration still names the extension IDs that may use it, and Chromium still checks the ID, the host's name and its path. Clair adds no prompt: an extension needs the `nativeMessaging` permission, which its install dialog lists.

### D4. Leave Apple Passwords' helper out

macOS registers `com.apple.passwordmanager` in `/Library/Google/Chrome/NativeMessagingHosts`. The helper has a parent launch constraint: `codesign -dvvvv` on macOS 27.3 lists the browsers that may start it, without Clair, and the entitlement `com.apple.developer.web-browser.public-key-credential`, which Clair doesn't have. Ardia found that macOS kills the helper at each connection from any other parent, and leaves a crash report. `FindManifest` skips that one name, so the iCloud Passwords extension gets "not found", as it does now.

- **Adding the entitlement now:** not in this change. Apple has to grant it to the team, and the app then needs a provisioning profile that allows it. Clair has neither yet. It would also let Clair use passkeys from iCloud Keychain, so it's worth a change of its own once Apple grants it. That change removes the skip, and the patch's header says so.
- **Checking the entitlement at run time, as Ardia does:** rejected while no build of Clair has it.

### D5. The brand is a constant, as in Helium

`GetUserAgentBrandList` passes "Google Chrome" in place of the optional brand. This covers the short and full version lists, the headers and `navigator.userAgentData`, which all come from this function.

- **"Clair" as the brand:** rejected. It's honest, but a site that checks for Chrome still turns it away, and it singles out Clair's users.
- **Only on chosen sites:** rejected. It needs a list to maintain, and nobody here can say which addresses matter to a company's own extension.

### D6. One patch for the folders, one for the brand

`engine/patches/clair/native-messaging-hosts.patch` holds D1, D2 and D4, and comes right after `clair/data-paths.patch`, which loses its native messaging hunk and that line of its header. `engine/patches/helium/chrome-ua-brand.patch` goes with the other patches adapted from Helium, and credits it.

### D7. `verify-app.sh` allows one exact path

The check takes every string in the framework that starts with `Library/Google/Chrome`, and fails unless it is exactly `Library/Google/Chrome/NativeMessagingHosts`. Dropping the entry from the list would let the cloud enrollment paths come back unnoticed.

### D8. One runtime test for both

The behavior is the engine's and involves another process, so it's a runtime test. A test extension calls a test host, and the same launch reads the brands. The host's registration goes in the real `~/Library/Application Support/Google/Chrome/NativeMessagingHosts`, under a name only this test uses. The test removes it afterwards, and leaves the folder. Without Chrome's data folder there is nowhere to register, so the test skips the host's steps and says so, and still checks the brands.

## Risks / Trade-offs

- **An app registered only in Clair's folders stops working.** → The release note says where Clair looks now. Such an app has to be registered for Chrome.
- **An app may refuse Clair even once it's found,** as JumpCloud's helper refuses Ardia. → The release note doesn't promise that every app works.
- **The reported extension may still fail,** since nobody here can test it. → Ask the user to try the release, and to send the native messaging log if it fails. Their symlink in Clair's folder no longer matters.
- **Sites may offer Clair what only Chrome has,** such as protected media. → Check the protected media message by hand on the new engine.
- **The Chrome Web Store may show Clair other text.** → Check by hand that the button still says "Add to Clair" and no banner suggests Chrome.
- **Clair becomes invisible in sites' statistics.** → Accepted: it follows Helium, by the author's decision, and is recorded in `docs/product.md`.

## Migration Plan

Nothing is moved or deleted: what's in Clair's `NativeMessagingHosts` folders stays there, unused. To roll back, remove the two patches from the series, put the hunk back in `data-paths.patch`, and build the engine again.
