# Updates

Clair updates itself with Sparkle 2, from `ClairUI`. It shows no Sparkle windows and has no update settings. What Clair must do (the feed, how often it checks, when an update installs, the menu item, the sidebar banner and card, which updates it accepts) is in the spec, [`openspec/specs/software-updates/spec.md`](../openspec/specs/software-updates/spec.md). This page covers how that's built, the keys, and how to test it.

## How it's built

- **Checking and downloading.** `package.sh` writes `SUFeedURL`, `SUEnableAutomaticChecks`, `SUAutomaticallyUpdate` and `SUScheduledCheckInterval` into `Info.plist`, so Sparkle checks and downloads on its own schedule without asking. Change the interval there, and in the spec.
- **Verifying.** Sparkle's `Autoupdate` tool checks the update's EdDSA signature against `SUPublicEDKey`, unpacks it, and waits for Clair to quit. An update that fails the check is dropped before Clair hears of it.
- **Installing while idle.** `IdleInstaller` ([`native/ClairUI/IdleInstaller.swift`](../native/ClairUI/IdleInstaller.swift)) owns the idle threshold, and asks Chromium's own restart check whether relaunching would interrupt something. When something blocks it, it tries again after each further threshold, and starts over once there's input. A site with a "Leave site?" prompt holds an idle install without asking; it can still stop Restart and Update through its own dialog, and then the update installs on the next quit. A tab that captures the camera, the microphone or the screen without sound doesn't hold one: Chromium's default check has no capture reason, and Clair follows it rather than keep a reason of its own, since a call usually plays audio, which does hold it. Chromium's extended check (`ComputeExtendedRestartabilityState`) isn't used, and `SmartRestartManager` never fires in Clair, since it starts on a notice from Google's updater: Clair calls `RestartabilityMonitor` directly.
- **Relaunching.** Clair always reopens through Chromium's relaunch, never Sparkle's, so the app reopens once with its windows and tabs restored. Sparkle would reopen it in the foreground, and telling Sparkle to install can't be taken back: if the user then cancels Chromium's quit prompt, Sparkle still reopens the app after their next plain quit. Chromium's relauncher waits for `Autoupdate` to replace the app, for up to a minute ([`engine/patches/clair/update-relaunch-hook.patch`](../engine/patches/clair/update-relaunch-hook.patch)). If an install fails, the old version reopens.

## Keys

The EdDSA key pair signs every update. `package.sh` writes its public half, `.sparkle/public-ed-key.txt`, into `Info.plist` as `SUPublicEDKey`.

- **Private key:** the `release` environment's `SPARKLE_ED_PRIVATE_KEY` secret, backed up in the author's 1Password. It exists nowhere else.
- **If the key is lost:** installed copies can't take another update, so users would have to reinstall by hand. That's why the backup matters.
- **If the key leaks:** someone else could sign updates. Ship an update with a new public key at once, signed with the old key, and rotate the secret and the backup.

To check that the backup matches the committed key, import it into `generate_keys` from Sparkle's release tarball and compare what `generate_keys -p` prints with `.sparkle/public-ed-key.txt`.

### Moving the feed

The feed's address is one of the identifiers that never change (`CLAUDE.md`). If it ever has to, it can: ship an update whose `SUFeedURL` is the new address, and keep the old address serving the appcast until every installed copy has taken it. The address is in `package.sh`, `scripts/package/verify-app.sh`, their tests and the `software-updates` spec, which change together.

### The test-only key

`tests/runtime/update-key/` holds a second key pair for local test appcasts and the quality checks. Its private half is committed on purpose. A package trusts it only when it's built with `--public-key tests/runtime/update-key/public-ed-key.txt`, and release packages never are.

## Rollback

Sparkle never installs a build number lower than the running one, so a release can't be withdrawn from those who already have it. To roll back, ship a newer build with the problem reverted.

## Testing against a local appcast

Everything below uses packages signed ad hoc. `package.sh` marks those as non-official, which is the only kind that reads these environment variables:

- `CLAIR_TEST_FEED_URL`: the appcast to use instead of `SUFeedURL`
- `CLAIR_TEST_UPDATE_IDLE_SECONDS`: the idle time to use instead of `IdleInstaller`'s default threshold

The environment doesn't survive a relaunch, because Launch Services starts the new process. That doesn't matter here: the new version has nothing further to install.

Testing updates replaces the app in place, so work in a throwaway directory. Pass `--user-data-dir` and `--use-mock-keychain` so your own data and keychain aren't touched. Chromium keeps both flags across a relaunch.

