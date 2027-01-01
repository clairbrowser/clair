# Releasing Clair

A release runs from `main` through `.github/workflows/release.yml`, mostly on the self-hosted Mac runner (see [The self-hosted runner](runner.md)). It works out the version, makes sure the commit has an engine and passing quality checks, packages and notarizes the app, and publishes it. `main` gets the appcast last, so no entry points at a file that doesn't exist yet.

## Before you start

- **Notes:** `.changes/unreleased/` needs at least one Changie fragment. User-facing pull requests add their own; see [`.changes/README.md`](../.changes/README.md).
- **Runner:** the self-hosted Mac must be online and awake. Its runner starts at boot.
- **Certificate:** the Developer ID certificate expires on 2028-01-30. The release warns in the last 30 days and stops once it has expired. Replacing it takes a new provisioning profile too ([Renewing the certificate](#renewing-the-certificate)).
- **CloudKit's schema:** a change to `resources/cloudkit/schema.ckdb` is deployed to Production before the release that needs it ([CloudKit's schema](#cloudkits-schema)).
- **Quality checks:** the release ships only a commit that a run of `quality.yml` passed on, that exact commit. Merging doesn't run them. They run every night on `main` (see [Quality checks](building.md#quality-checks)), at a time when GitHub's hosted Macs are more likely to be free, so the morning after, `main` is covered unless something merged after the night's run. Check with `gh run list --workflow quality.yml --branch main --limit 3`: the newest run should be a success on `main`'s commit. If it isn't, the release's `quality` job runs the suite itself before anything is packaged, about half an hour when hosted Macs are free, and fails if none is. If the `quality-failure` issue is open, fix it first: the release would run the suite and stop at the same failure. To release without them, as when no hosted Mac can be had, add `-f skip-quality=true`: the release then looks for no run and runs no suite, and its run carries a warning saying so. Go through the [manual release checklist](#manual-release-checklist) on a dry run first.
- **`main`:** merge nothing between the dry run you test and the release being published. The release ships `main` as it is when you start it, and stops if `main` moves before the Release is created.

## Start a release

```sh
gh workflow run release.yml -f release-type=auto                 # the bump comes from the fragments
gh workflow run release.yml -f release-type=minor                # or choose it
gh workflow run release.yml -f release-type=auto -f dry-run=true # build and notarize only
```

With `auto`, a `New` fragment bumps the minor version and the other kinds bump the patch. The MVP becomes `1.0.0` with `major`.

| Job | Runs on | What it does |
|---|---|---|
| `validate` | Mac | Refuses a run with no fragments, an existing tag or notes, a build number Sparkle wouldn't offer, or notes that won't render |
| `engine` | Mac, then hosted | Builds the engine only if `chromium-engine-<key>` isn't published in `clairbrowser/engine`, which can take about 4 hours. A hosted Mac smoke-tests it, and a hosted job in the `engine-publish` environment publishes it there |
| `quality` | Hosted | Runs the quality checks, only if no run passed on the commit and they aren't skipped |
| `package` | Mac, `release` environment | Checks the credentials, then signs, notarizes and staples the app and the DMG, verifies them, makes the deltas and signs every asset |
| `publish` | Mac, `release` environment | Makes the release commit, tags it, creates the GitHub Release, and pushes to `main` |

A dry run stops after `package` and leaves the DMG as a workflow artifact. It adds no tag, Release or appcast change.

If `publish` fails, see [If `publish` fails](#if-publish-fails).

## Manual release checklist

The quality checks can't cover these. Run them on a dry-run DMG of the commit you are about to release:

1. Start a dry run from `main` and wait for it to finish.
2. On a Mac or user account that has never run Clair, sign in to GitHub in Safari, open the dry run's page and download the `clair-<version>` artifact. To get a fresh account, add a standard user in System Settings > Users & Groups, and delete it afterwards. Use a browser, because the first item needs the quarantine flag it adds, and `gh run download` doesn't add it.
3. Unzip the artifact, open `Clair-<version>-arm64.dmg`, drag Clair to Applications and open it from there.

- [ ] The notarized DMG opens after only the standard downloaded-from-the-internet prompt
- [ ] The DMG's window opens at its fixed size with no toolbar or sidebar, Clair on the left, Applications on the right and the arrow between them, and the mounted disk shows Clair's icon. Open it in Light and in Dark Mode: both labels are readable in each. If both a Retina and a standard display are at hand, the background is sharp on the Retina one and lines up with the icons on both.
- [ ] A CRX installs through the extension MIME flag
- [ ] On a Chrome Web Store page the button reads "Add to Clair", no "Switch to Chrome" banner or popup shows, and installing asks in Clair's dialog and pins the extension. Nothing tests the store's page fixes, and the store can change its page without notice
- [ ] After a change to the app icon: the Dock, a Finder list view at 16 pt, the Finder sidebar, Get Info, the Cmd+Tab switcher and the About window each show the cabbit whole on its tile, with no grey
- [ ] ungoogled-chromium's default settings are in place
- [ ] System Settings lists Clair as a default browser, and a link from another app opens in it
- [ ] Opening a page on the local network makes macOS ask for access, with the text "Clair uses your local network to access websites and devices on your network."
- [ ] The native window, once in Light and once in Dark Mode: the sidebar, URL field, tab list and card read clearly, active and inactive; the traffic lights sit on the top row; the command bar (Cmd+T), find (Cmd+F), a notice (zoom with Cmd+=), a permission prompt and an extension popup look right and sit where they should; a JavaScript alert sits over the card; hiding the sidebar (Cmd+S) and revealing it at the left edge animate smoothly; an incognito window looks distinct.

Then start the real release from the same commit.

## After publishing

- [ ] The GitHub Release for `v<version>` is published and marked latest. It has the DMG, a delta for each of up to three previous releases, and `Clair-<version>-SHA256SUMS.txt`. Its notes end with the version, build number, ungoogled-chromium tag and engine key.
- [ ] The checksums match: download the assets with `gh release download v<version> --dir <dir>`, then run `shasum -a 256 -c Clair-<version>-SHA256SUMS.txt` in that directory.
- [ ] `main` ends with `chore: release <version> (<build>) [skip ci]`, tagged `v<version>`, and its appcast entry's links resolve:

  ```sh
  curl -fsL https://github.com/clairbrowser/clair/raw/main/.sparkle/appcast.xml |
    grep -o 'url="[^"]*"' | cut -d'"' -f2 | xargs -n1 curl -fsIL -o /dev/null -w '%{http_code} %{url_effective}\n'
  ```

- [ ] The DMG from the Release opens on a clean Mac or user account, as in the checklist above.
- [ ] From the second release on, the update path works with Developer ID-signed builds. Do this on an account running the previous release: a delta downloads in the background, Restart and Update restores the session, quitting installs the update, and so do 30 idle minutes. Release packages ignore the test feed, so only a published release can test this.

## If `publish` fails

`publish` has no partial reruns. Its error says which case you're in:

| Error | State | What to do |
|---|---|---|
| "main moved during the release, so nothing was published" | Nothing left the Mac | Run the release again |
| "creating the GitHub Release failed" | The tag is pushed, and `main` is unchanged | Delete any draft (`gh release delete v<version> --yes`) and the tag (`git push origin :refs/tags/v<version>`), then run the release again |
| "the Release for v<version> is still a draft" | The Release has every asset, but `main` is unchanged | Publish it (`gh release edit v<version> --draft=false --latest`), then bring the release commit to `main` as below |
| "The Release is public, but installed copies won't be offered it" | The Release is public, but the appcast isn't on `main` | Bring the release commit to `main` as below |

Until the appcast entry is on `main`, installed copies aren't offered the release, but nothing points at a missing file. Only the deploy key can push past `main`'s ruleset.

If `main` is still the release commit's parent, fast-forward it with the deploy key from 1Password. That keeps the tag on `main`. `-F /dev/null` and `IdentityAgent=none` stop your own SSH config from offering your key instead, as happened in `0.1.0`'s publish:

```sh
key="$(mktemp)" && op read "op://Private/qcm7ew5s3zeapoxwfuaa34t4nq/clair-release-deploy-key" >"$key"
GIT_SSH_COMMAND="ssh -F /dev/null -o IdentitiesOnly=yes -o IdentityAgent=none -i $key" \
  git push git@github.com:clairbrowser/clair.git "$(git rev-parse v<version>^{commit}):refs/heads/main"
rm -f "$key"
```

The push should report "Bypassed rule violations". Otherwise, go through a pull request. Its head can't be the release commit itself: that commit's `[skip ci]` would keep the required checks from running. Cherry-pick it and drop `[skip ci]` from the message:

```sh
git fetch origin main && git fetch origin tag v<version>
git switch -c release/v<version> origin/main
git cherry-pick v<version>
git commit --amend -m "chore: release <version> (<build>)"
git push -u origin release/v<version>
gh pr create --title "chore: release <version> (<build>)" --body "Brings v<version>'s appcast entry to main."
```

Merge it once its checks pass. The tag stays on the original commit, which is what the Release was built from.

## Secrets

The `release` environment is limited to `main`, and only the `package` and `publish` jobs use it. A dry run uses every secret but the deploy key, which only `publish` uses, so it shows whether the others are set and work.

| Secret | What it is | Backup |
|---|---|---|
| `DEVELOPER_ID_CERT_P12_BASE64` | The Developer ID Application certificate and private key, as a base64 `.p12` | 1Password |
| `DEVELOPER_ID_CERT_PASSWORD` | The `.p12`'s password | 1Password |
| `DEVELOPER_ID_PROFILE_BASE64` | The Developer ID provisioning profile that lets Clair use iCloud and push notifications, as base64. Not confidential: every copy of Clair has it, as `Contents/embedded.provisionprofile` | 1Password, or Apple's developer site |
| `AC_API_KEY_P8_BASE64` | The App Store Connect API key's `.p8`, as base64. Apple only lets you download it once | 1Password |
| `AC_API_KEY_ID`, `AC_API_ISSUER_ID` | The API key's IDs | 1Password |
| `SPARKLE_ED_PRIVATE_KEY` | The EdDSA key that signs updates. See [Keys](updates.md#keys) | 1Password |
| `RELEASE_DEPLOY_KEY` | The private half of the deploy key that pushes release commits to `main` | 1Password |

`main`'s ruleset requires the merge gate's checks from everyone, admins included. Deploy keys are the only exception, and the release's should be the repository's only deploy key with write access. To replace it, add a new one, update the secret and remove the old one.

The other ways to publish were rejected: a release pull request (the appcast must still reach `main` after the Release exists, and a failed build leaves a released-looking commit), an admin token with enforcement off for admins (it expires, and admins could then skip the checks), and fastlane (its lanes archive an Xcode project, assume a throwaway runner and staple only the DMG).

The deploy key works only with two settings in place, which moving the repository into the `clairbrowser` organization lost (0.2.0's publish):

- **The organization allows deploy keys.** While they're disabled the key still authenticates, so the job's greeting check passes, but its pushes are refused with "Permission to clairbrowser/clair.git denied to deploy key". `gh api repos/clairbrowser/clair/keys --jq '.[].enabled'` shows `true` once the setting is back.
- **`main`'s ruleset lets deploy keys bypass it.** Without it, the tag and the Release go out but the push to `main` is refused, and the appcast entry is stranded (see above). The push should report "Bypassed rule violations".

[Setting up the project's services](setup.md#github) says where both settings are.

GitHub secrets can't be read back, so 1Password is the only way to restore them. Losing the certificate only means creating a new one under the same team, but losing the EdDSA key strands every installed copy.

The signing keychain isn't backed up, because each job creates its own with a random password and deletes it when it ends.

### Renewing the certificate

A provisioning profile lists the certificates that may sign the app, and macOS doesn't launch a Clair signed with any other. So a new Developer ID certificate needs a new profile, and a profile also has to be made again when the App ID's capabilities change. The release checks both before it packages anything.

1. Create the certificate at [developer.apple.com](https://developer.apple.com/account/resources/certificates/list), export it with its private key as a `.p12`, and keep both in 1Password.
2. Under Profiles, click +, choose Developer ID, the App ID `com.clairbrowser.clair` and the new certificate, and name the profile `Clair Developer ID <year>`, the year the certificate expires.
3. Check that the profile lists the new certificate. This prints when the one it lists expires:

   ```sh
   security cms -D -i <profile> | plutil -extract DeveloperCertificates.0 raw -o - - | base64 -D | openssl x509 -inform DER -noout -enddate
   ```

4. Update the three secrets, and the date in [Before you start](#before-you-start):

   ```sh
   base64 -i <certificate>.p12 | gh secret set DEVELOPER_ID_CERT_P12_BASE64 --env release
   gh secret set DEVELOPER_ID_CERT_PASSWORD --env release
   base64 -i <profile> | gh secret set DEVELOPER_ID_PROFILE_BASE64 --env release
   ```

5. Run a dry run. Copies already installed keep working: what they were signed with is in them.

## CloudKit's schema

`resources/cloudkit/schema.ckdb` is what Clair's records in iCloud look like. A release uses the container's Production environment, which refuses a record type or field that was never deployed to it, and never forgets one that was. Most changes to what syncs need no change here, since an item's properties are inside `payload` ([iCloud sync](native-window.md#icloud-sync)).

1. In [CloudKit Console](https://icloud.developer.apple.com), choose `iCloud.com.clairbrowser.clair` and Development. Choose Reset Environment… if tests left record types of their own there: it deletes Development's data and sets its schema back to Production's.
2. Choose Import Schema… and the file.
3. Choose Deploy Schema Changes…, and read the list before confirming. Nothing deployed can be removed.

## Rolling back

Sparkle never downgrades, so rolling back means shipping a newer build with the problem reverted: revert on `main`, add a fragment saying what changed, and release. Don't delete a published Release, because appcast entries and later deltas link to it.
