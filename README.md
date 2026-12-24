<div align="center">
  <img src="resources/icon/logo-large.svg"
       title="Clair"
       alt="Clair logo"
       height="128" />

  <h1>Clair</h1>

  <p>Clair is an open-source browser for Mac.</p>

  <div>
    <a href="https://github.com/clairbrowser/clair/releases/latest"
       target="_blank">
      <img src="https://badgen.net/github/release/clairbrowser/clair/latest"
           alt="Latest version of Clair" />
    </a>
    <a href="https://github.com/clairbrowser/clair/blob/main/LICENSE"
       target="_blank">
      <img src="https://badgen.net/github/license/clairbrowser/clair?color=grey"
           alt="License" />
    </a>
    <a href="https://getmac.io"
       target="_blank">
      <img src="https://getmac.io/badge.svg"
           alt="Builds Powered by GetMac" />
    </a>
  </div>
</div>

## Using Clair

Download the latest version from [Releases](https://github.com/clairbrowser/clair/releases/latest) and drag Clair to Applications. It runs a Mac with Apple Silicon and macOS 15.6 or later, and keeps itself up to date.

## Getting started

Working on Clair's interface needs no Chromium checkout and no engine build: the engine, the patched Chromium, is prebuilt for every commit on `main`, and the app is packaged around it in about a minute.

1. **Install the tools.**

   | Tool | Version | Install |
   | --- | --- | --- |
   | macOS | 26.6 or later | |
   | Xcode | 27.2 or later | Mac App Store |
   | GitHub CLI | latest | `brew install gh`, then `gh auth login` |
   | [Changie](https://changie.dev) | latest | `brew install changie` |
   | [OpenSpec](https://openspec.dev) | 2.1 or later | [Installation guide](https://openspec.dev/docs/installation), then `openspec update` |

   [Development tools](docs/building.md#development-tools) lists the optional ones, and [System requirements](docs/building.md#system-requirements) what building the engine itself needs.

2. **Clone and run.**

   ```sh
   git clone https://github.com/clairbrowser/clair.git
   cd clair
   ./scripts/run-local.sh
   ```

   It downloads the engine for the checkout, builds `ClairUI`, and launches Clair with a throwaway profile and a mock keychain, so an installed Clair's data is never touched. A one-line Swift change rebuilds in seconds. See [Running Clair locally](docs/building.md#running-clair-locally).

3. **Run the tests** for what you changed:

   ```sh
   xcodebuild -project native/ClairUI.xcodeproj -scheme ClairUI \
     -destination "platform=macOS,arch=arm64" test -only-testing:ClairUITests/<Suite>
   ```

   A pull request builds nothing on a Mac, so these are the only checks before the merge queue. See [Before queueing a pull request](docs/testing.md#before-queueing-a-pull-request).

4. **Open a pull request.** [Contributing](docs/CONTRIBUTING.md) describes the whole path: the worktree, when a change needs an OpenSpec proposal, commits and release notes, review and the merge queue.

A change to a patch, to `engine/overlay/` or to `native/ClairHost.h` needs a new engine, which only the project's own Mac builds: see [Building](docs/building.md).

## Documentation

[docs/](docs/README.md) is the index: working on Clair, running the project, and why it is the way it is.

### Repository layout

| Directory          | Purpose                                                                                |
| ------------------ | -------------------------------------------------------------------------------------- |
| .changes           | release notes, as Changie fragments                                                    |
| .github/scripts    | scripts for how the CI itself works, with tests                                        |
| .sparkle           | the appcast that installed copies read for updates                                     |
| docs               | development and operations documentation, and architecture decisions                   |
| engine             | what the build adds to ungoogled-chromium: patches, new source files, flags and steps  |
| infra              | services outside GitHub that the project runs, as code: the nightly checks' clock      |
| native             | the native interface, ClairUI, and its contract with Chromium                          |
| openspec           | specs and change proposals that plan the work                                          |
| resources          | icon and logos, disk image layout and signing entitlements                             |
| scripts            | engine, packaging, release and development tooling, with tests                         |
| tests              | the runtime suite, and tooling for driving Clair and Dia side by side                  |
| ungoogled-chromium | the ungoogled-chromium release the engine is built from, as a submodule                |

### Architecture decision records

Create an ADR for any important architectural decision. This includes, but is not limited to decisions that are hard to change later, or that commit the development team to supporting a new tool, technology, or practice.

Architecture decisions live here: [docs/adrs/](docs/adrs/README.md).

## License & Branding

The source code of Clair is licensed under the [GNU General Public License v3.0](LICENSE), unless stated otherwise.

### Trademark & Artwork Exception

The Clair Browser name, app icon, and logo assets located in [`resources/icon/`](resources/icon/) are **All Rights Reserved** and are not covered by the GPLv3 license. See [`resources/icon/LICENSE`](resources/icon/LICENSE) for the terms.
