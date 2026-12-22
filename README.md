<div align="center">
  <img src="resources/icon/logo-large.svg"
      title="Clair"
      alt="Clair logo"
      height="128" />

  <h1>Clair</h1>

  <p>Clair is an open-source browser for Mac.</p>

  <a href="https://getmac.io"
     target="_blank">
    <img src="https://getmac.io/badge.svg"
         alt="Builds Powered by GetMac" />
  </a>
</div>

## Getting started

TODO

## Documentation

### Repository layout

| Directory          | Purpose                                                                                |
| ------------------ | -------------------------------------------------------------------------------------- |
| .changes           | release notes, as Changie fragments                                                    |
| .github/scripts    | scripts for how the CI itself works, with tests                                        |
| .sparkle           | the appcast that installed copies read for updates                                     |
| docs               | building, testing, releasing and operations documentation, and architecture decisions  |
| engine             | what the build adds to ungoogled-chromium: patches, new source files, flags and steps  |
| infra              | services outside GitHub that the project runs, as code: the nightly checks' clock      |
| native             | the native interface, ClairUI, and its contract with Chromium                          |
| openspec           | specs and change proposals that plan the work                                          |
| resources          | icon and logos, disk image layout and signing entitlements                             |
| scripts            | engine, packaging, release and development tooling, with tests                         |
| tests              | the runtime suite, and tooling for driving Clair and Arc side by side                  |

### Testing

How the tests are arranged, every check with where it runs and how long it may take, and why: [docs/testing.md](docs/testing.md).

### Architecture decision records

Create an ADR for any important architectural decision. This includes, but is not limited to decisions that are hard to change later, or that commit the development team to supporting a new tool, technology, or practice.

Architecture decisions live here: [docs/adrs/](docs/adrs/README.md).

## License & Branding

The source code of Clair is licensed under the [GNU General Public License v3.0](LICENSE), unless stated otherwise.

### Trademark & Artwork Exception

The Clair Browser name, app icon, and logo assets located in [`resources/icon/`](resources/icon/) are **All Rights Reserved** and are not covered by the GPLv3 license. See [`resources/icon/LICENSE`](resources/icon/LICENSE) for the terms.
