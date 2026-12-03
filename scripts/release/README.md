# Release scripts

The steps of a release, in the order [`.github/workflows/release.yml`](../../.github/workflows/release.yml) runs them. See [`docs/releasing.md`](../../docs/releasing.md) and [`docs/updates.md`](../../docs/updates.md).

| Script                           | Purpose                                                                                                                         |
| -------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| `release-preflight.sh`           | Works out the next version and build number, and stops when Sparkle would never offer the release or its notes are missing.     |
| `release-keychain.sh`            | Creates and removes the release job's temporary signing keychain.                                                               |
| `check-release-credentials.sh`   | Checks the signing and notarization credentials before anything is packaged.                                                    |
| `make-deltas.sh`                 | Makes the Sparkle deltas from up to three previous releases, and signs the disk image and every delta.                          |
| `publish-release.sh`             | Makes the release commit, tags it, creates the GitHub Release and pushes to `main` last.                                        |
| `tidy-notes.sh`                  | Tidies a release's notes as `changie batch` writes them. `release-preflight.sh` and `publish-release.sh` call it.               |
| `render-notes.sh`                | Renders the Markdown release notes as the HTML the appcast holds. `release-preflight.sh` and `publish-release.sh` call it.      |
| `append-appcast-item.sh`         | Inserts a release at the top of the Sparkle appcast. `publish-release.sh` and [`scripts/make-test-appcast.sh`](../make-test-appcast.sh) call it.           |