The rest of Sparkle's state is outside those flags, under the real bundle ID: `~/Library/Preferences/com.clairbrowser.clair.plist` and `~/Library/Caches/com.clairbrowser.clair`. On a Mac where you also use a real Clair, test on another user account.

1. Download an engine, and package an old and a new version with the test key:

   ```sh
   work="$(mktemp -d)"
   gh release download "chromium-engine-$(scripts/engine/engine-key.sh)" --repo clairbrowser/engine --pattern '*.zip' --dir "$work"
   engine="$(ls "$work"/*.zip)"
   key=tests/runtime/update-key/public-ed-key.txt
   ./package.sh --version 0.1.0 --build 100 --public-key "$key" "$engine" "$work/old"
   ./package.sh --version 0.1.1 --build 101 --public-key "$key" "$engine" "$work/new"
   ```

2. Make a test appcast offering the new version, and serve it:

   ```sh
   mkdir "$work/feed"
   cp "$work/new/Clair-0.1.1-arm64.dmg" "$work/feed/"
   scripts/make-test-appcast.sh --appcast "$work/feed/appcast.xml" \
     --dmg "$work/feed/Clair-0.1.1-arm64.dmg" --version 0.1.1 --build 101 \
     --base-url http://localhost:8123
   (cd "$work/feed" && python3 -m http.server 8123 --bind 127.0.0.1)
   ```

3. In another terminal, with `work` set again, start the old version:

   ```sh
   CLAIR_TEST_FEED_URL=http://localhost:8123/appcast.xml \
     "$work/old/Clair.app/Contents/MacOS/Clair" \
     --user-data-dir="$work/data" --use-mock-keychain --no-first-run
   ```

   Within a few seconds of a first launch, the server logs requests for the appcast and the DMG, and the Clair menu reads "Update Available…". If an earlier test has already checked, Sparkle waits out the check interval: choose "Check for Updates…" instead, or run `defaults delete com.clairbrowser.clair SULastCheckTime` first.

4. Choose "Update Available…", then "Restart and Update". Clair reopens as 0.1.1, with the same windows and tabs.

To watch what Sparkle does:

```sh
log stream --level info --style compact \
  --predicate 'subsystem == "com.clairbrowser.clair" OR subsystem == "org.sparkle-project.Sparkle"'
```

### Other cases

Reset between cases by quitting Clair, replacing `$work/old/Clair.app` with a fresh package, and removing `SULastCheckTime` as above.

| Case | Appcast | Expected |
|---|---|---|
| Install on quit | as above | Quit Clair: `$work/old/Clair.app` becomes 0.1.1, and nothing reopens |
| Install while idle | as above, with `CLAIR_TEST_UPDATE_IDLE_SECONDS=20` | With an update waiting and no input for 20 seconds, Clair relaunches as 0.1.1. If another app was active, Clair stays behind it |
| Up to date | `--build 100`, or lower | "Check for Updates…" says Clair is up to date |
| Check fails | stop the server | "Check for Updates…" says the check failed |
| Tampered update | serve a changed copy of the DMG under the same name, with the original's signature | Nothing is offered, the menu doesn't change, and Clair keeps running. `Autoupdate` logs the EdDSA failure |
| Newer macOS needed | `--minimum-system-version 99.0` | Nothing is offered, and a manual check says up to date |
| Delta | `--delta "100,$work/feed/100-101.delta"` (below) | The server logs only the delta, and the update installs |
| Delta that can't apply | a delta made from a different app than the running one | The server logs the delta, then the full DMG, and the update installs |

Make a delta with Sparkle's tool, which `fetch-sparkle.sh` puts in `build/sparkle/bin`:

```sh
build/sparkle/bin/BinaryDelta create "$work/old/Clair.app" "$work/new/Clair.app" "$work/feed/100-101.delta"
```

An ad hoc package logs that its code signature doesn't match the old version's. That's expected: Sparkle accepts the update because its EdDSA signature is valid.

Release builds follow the same rule. Sparkle accepts an update when either signature carries over:

- its EdDSA signature verifies against the running app's key, and the new app's code signature is valid, whatever its team
- the new app is signed by the same Developer ID team, and its EdDSA signature verifies against the new app's own key

So one release can move to a new Developer ID team or to a new EdDSA key, but not both (Sparkle's `SUUpdateValidator.m`). The EdDSA key is what tells Clair's updates apart. A different team's build signed with Clair's key would install, which is one more reason the private key must stay secret.
