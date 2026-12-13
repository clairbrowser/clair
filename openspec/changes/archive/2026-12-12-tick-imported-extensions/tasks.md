# Tasks

## 1. Ticked by default

- [x] 1.1 Default `ImportFlow.ExtensionRow.isTicked` to true, and keep each shown extension's tick across Back in `showExtensions()` (design D1). Verify with `ImportFlowTests`: the step's extensions start ticked, one unticked before Back stays unticked, and an unticked one stays out of the plan; `ClairUI`'s unit tests pass.
- [x] 1.2 Update the runtime test of a store extension's install: Dark Reader starts ticked and installs without being ticked by hand. Verify by the suite passing in `quality.yml`.
- [x] 1.3 Add a Changie fragment. Verify that `.changes/unreleased/` holds it.
