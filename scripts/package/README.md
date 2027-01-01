# Packaging scripts

[`package.sh`](../../package.sh), at the repository root, makes `Clair.app` and its disk image from an engine and `ClairUI`. These scripts fetch what it needs and check what it makes.

| Script               | Purpose                                                                                                              | Run by                                                           |
| -------------------- | -------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------- |
| `fetch-sparkle.sh`   | Provides Sparkle from its pinned release, checked against its SHA-512: the framework to embed, and its signing tools. | [`package.sh`](../../package.sh), `ClairUI`'s Xcode scheme, the runtime suite, [`scripts/release/make-deltas.sh`](../release/make-deltas.sh) |
| `fetch-dmgbuild.sh`  | Provides dmgbuild in a virtual environment, from hash-pinned wheels ([`resources/dmg/requirements.txt`](../../resources/dmg/requirements.txt)).               | [`package.sh`](../../package.sh), [`.github/workflows/ci.yml`](../../.github/workflows/ci.yml), [`.github/workflows/quality.yml`](../../.github/workflows/quality.yml), [`.github/workflows/release.yml`](../../.github/workflows/release.yml)             |
| `verify-app.sh`      | Checks the static properties a shipped `Clair.app` must have, and prints every failure.                               | [`.github/workflows/engine.yml`](../../.github/workflows/engine.yml), [`.github/workflows/quality.yml`](../../.github/workflows/quality.yml), [`.github/workflows/release.yml`](../../.github/workflows/release.yml), by hand              |
| `provisioning-profile.sh` | Checks the provisioning profile that lets Clair use iCloud, and writes the entitlements it allows. | [`package.sh`](../../package.sh), `verify-app.sh`, [`scripts/release/check-release-credentials.sh`](../release/check-release-credentials.sh) |
| `fake-profile.sh`    | Stands in for Apple's provisioning profiles. | the tests of the scripts that read one |
| `package.test.sh`    | Tests [`package.sh`](../../package.sh) on a stand-in engine made of small real Mach-O files. It builds real disk images.                  | the merge gate                                                   |
