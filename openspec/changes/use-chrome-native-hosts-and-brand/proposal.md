# Proposal

## Why

A user can't use their company's sign-in extension in Clair, though it works in other Chromium browsers. Such an extension talks to an app on the Mac through native messaging, and apps register themselves for Chrome, in Chrome's folders, which Clair never looks in. Brave uses Chrome's folders in place of its own, and Helium looks there after its own, so there the same extensions find their apps.

Clair also names itself only as "Chromium" in client hints, where Helium says "Google Chrome". Sites and extensions that check for Chrome by that name can turn Clair away.

## What Changes

- **BREAKING:** Clair looks for native apps in Chrome's `NativeMessagingHosts` folders, the user's and the Mac's, in place of its own, as Brave does. An app registered only in Clair's folders is no longer found.
- Clair only reads Chrome's registrations, one at a time, when an extension asks for that app. It creates Chrome's folder for the user at launch when it's missing and Chrome's data folder is there, and writes nothing else there.
- Apple Passwords' helper is left out: macOS kills it when a browser that Apple doesn't list starts it, so finding it would only add crash reports.
- Client hints (`navigator.userAgentData` and the `Sec-CH-UA` headers) name "Google Chrome" beside "Chromium", at the engine's Chromium version, as in Helium. The user agent string doesn't change.
- `verify-app.sh` allows this one Chrome folder in the framework, and still fails on any other.

Not in this change: turning FedCM back on, reading Chrome's enterprise policies, and getting an app to accept Clair when it checks which browser started it. That last one is up to the app's maker, and may still stop that user's extension.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `extensions`: new requirements for where native messaging hosts are found, what Clair does in Chrome's folders, and Apple Passwords' helper.
- `app-identity`: "Isolated user data location" allows reading Chrome's native messaging registrations and creating the user's folder for them, and "Engine version preserved for web and extension compatibility" sets the brand in client hints.
- `chromium-engine`: "Changes to Chromium limited to hooks and identity" allows the patch that sets the native messaging folders.

## Impact

- **Engine:** a small patch of Clair's for the folders, in `chrome/common/chrome_paths.cc`, `chrome/browser/chrome_browser_main.cc` and `chrome/browser/extensions/api/messaging/launch_context_posix.cc`, and one adapted from Helium (GPL-3.0) for the brand, in `components/embedder_support/user_agent_utils.cc`. They need a new engine build.
- **Scripts:** `scripts/package/verify-app.sh` and its test.
- **Tests:** a runtime test with a test extension and a test host.
- **Websites:** they can no longer tell Clair from Chrome by its brand, and may offer it what only Chrome has.
