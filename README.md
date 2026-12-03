# Clair

## Repository layout

| Directory          | Purpose                                                                                |
| ------------------ | -------------------------------------------------------------------------------------- |
| .changes           | release notes, as Changie fragments                                                    |
| .claude            | skills for coding agents                                                               |
| .github            | CI/CD workflows and their helper scripts                                               |
| .sparkle           | the appcast that installed copies read for updates                                     |
| docs               | building, releasing and operations documentation, and architecture decision records    |
| engine             | what the build adds to ungoogled-chromium: patches, new source files, flags and steps  |
| licenses           | licenses of the third-party projects listed in CREDITS.md                              |
| native             | the native interface, ClairUI, and its contract with Chromium                          |
| openspec           | specs and change proposals that plan the work                                          |
| resources          | icon and logos, disk image layout and signing entitlements                             |
| scripts            | build, release, CI and development tooling, with tests                                 |
| tests              | the runtime suite, and tooling for driving Clair and Arc side by side                  |
| ungoogled-chromium | ungoogled-chromium, as a pinned submodule                                              |

Decisions that shape how Clair is built and checked are recorded in [`docs/adr/`](docs/adr/).

## License & Branding

The source code of Clair is licensed under the [GNU General Public License v3.0](LICENSE), except where otherwise noted for third-party libraries (see [CREDITS.md](CREDITS.md)).

### Trademark & Artwork Exception

The Clair Browser name, app icon, and logo assets located in [`resources/icon/`](resources/icon/) are **All Rights Reserved** and are not covered by the GPLv3 license. See [`resources/icon/LICENSE`](resources/icon/LICENSE) for the terms.
