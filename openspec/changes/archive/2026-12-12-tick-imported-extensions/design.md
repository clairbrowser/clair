# Design

## Context

`ImportFlow.ExtensionRow` defaulted `isTicked` to false, and `showExtensions()` rebuilt the rows from the ticked profiles' extensions, keeping only the ids already ticked.

## Decisions

### D1. Rows start ticked, and keep what the user set
`ExtensionRow.isTicked` defaults to true. `showExtensions()` keeps each shown row's tick by its extension's id, and ticks one it hasn't shown yet, so Back and Continue don't undo an untick, and an extension a newly ticked profile brings starts ticked.

*Alternative:* tick every row each time the step shows. Rejected: Back would undo the user's choices.

## Risks / Trade-offs

- [An import installs more by default, each from the store] → it takes longer when the source has many extensions; the step still lets the user untick them, and the summary counts what came over.
